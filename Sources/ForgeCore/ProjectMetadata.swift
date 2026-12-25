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
        case "project.xcproj":
            kinds.insert("Xcode project")
            if let manifest = NativeXcodeManifest.parse(text) {
                configurations.formUnion(manifest.configurations ?? [])
                let settings = [manifest.settings ?? [:]] + manifest.targets.map(\.settings)
                for values in settings {
                    let declarations = values.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value);" }
                    inspectBuildSettings(path, declarations.joined(separator: "\n"))
                }
            }
        case "contents.xcworkspacedata":
            if !path.contains(".xcodeproj/") { kinds.insert("Xcode workspace") }
        default:
            if path.hasSuffix(".xcconfig") { inspectBuildSettings(path, text) }
            if path.hasSuffix(".xcstrings") { inspectCatalog(text) }
            if path.hasSuffix(".xcprivacy") || path.hasSuffix(".plist") || path.hasSuffix(".entitlements") { inspectPlist(path, text) }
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
        if let domains = ats?["NSExceptionDomains"] as? [String: [String: Any]] {
            let count = domains.values.count(where: { ($0["NSExceptionAllowsInsecureHTTPLoads"] as? Bool) == true })
            if count > 0 { add("security.ats-domain", text, "NSExceptionAllowsInsecureHTTPLoads", "\(count) domain exceptions allow insecure HTTP.") }
        }
        if path.hasSuffix(".entitlements"), ["get-task-allow", "com.apple.security.get-task-allow"].contains(where: {
            (plist[$0] as? Bool) == true
        }) {
            add("security.debug-entitlement", text, "get-task-allow", "An entitlement file enables debugger attachment.")
        }
        if path.hasSuffix(".xcprivacy") {
            if let records = plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]] {
                let missing = records.count { entry in
                    guard let reasons = entry["NSPrivacyAccessedAPITypeReasons"] as? [String] else { return true }
                    return reasons.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                }
                if missing > 0 { add("privacy.missing-reasons", text, "NSPrivacyAccessedAPITypes", "\(missing) API entries have no declared reasons.") }
            }
            if let domains = plist["NSPrivacyTrackingDomains"] as? [String], !domains.isEmpty,
               (plist["NSPrivacyTracking"] as? Bool) != true {
                add("privacy.tracking-inconsistent", text, "NSPrivacyTrackingDomains", "Tracking domains are set without NSPrivacyTracking enabled.")
            }
        }
        for key in plist.keys.sorted() where key.hasSuffix("UsageDescription") {
            if let value = plist[key] as? String, value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                evidence.append(Evidence(id: "privacy.usage-description", line: text.line(of: key), detail: key))
            }
        }
    }

    private mutating func inspectCatalog(_ text: String) {
        let json = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
        guard let source = json?["sourceLanguage"] as? String, !source.isEmpty,
              let strings = json?["strings"] as? [String: [String: Any]] else {
            add("localization.catalog-invalid", text, "sourceLanguage", "Expected a source language and strings dictionary.")
            return
        }
        var count = 0
        var mismatches = 0
        let regex = #"%(?:([1-9][0-9]*)\$)?(?:[-+#0 ]*\d*(?:\.\d+)?)?(?:hh|ll|[hljztL])?([@diuoxXfFeEgGaAcsp])"#
        func arguments(_ value: String) -> [String] {
            value.replacingOccurrences(of: "%%", with: "").captures(regex).enumerated().map { index, match in
                let position = match[0].isEmpty ? String(index + 1) : match[0]
                return position + ":" + match[1]
            }.sorted()
        }
        func reviewStates(_ dictionary: [String: Any]) -> Int {
            let unit = dictionary["stringUnit"] as? [String: Any]
            let own = ["stale", "needs_review", "new"].contains(unit?["state"] as? String ?? "") ? 1 : 0
            return dictionary.values.compactMap { $0 as? [String: Any] }.reduce(own) { $0 + reviewStates($1) }
        }
        for (key, record) in strings {
            let localizations = record["localizations"] as? [String: [String: Any]] ?? [:]
            let sourceUnit = localizations[source]?["stringUnit"] as? [String: Any]
            let sourceArgs = arguments(sourceUnit?["value"] as? String ?? key)
            for (locale, localization) in localizations {
                count += reviewStates(localization)
                guard locale != source, let unit = localization["stringUnit"] as? [String: Any],
                      let value = unit["value"] as? String else { continue }
                if arguments(value) != sourceArgs { mismatches += 1 }
            }
            if record["extractionState"] as? String == "stale" { count += 1 }
        }
        if mismatches > 0 {
            add("localization.placeholder-mismatch", text, "localizations", "\(mismatches) translations have a different format argument signature.")
        }
        if count > 0 {
            evidence.append(Evidence(id: "localization.catalog-state", line: 1, detail: "\(count) catalog states need review."))
        }
    }

    private mutating func add(_ id: String, _ text: String, _ key: String, _ detail: String) {
        evidence.append(Evidence(id: id, line: text.line(of: key), detail: detail))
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
