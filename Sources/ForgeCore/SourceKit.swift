import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public struct SymbolSite: Codable, Hashable, Sendable {
    public let path: String
    public let line: Int
    public let column: Int
}

public struct SymbolInspection: Codable, Sendable {
    public let provider: String
    public let location: Location
    public let column: Int
    public let hover: String?
    public let definitions: [SymbolSite]?
    public let references: [SymbolSite]?
    public let targets: [String]?
}

public enum SourceKit {
    public static func hover(in workspace: Workspace, path: String, line: Int, column: Int,
                             navigation: Bool = false, references: Bool = false,
                             graph: BuildGraph? = nil) throws -> SymbolInspection {
        let files = try workspace.inventory(deadline: Date().addingTimeInterval(10)).paths
        guard path.hasSuffix(".swift"), files.contains(path), let source = workspace.text(at: path) else {
            throw ForgeError.message("Select a readable Swift file in the project inventory.")
        }
        let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard line > 0, lines.indices.contains(line - 1), column > 0, column - 1 <= lines[line - 1].utf16.count else {
            throw ForgeError.message("Select a valid 1-based line and UTF-16 column.")
        }
        let uri = try workspace.url(for: path).absoluteString
        let root = workspace.root.absoluteString
        let connection = try SourceKitConnection(workspace: workspace)
        let capabilities = try connection.request("initialize", [
            "rootUri": root,
            "workspaceFolders": [["uri": root, "name": workspace.root.lastPathComponent]],
            "capabilities": ["general": ["positionEncodings": ["utf-16"]],
                             "textDocument": ["definition": ["linkSupport": true]]],
            "initializationOptions": ["backgroundIndexing": false, "swiftPM": ["forceResolvedVersions": true]]
        ]) as? [String: Any]
        let provider = (capabilities?["serverInfo"] as? [String: Any])?["name"] as? String ?? "SourceKit-LSP"
        try connection.send("initialized", [:])
        try connection.send("textDocument/didOpen", [
            "textDocument": ["uri": uri, "languageId": "swift", "version": 1, "text": source]
        ])
        defer {
            try? connection.send("textDocument/didClose", ["textDocument": ["uri": uri]])
            _ = try? connection.request("shutdown", [:])
            try? connection.send("exit", [:])
        }
        let position: [String: Any] = ["textDocument": ["uri": uri], "position": ["line": line - 1, "character": column - 1]]
        let result = try connection.request("textDocument/hover", position) as? [String: Any]
        let definitions = navigation || references ?
            try sites(connection.request("textDocument/definition", position), workspace: workspace) : nil
        var usages: [SymbolSite]?
        if references {
            var parameters = position
            parameters["context"] = ["includeDeclaration": false]
            usages = try sites(connection.request("textDocument/references", parameters), workspace: workspace)
        }
        let relevantPaths = Set([path] + (definitions ?? []).map(\.path))
        let targets = graph?.targets.filter { !$0.sources.allSatisfy { !relevantPaths.contains($0) } }.map(\.name)
        return SymbolInspection(provider: provider, location: Location(path, line), column: column,
                                hover: description(result?["contents"]).map { String($0.prefix(6_000)) },
                                definitions: definitions, references: usages, targets: targets)
    }

    private static func sites(_ value: Any?, workspace: Workspace) -> [SymbolSite] {
        let rows = value as? [[String: Any]] ?? (value as? [String: Any]).map { [$0] } ?? []
        let sites = rows.prefix(300).compactMap { row -> SymbolSite? in
            guard let uri = row["targetUri"] as? String ?? row["uri"] as? String,
                  let url = URL(string: uri), url.isFileURL, let path = workspace.relativePath(url),
                  let range = row["targetSelectionRange"] as? [String: Any] ?? row["range"] as? [String: Any],
                  let start = range["start"] as? [String: Int],
                  let line = start["line"], let column = start["character"],
                  (0..<1_000_000).contains(line), (0..<1_000_000).contains(column) else { return nil }
            return SymbolSite(path: path, line: line + 1, column: column + 1)
        }
        return Array(Set(sites).sorted { ($0.path, $0.line, $0.column) < ($1.path, $1.line, $1.column) }.prefix(60))
    }

    private static func description(_ contents: Any?) -> String? {
        switch contents {
        case let text as String: text
        case let marked as [String: Any]: marked["value"] as? String
        case let entries as [Any]: entries.compactMap(description).joined(separator: "\n\n")
        default: nil
        }
    }
}

private final class SourceKitConnection {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let finished = DispatchSemaphore(value: 0)
    private let deadline = Date().addingTimeInterval(20)
    private var nextID = 0
    private var buffered = Data()
    private static let separator = Data([13, 10, 13, 10])

