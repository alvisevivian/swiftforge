import Foundation

struct ProjectMetadata {
    var kinds: Set<String> = []
    var platforms: Set<TargetPlatform> = []
    var configurations: Set<String> = []
    var families: Set<String> = []
    var sdks: Set<String> = []
    var dependencies: Set<String> = []
    var frameworks: Set<String> = []
    var evidence: [Evidence] = []

    mutating func inspect(_ path: String, _ text: String) {
        let name = (path as NSString).lastPathComponent
        switch name {
        case "Package.swift":
            kinds.insert("Swift package")
            if text.range(of: #"\.library\s*\("#, options: .regularExpression) != nil { kinds.insert("Swift library") }
            let platformPattern = #"\.(iOS|macOS|watchOS|tvOS|visionOS|macCatalyst)\s*\(\s*(?:\.v([0-9_]+)|"([0-9.]+)")"#
            for match in text.captures(platformPattern) {
                let version = (match[1].isEmpty ? match[2] : match[1]).replacingOccurrences(of: "_", with: ".")
                platforms.insert(TargetPlatform(name: match[0], deployment: version, origin: path))
            }
            dependencies.formUnion(text.captures(#"\.package\s*\(\s*(?:name:\s*"[^"]+",\s*)?(?:url|path)\s*:\s*"([^"]+)""#)
                .map { Self.dependencyName($0[0]) })
            for (index, line) in text.components(separatedBy: "\n").enumerated()
            where line.range(of: #"\bbranch:\s*"[^"]+""#, options: .regularExpression) != nil {
                evidence.append(Evidence(id: "dependency.branch", line: index + 1, detail: "Branch requirement in package manifest."))
            }
        case "Package.resolved":
            let json = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
            let modern = json?["pins"] as? [[String: Any]]
            let legacy = (json?["object"] as? [String: Any])?["pins"] as? [[String: Any]]
            for pin in modern ?? legacy ?? [] {
                guard let name = pin["identity"] as? String ?? pin["package"] as? String else { continue }
                let state = pin["state"] as? [String: String] ?? [:]
                dependencies.insert(name + " @ " + (state["version"] ?? state["revision"].map { String($0.prefix(12)) } ?? "unknown"))
            }
        case "project.pbxproj":
            kinds.insert("Xcode project")
            inspectBuildSettings(path, text)
            configurations.formUnion(text.captures(#"(?s)isa\s*=\s*XCBuildConfiguration;(?:(?!\};).|\};\s*(?!\s*\w+\s*=\s*\{))*?\bname\s*=\s*"?([^";\n]+)"?;"#)
                .map { $0[0].trimmingCharacters(in: .whitespaces) })
            dependencies.formUnion(text.captures(#"repositoryURL\s*=\s*"?([^";]+)"?;"#)
                .map { Self.dependencyName($0[0].trimmingCharacters(in: .whitespaces)) })
            frameworks.formUnion(text.captures(#"\b([\w+]+)\.framework\b"#).map { $0[0] })
            if text.contains("com.apple.product-type.framework") { kinds.insert("Xcode framework") }
            if text.contains("com.apple.product-type.library") { kinds.insert("Xcode library") }
        case "contents.xcworkspacedata":
            if !path.contains(".xcodeproj/") { kinds.insert("Xcode workspace") }
        default:
            if path.hasSuffix(".xcconfig") { inspectBuildSettings(path, text) }
            if path.hasSuffix(".xcstrings") { inspectCatalog(text) }
            if path.hasSuffix(".xcprivacy") || path.hasSuffix(".plist") { inspectPlist(path, text) }
        }
    }

    private mutating func inspectBuildSettings(_ path: String, _ text: String) {
        let keys = ["IPHONEOS_DEPLOYMENT_TARGET": "iOS", "MACOSX_DEPLOYMENT_TARGET": "macOS",
                    "WATCHOS_DEPLOYMENT_TARGET": "watchOS", "TVOS_DEPLOYMENT_TARGET": "tvOS",
                    "XROS_DEPLOYMENT_TARGET": "visionOS"]
        for pair in text.captures(#"\b([A-Z]+_DEPLOYMENT_TARGET)\s*=\s*"?([0-9.]+)"?"#) {
            if let platform = keys[pair[0]] {
                platforms.insert(TargetPlatform(name: platform, deployment: pair[1], origin: path))
            }
        }
        let sdkNames = ["iphoneos": "iOS", "iphonesimulator": "iOS", "macosx": "macOS", "appletvos": "tvOS",
                        "appletvsimulator": "tvOS", "watchos": "watchOS", "watchsimulator": "watchOS",
                        "xros": "visionOS", "xrsimulator": "visionOS"]
        for match in text.captures(#"(?m)\b(?:SDKROOT|SUPPORTED_PLATFORMS)\s*=\s*"?([^";\n]+)"?"#) {
            for sdk in match[0].split(whereSeparator: \.isWhitespace).map(String.init) {
                guard let platform = sdkNames[sdk] else { continue }
                sdks.insert(sdk)
                if !platforms.contains(where: { $0.name == platform && $0.origin == path }) {
                    platforms.insert(TargetPlatform(name: platform, deployment: nil, origin: path))
                }
            }
        }
        for match in text.captures(#"\bTARGETED_DEVICE_FAMILY\s*=\s*"?([\d, ]+)"?"#) {
            let ids = match[0].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            families.formUnion(ids)
            if ids.contains("2") {
                let phoneTargets = platforms.filter { $0.name == "iOS" && $0.origin == path }
                if phoneTargets.isEmpty {
                    platforms.insert(TargetPlatform(name: "iPadOS", deployment: nil, origin: path))
                }
                for target in phoneTargets {
                    platforms.insert(TargetPlatform(name: "iPadOS", deployment: target.deployment, origin: path))
                }
            }
        }
        if text.range(of: #"\bSUPPORTS_MACCATALYST\s*=\s*YES\b"#, options: .regularExpression) != nil {
            platforms.insert(TargetPlatform(name: "macCatalyst", deployment: nil, origin: path))
        }
    }

    private mutating func inspectPlist(_ path: String, _ text: String) {
        let decoded = try? PropertyListSerialization.propertyList(from: Data(text.utf8), options: [], format: nil)
        guard let plist = decoded as? [String: Any] else {
            if path.hasSuffix(".xcprivacy") {
                evidence.append(Evidence(id: "privacy.invalid-manifest", line: 1, detail: "Invalid property-list dictionary."))
            }
            return
        }
        let ats = plist["NSAppTransportSecurity"] as? [String: Any]
        if (ats?["NSAllowsArbitraryLoads"] as? Bool) == true {
            evidence.append(Evidence(id: "security.ats", line: text.line(of: "NSAllowsArbitraryLoads"), detail: "NSAllowsArbitraryLoads is enabled."))
        }
        for key in plist.keys.sorted() where key.hasSuffix("UsageDescription") {
            if let value = plist[key] as? String, value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                evidence.append(Evidence(id: "privacy.usage-description", line: text.line(of: key), detail: key))
            }
        }
    }

    private mutating func inspectCatalog(_ text: String) {
        let json = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
        let strings = json?["strings"] as? [String: [String: Any]] ?? [:]
        var count = 0
        for record in strings.values {
            let localizations = record["localizations"] as? [String: [String: Any]] ?? [:]
            for localization in localizations.values {
                let unit = localization["stringUnit"] as? [String: Any]
                if let state = unit?["state"] as? String, ["stale", "needs_review", "new"].contains(state) { count += 1 }
            }
            if record["extractionState"] as? String == "stale" { count += 1 }
        }
        if count > 0 {
            evidence.append(Evidence(id: "localization.catalog-state", line: 1, detail: "\(count) catalog states need review."))
        }
    }

    private static func dependencyName(_ location: String) -> String {
        let tail = location.split(separator: "/").last.map(String.init) ?? location
        return tail.hasSuffix(".git") ? String(tail.dropLast(4)) : tail
    }
}

extension String {
    func captures(_ pattern: String) -> [[String]] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        return expression.matches(in: self, range: NSRange(startIndex..., in: self)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: self).map { String(self[$0]) } ?? "" }
        }
    }

    func line(of substring: String) -> Int {
        guard let index = range(of: substring)?.lowerBound else { return 1 }
        return self[..<index].count(where: \.isNewline) + 1
    }
}
