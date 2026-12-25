import ArgumentParser
import ForgeCore
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct Dashboard: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Explore project findings, files, diffs, skills and benchmark results.")
    @OptionGroup var location: ProjectOptions
    @Flag(help: "Render one frame without interactive input.") var snapshot = false
    @Flag(help: "Disable all terminal color.") var noColor = false
    @Flag(help: "Disable animated scan progress.") var reducedMotion = false
    @Option(help: "ForgeBench result files to compare.") var benchmark: [String] = []

    func run() throws {
        var dashboard = try TerminalDashboard(workspace: location.workspace(), color: !noColor,
                                              reducedMotion: reducedMotion, benchmarkPaths: benchmark)
        try dashboard.run(snapshot: snapshot)
    }
}

private struct TerminalDashboard {
    enum Tab: String, CaseIterable {
        case findings = "Findings", files = "Files", dependencies = "Dependencies", fixes = "Diffs", bench = "Benchmarks", skills = "Skills"
    }

    let workspace: Workspace
    let color: Bool
    let reducedMotion: Bool
    let benchmarkPaths: [String]
    var engine: Engine
    var audit: Audit?
    var plan: FixPlan?
    var skills: [SkillInfo] = []
    var tab = Tab.findings
    var selected = 0
    var query = ""
    var search = false
    var minimum: Severity?
    var collapsed: Set<String> = []
    var status = ""
    var detailOffset = 0
    var frameRows: [String] = []
    var frameSize = (0, 0)
    private var benchmarkCache: [Row]?
    var pendingSkill: (name: String, update: Bool)?

    init(workspace: Workspace, color: Bool, reducedMotion: Bool, benchmarkPaths: [String]) throws {
        self.workspace = workspace
        self.color = color && ProcessInfo.processInfo.environment["NO_COLOR"] == nil
            && ProcessInfo.processInfo.environment["TERM"] != "dumb"
        self.reducedMotion = reducedMotion
        self.benchmarkPaths = benchmarkPaths
        engine = Engine(workspace: workspace)
        if let catalog = try? SkillCatalog(near: workspace.root) { skills = (try? catalog.list()) ?? [] }
    }