    init(workspace: Workspace) throws {
        #if os(macOS)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["sourcekit-lsp"]
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        #else
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["sourcekit-lsp"]
        #endif
        process.currentDirectoryURL = workspace.root
        process.standardOutput = output
        process.standardInput = input
        process.standardError = FileHandle.nullDevice
        let finished = self.finished
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
    }

    deinit {
        try? input.fileHandleForWriting.close()
        if process.isRunning, finished.wait(timeout: .now() + .milliseconds(150)) == .timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + .milliseconds(500)) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                process.waitUntilExit()
            }
        }
        try? output.fileHandleForReading.close()
    }

    func send(_ method: String, _ params: [String: Any]) throws {
        try write(["jsonrpc": "2.0", "method": method, "params": params])
    }

    func request(_ method: String, _ params: [String: Any]) throws -> Any? {
        nextID += 1
        let id = nextID
        try write(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
        while true {
            let response = try readMessage()
            if response["method"] != nil {
                if let requestID = response["id"] {
                    if response["method"] as? String == "workspace/configuration" {
                        let params = response["params"] as? [String: Any]
                        let items = params?["items"] as? [Any] ?? []
                        try write(["jsonrpc": "2.0", "id": requestID, "result": items.map { _ in NSNull() }])
                    } else {
                        try write(["jsonrpc": "2.0", "id": requestID,
                                   "error": ["code": -32601, "message": "Client method unavailable"]])
                    }
                }
                continue
            }
            guard response["id"] as? Int == id else { continue }
            if let error = response["error"] as? [String: Any] {
                throw ForgeError.message("SourceKit-LSP \(method): \(error["message"] as? String ?? "request failed")")
            }
            return response["result"]
        }
    }

    private func write(_ message: [String: Any]) throws {
        guard process.isRunning else { throw ForgeError.message("SourceKit-LSP is unavailable or exited.") }
        let data = try JSONSerialization.data(withJSONObject: message)
        guard data.count <= 4_000_000 else { throw ForgeError.message("SourceKit-LSP input exceeds 4 MB.") }
        let frame = Data("Content-Length: \(data.count)\r\n\r\n".utf8) + data
        let descriptor = input.fileHandleForWriting.fileDescriptor
        let flags = fcntl(descriptor, F_GETFL)
        if flags >= 0 { _ = fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) }
        try frame.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                try wait(descriptor, event: POLLOUT)
                #if os(macOS)
                let count = Darwin.write(descriptor, bytes.baseAddress?.advanced(by: offset), bytes.count - offset)
                #else
                let count = Glibc.write(descriptor, bytes.baseAddress?.advanced(by: offset), bytes.count - offset)
                #endif
                if count < 0 && (errno == EAGAIN || errno == EINTR) { continue }
                guard count > 0 else { throw ForgeError.message("Could not write to SourceKit-LSP.") }
                offset += count
            }
        }
    }

    private func readMessage() throws -> [String: Any] {
        while buffered.range(of: Self.separator) == nil {
            guard buffered.count < 8192 else { throw ForgeError.message("Invalid SourceKit-LSP frame header.") }
            try readMore()
        }
        guard let separator = buffered.range(of: Self.separator) else { throw ForgeError.message("Missing LSP header.") }
        let header = String(decoding: buffered[..<separator.lowerBound], as: UTF8.self)
        let field = header.components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix("content-length:") }
        guard let length = field.flatMap({ Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) }),
              (1...1_000_000).contains(length) else { throw ForgeError.message("Invalid SourceKit-LSP frame length.") }
        let bodyOffset = buffered.distance(from: buffered.startIndex, to: separator.upperBound)
        while buffered.count < bodyOffset + length { try readMore() }
        let body = buffered.dropFirst(bodyOffset).prefix(length)
        let message = try JSONSerialization.jsonObject(with: Data(body)) as? [String: Any]
        buffered = Data(buffered.dropFirst(bodyOffset + length))
        guard let message else { throw ForgeError.message("Invalid SourceKit-LSP message.") }
        return message
    }

    private func readMore() throws {
        let descriptor = output.fileHandleForReading.fileDescriptor
        try wait(descriptor, event: POLLIN)
        var bytes = [UInt8](repeating: 0, count: 8192)
        let count = bytes.withUnsafeMutableBytes { memory in read(descriptor, memory.baseAddress, memory.count) }
        guard count > 0 else { throw ForgeError.message("SourceKit-LSP exited before returning a response.") }
        buffered.append(contentsOf: bytes.prefix(count))
    }

    private func wait(_ descriptor: Int32, event: Int32) throws {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { throw ForgeError.message("SourceKit-LSP exceeded its 20-second deadline.") }
        var state = pollfd(fd: descriptor, events: Int16(event), revents: 0)
        let status = poll(&state, 1, Int32(remaining * 1000))
        guard status > 0, state.revents & Int16(event) != 0 else {
            throw ForgeError.message(status == 0 ? "SourceKit-LSP exceeded its 20-second deadline." : "SourceKit-LSP closed its transport.")
        }
    }
}