    mutating func run(snapshot: Bool) throws {
        let isTTY = isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1
        let interactive = !snapshot && isTTY && ProcessInfo.processInfo.environment["TERM"] != "dumb"
        if !interactive {
            try refresh(animated: false)
            let size = dimensions()
            let ansi = snapshot && isTTY && color
            write(frame(width: size.0, height: size.1, ansi: ansi) + "\n")
            return
        }
        var original = termios()
        guard tcgetattr(STDIN_FILENO, &original) == 0 else { throw ForgeError.message("Could not read terminal settings.") }
        var raw = original
        cfmakeraw(&raw)
        raw.c_oflag |= tcflag_t(OPOST)
        guard tcsetattr(STDIN_FILENO, TCSAFLUSH, &raw) == 0 else { throw ForgeError.message("Could not enter terminal input mode.") }
        write("\u{1B}[?1049h\u{1B}[?25l")
        defer {
            _ = tcsetattr(STDIN_FILENO, TCSAFLUSH, &original)
            write("\u{1B}[?25h\u{1B}[?1049l")
        }
        try refresh(animated: true)
        var redraw = true
        while true {
            let size = dimensions()
            if redraw || size != frameSize { render(size: size) }
            guard let key = readKey() else { break }
            redraw = !key.isEmpty
            if !redraw { continue }
            if key == "\u{3}" || key == "\u{4}" { break }
            if let pendingSkill {
                self.pendingSkill = nil
                if key == "y" {
                    do {
                        let catalog = try SkillCatalog(near: workspace.root)
                        let destination = workspace.root.appendingPathComponent(".agents/skills")
                        _ = try catalog.install(pendingSkill.name, destination: destination, update: pendingSkill.update)
                        status = "\(pendingSkill.update ? "Updated" : "Installed") \(pendingSkill.name) in .agents/skills"
                    } catch {
                        status = error.localizedDescription
                    }
                } else {
                    status = "Skill operation cancelled"
                }
                continue
            }
            if search {
                if key == "\r" || key == "\u{1B}" { search = false }
                else if key == "\u{7F}" { if !query.isEmpty { query.removeLast() } }
                else if key.count == 1, !key.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) { query.append(key) }
                selected = 0
                continue
            }
            let all = Tab.allCases
            switch key {
            case "q": return
            case "1", "2", "3", "4", "5", "6":
                if let index = Int(key), all.indices.contains(index - 1) {
                    tab = all[index - 1]
                    selected = 0
                    detailOffset = 0
                }
            case "g", "\u{1B}[H": selected = 0; detailOffset = 0
            case "G", "\u{1B}[F": selected = max(0, rows().count - 1); detailOffset = 0
            case "\u{1B}[5~": selected = max(0, selected - max(4, size.1 - 11)); detailOffset = 0
            case "\u{1B}[6~": selected = min(max(0, rows().count - 1), selected + max(4, size.1 - 11)); detailOffset = 0
            case "\t", "l", "\u{1B}[C":
                tab = all[((all.firstIndex(of: tab) ?? 0) + 1) % all.count]
                selected = 0
            case "h", "\u{1B}[D":
                tab = all[((all.firstIndex(of: tab) ?? 0) + all.count - 1) % all.count]
                selected = 0
            case "j", "\u{1B}[B": selected = min(selected + 1, max(rows().count - 1, 0)); detailOffset = 0
            case "k", "\u{1B}[A": selected = max(0, selected - 1); detailOffset = 0
            case "[": detailOffset = max(0, detailOffset - 5)
            case "]": detailOffset += 5
            case "/": search = true; query = ""
            case "\u{1B}": query = ""; selected = 0
            case "s":
                switch minimum {
                case nil: minimum = .warning
                case .warning: minimum = .error
                default: minimum = nil
                }
                selected = 0
            case "r":
                try refresh(animated: true)
                frameRows = []
                selected = min(selected, max(0, rows().count - 1))
            case "i", "u":
                if tab == .skills, rows().indices.contains(selected) {
                    pendingSkill = (rows()[selected].key, key == "u")
                }
            case "\r":
                if tab == .files, rows().indices.contains(selected) {
                    let row = rows()[selected]
                    if row.directory {
                        if collapsed.contains(row.key) { collapsed.remove(row.key) } else { collapsed.insert(row.key) }
                    }
                }
            default:
                break
            }
            if ["\t", "l", "h", "\u{1B}[C", "\u{1B}[D"].contains(key) { detailOffset = 0 }
        }
    }

    private mutating func refresh(animated: Bool) throws {
        let progress: (any DispatchSourceTimer)?
        if animated && !reducedMotion {
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "swiftforge.progress"))
            let renderer = ProgressRenderer()
            timer.schedule(deadline: .now(), repeating: .milliseconds(130))
            timer.setEventHandler { renderer.tick() }
            timer.resume()
            progress = timer
        } else {
            progress = nil
        }
        defer {
            if let progress {
                let stopped = DispatchSemaphore(value: 0)
                progress.setCancelHandler { stopped.signal() }
                progress.cancel()
                stopped.wait()
            }
        }
        let start = Date()
        audit = try engine.audit()
        plan = try engine.fixes(snapshot: audit)
        benchmarkCache = benchmarkRows()
        status = "Analysis complete in \(String(format: "%.2f", Date().timeIntervalSince(start)))s"
    }

    private struct Row {
        let key: String
        let label: String
        let detail: [String]
        var severity: Severity? = nil
        var directory = false
    }

    private func rows() -> [Row] {
        guard let audit else { return [] }
        let items: [Row]
        switch tab {
        case .findings:
            let sorted = audit.findings.sorted {
                ($0.rule.category.rawValue, -$0.severity.rank, $0.location.path, $0.location.line) <
                    ($1.rule.category.rawValue, -$1.severity.rank, $1.location.path, $1.location.line)
            }
            items = sorted.filter { $0.severity.rank >= (minimum?.rank ?? 0) }.map {
                Row(key: $0.rule.id, label: "\($0.severity.rawValue.uppercased())  \($0.rule.category.rawValue) / \($0.rule.title)",
                    detail: [$0.rule.title, "", "\($0.location.path):\($0.location.line)", "\($0.rule.id) · \($0.rule.confidence.rawValue)",
                             "", $0.detail, "", $0.rule.explanation, "", $0.rule.reference], severity: $0.severity)
            }
        case .files:
            var folders: Set<String> = []
            let sources = Dictionary(uniqueKeysWithValues: audit.project.sources.map { ($0.path, $0) })
            var tree: [Row] = []
            for path in audit.project.files {
                let parts = path.split(separator: "/")
                var visible = true
                for depth in 0..<max(0, parts.count - 1) {
                    let folder = parts.prefix(depth + 1).joined(separator: "/")
                    let label = String(repeating: "  ", count: depth) + (collapsed.contains(folder) ? "▸ " : "▾ ") + parts[depth]
                    if folders.insert(folder).inserted {
                        tree.append(Row(key: folder, label: label, detail: [folder, "", "Enter to expand or collapse."], directory: true))
                    }
                    if collapsed.contains(folder) && query.isEmpty { visible = false; break }
                }
                if visible {
                    let file = sources[path]
                    let symbols = file?.symbols.map { "\($0.kind) \($0.name)  ·  line \($0.line)" } ?? []
                    tree.append(Row(key: path,
                                    label: String(repeating: "  ", count: max(0, parts.count - 1)) + (parts.last ?? ""),
                                    detail: [path, "", "Imports  " + (file?.imports.joined(separator: ", ") ?? "—"), ""] + symbols))
                }
            }
            items = tree
        case .dependencies:
            let modules = audit.project.frameworks.map { module in
                let consumers = audit.project.sources.filter { $0.imports.contains(module) }.map(\.path)
                return Row(key: module, label: "import  " + module, detail: [module, "", "Imported by"] + consumers)
            }
            items = audit.project.dependencies.map { Row(key: $0, label: "package  " + $0, detail: [$0, "", "Manifest or lockfile evidence."]) } + modules
        case .fixes:
            let edits = plan?.edits.map {
                Row(key: $0.path, label: "SAFE  \($0.path):\($0.line)", detail: $0.diff.components(separatedBy: "\n"))
            } ?? []
            let review = plan?.reviewRequired.map {
                Row(key: $0.rule.id, label: "REVIEW  \($0.rule.title)", detail: [$0.location.path, "", $0.rule.explanation])
            } ?? []
            items = edits + review
        case .skills:
            items = skills.map {
                Row(key: $0.name, label: "\($0.category) / \($0.name)",
                    detail: [$0.name, "", $0.description, "", "i  Install in project", "u  Update managed skill"])
            }
        case .bench:
            items = benchmarkCache ?? benchmarkRows()
        }
        guard !query.isEmpty else { return items }
        return items.filter { $0.key.localizedCaseInsensitiveContains(query) || $0.label.localizedCaseInsensitiveContains(query)
            || $0.detail.contains { $0.localizedCaseInsensitiveContains(query) } }
    }

    private func benchmarkRows() -> [Row] {
        let stable = ["Benchmarks/Results/v0.2.0-suite.json", "Benchmarks/Results/local-suite.json", "Benchmarks/Results/local-smoke.json"]
        let files = benchmarkPaths.isEmpty ? stable.filter { FileManager.default.fileExists(atPath: $0) } : benchmarkPaths
        return files.flatMap { path -> [Row] in
            let url = URL(fileURLWithPath: path)
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 2_000_000,
                  let data = try? Data(contentsOf: url),
                  let record = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let runs = record["runs"] as? [[String: Any]] else {
                return [Row(key: path, label: "No benchmark results", detail: ["Supply --benchmark <result.json> or run swiftforge benchmark."])]
            }
            let model = record["model"] as? String ?? url.lastPathComponent
            return Dictionary(grouping: runs) { $0["mode"] as? String ?? "unknown" }.sorted { $0.key < $1.key }.map { mode, group in
                let completed = group.filter { $0["success"] as? Bool == true }.count
                let seconds = group.compactMap { $0["seconds"] as? Double }.reduce(0, +)
                let calls = group.compactMap { $0["mcp_calls"] as? Int }.reduce(0, +)
                let tokens = group.compactMap { $0["prompt_tokens"] as? Int }.reduce(0, +)
                let failures = group.filter { $0["success"] as? Bool != true }.compactMap { $0["task"] as? String }
                return Row(key: mode, label: "\(mode)  \(completed)/\(group.count) passed",
                           detail: [model, path, "", "\(completed) of \(group.count) passed",
                                    "\(String(format: "%.1f", seconds)) s total", "\(calls) MCP calls", "\(tokens) reported prompt tokens",
                                    "", "Failed tasks"] + (failures.isEmpty ? ["None"] : failures))
            }
        }
    }

    private func frame(width: Int, height: Int, ansi: Bool) -> String {
        let values = rows()
        let chosen = values.indices.contains(selected) ? values[selected] : nil
        let narrow = width < 78
        let bodyRows = max(4, height - 11)
        let listRows = narrow ? max(2, bodyRows / 2) : bodyRows
        let start = max(0, selected - listRows + 1)
        let listWidth = narrow ? width - 4 : min(max(28, width * 45 / 100), width - 32)
        let detailWidth = narrow ? width - 4 : width - listWidth - 7
        let detail = (chosen?.detail ?? ["No results in the current view."]).flatMap { wrap($0, width: detailWidth) }
        let offset = min(detailOffset, max(0, detail.count - 1))
        let counts = Severity.allCases.map { severity in
            "\(audit?.findings.count { $0.severity == severity } ?? 0) \(severity.rawValue)"
        }.joined(separator: "  ·  ")
        let tabs = Tab.allCases.enumerated().map { index, item in
            let title = narrow && item == .dependencies ? "Deps" : item.rawValue
            let label = narrow ? title : "\(index + 1) \(title)"
            return item == tab ? "[\(label)]" : label
        }.joined(separator: narrow ? " " : "   ")
        var result = [
            "  " + style("◈  SWIFTFORGE", code: "1;38;5;209", ansi: ansi) + "   " +
                style(trim(workspace.root.lastPathComponent, to: width - 24), code: "1", ansi: ansi),
            "  " + trim("\(audit?.project.sources.count ?? 0) Swift files  /  \(counts)", to: width - 4),
            "  " + style(String(repeating: "─", count: width - 4), code: "38;5;239", ansi: ansi),
            "  " + style(trim(tabs, to: width - 4), code: "38;5;209", ansi: ansi),
            "",
            "  " + style(narrow ? "  \(tab.rawValue.uppercased())" : pad("  \(tab.rawValue.uppercased())  ·  \(values.count)", to: listWidth) + "   DETAILS",
                         code: "1;38;5;247", ansi: ansi)
        ]
        for index in 0..<listRows {
            let rowIndex = start + index
            let row = values.indices.contains(rowIndex) ? values[rowIndex] : nil
            let marker = rowIndex == selected && row != nil ? "› " : "  "
            let label = pad(marker + (row?.label ?? ""), to: listWidth)
            let code = rowIndex == selected && row != nil ? "1;38;5;209" : row?.severity == .error ? "38;5;203" : "38;5;252"
            let detailIndex = offset + index
            let right = detail.indices.contains(detailIndex) ? detail[detailIndex] : ""
            result.append("  " + style(label, code: code, ansi: ansi)
                + (narrow ? "" : style(" │ ", code: "38;5;239", ansi: ansi) + diffStyle(right, ansi: ansi)))
        }
        if narrow {
            result.append("  " + style("DETAILS", code: "1;38;5;247", ansi: ansi))
            result += detail.dropFirst(offset).prefix(max(1, bodyRows - listRows - 1)).map { "  " + diffStyle($0, ansi: ansi) }
        }
        let statusLine: String
        if let pendingSkill {
            statusLine = "\(pendingSkill.update ? "Update" : "Install") \(pendingSkill.name) in .agents/skills?  y Confirm"
        } else if search || !query.isEmpty {
            statusLine = "Search / \(query)"
        } else {
            statusLine = "\(status)  ·  Static checks\(audit?.project.truncated == true ? "  ·  Partial inventory" : "")"
        }
        result += [
            "  " + style(String(repeating: "─", count: width - 4), code: "38;5;239", ansi: ansi),
            "  " + trim(statusLine, to: width - 4),
            "  " + style(trim("← → Panels    ↑ ↓ Select    / Search    s Severity    [ ] Details    r Refresh    q Quit", to: width - 4),
                         code: "38;5;247", ansi: ansi)
        ]
        return result.joined(separator: "\r\n")
    }

    private mutating func render(size: (Int, Int)) {
        if frameSize == size && !frameRows.isEmpty {
            let next = frame(width: size.0, height: size.1, ansi: color).components(separatedBy: "\r\n")
            var changes = ""
            for row in 0..<max(frameRows.count, next.count) {
                let old = frameRows.indices.contains(row) ? frameRows[row] : ""
                let new = next.indices.contains(row) ? next[row] : ""
                if old != new { changes += "\u{1B}[\(row + 1);1H\u{1B}[2K" + new }
            }
            if !changes.isEmpty { write(changes) }
            frameRows = next
        } else {
            let next = frame(width: size.0, height: size.1, ansi: color)
            write("\u{1B}[H\u{1B}[2J" + next)
            frameRows = next.components(separatedBy: "\r\n")
            frameSize = size
        }
    }

    private func dimensions() -> (Int, Int) {
        var size = winsize()
        _ = ioctl(STDOUT_FILENO, UInt(TIOCGWINSZ), &size)
        let environment = ProcessInfo.processInfo.environment
        let columns = size.ws_col > 0 ? Int(size.ws_col) : Int(environment["COLUMNS"] ?? "") ?? 106
        let lines = size.ws_row > 0 ? Int(size.ws_row) : Int(environment["LINES"] ?? "") ?? 28
        return (max(28, min(columns, 250)), max(12, min(lines, 100)))
    }

    private func readKey() -> String? {
        var terminal = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        let ready = poll(&terminal, 1, 200)
        if ready == 0 || (ready < 0 && errno == EINTR) { return "" }
        guard ready > 0 else { return nil }
        var byte: UInt8 = 0
        guard read(STDIN_FILENO, &byte, 1) == 1 else { return nil }
        var data = [byte]
        if byte == 27 {
            for _ in 0..<8 {
                var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
                guard poll(&descriptor, 1, 28) == 1, read(STDIN_FILENO, &byte, 1) == 1 else { break }
                data.append(byte)
                if data.count >= 3, (65...90).contains(byte) || byte == 126 { break }
            }
        } else if byte >= 0xC2 {
            let remaining = byte < 0xE0 ? 1 : byte < 0xF0 ? 2 : 3
            for _ in 0..<remaining {
                var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
                guard poll(&descriptor, 1, 28) == 1, read(STDIN_FILENO, &byte, 1) == 1 else { break }
                data.append(byte)
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func trim(_ value: String, to width: Int) -> String {
        let safe = String(value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
        guard safe.count > width else { return safe }
        return String(safe.prefix(max(0, width - 1))) + "…"
    }

    private func pad(_ value: String, to width: Int) -> String {
        let clipped = trim(value, to: width)
        return clipped + String(repeating: " ", count: max(0, width - clipped.count))
    }

    private func wrap(_ value: String, width: Int) -> [String] {
        var remaining = value
        var result: [String] = []
        while remaining.count > width {
            let limit = remaining.index(remaining.startIndex, offsetBy: width)
            let split = remaining[..<limit].lastIndex(of: " ").flatMap {
                remaining.distance(from: remaining.startIndex, to: $0) > width / 2 ? $0 : nil
            } ?? limit
            result.append(trim(String(remaining[..<split]), to: width))
            remaining = String(remaining[split...]).trimmingCharacters(in: .whitespaces)
        }
        return result + [trim(remaining, to: width)]
    }

    private func style(_ value: String, code: String, ansi: Bool) -> String {
        ansi ? "\u{1B}[\(code)m\(value)\u{1B}[0m" : value
    }

    private func diffStyle(_ value: String, ansi: Bool) -> String {
        guard tab == .fixes else { return value }
        if value.hasPrefix("+") { return style(value, code: "38;5;156", ansi: ansi) }
        if value.hasPrefix("-") { return style(value, code: "38;5;203", ansi: ansi) }
        return value
    }
}

private final class ProgressRenderer: @unchecked Sendable {
    private var frame = 0
    // Each instance is accessed only by its private serial dispatch queue.
    func tick() {
        let position = frame % 12
        let bar = String(repeating: "·", count: position) + "━" + String(repeating: "·", count: 11 - position)
        write("\u{1B}[H\u{1B}[2K  SwiftForge  \(bar)  Analyzing project")
        frame += 1
    }
}

private func write(_ text: String) {
    try? FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
}
