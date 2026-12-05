import Foundation

final class UpdateChecker {
    func check(_ app: AppRecord) async -> UpdateResult? {
        if let feed = sparkleFeed(for: app.path), let result = await checkSparkle(feed: feed) {
            return result
        }
        if !app.bundleID.isEmpty, let result = await checkAppStore(bundleID: app.bundleID) {
            return result
        }
        if let result = await checkSteam(app: app) {
            return result
        }
        if let result = await checkHomebrew(app: app) {
            return result
        }
        if let result = await checkKnownGitHub(app: app) {
            return result
        }
        if let result = await checkCanon(app: app) {
            return result
        }
        if let result = await checkGitLab(app: app) {
            return result
        }
        if let result = await checkSOFA(app: app) {
            return result
        }
        return nil
    }

    private func sparkleFeed(for appURL: URL) -> URL? {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let raw = plist["SUFeedURL"] as? String else { return nil }
        return URL(string: raw)
    }

    private func checkSparkle(feed: URL) async -> UpdateResult? {
        guard let (data, _) = try? await URLSession.shared.data(from: feed),
              let xml = String(data: data, encoding: .utf8) else { return nil }
        let parser = SparkleFeedParser()
        guard let result = parser.parse(xml: xml) else { return nil }
        return UpdateResult(latestVersion: result.version, sourceName: "Sparkle appcast",
                            sourceURL: result.downloadURL, brewToken: nil, appStoreURL: nil)
    }

    private func checkAppStore(bundleID: String) async -> UpdateResult? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [URLQueryItem(name: "bundleId", value: bundleID),
                                 URLQueryItem(name: "country", value: "gr")]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let item = results.first,
              let version = item["version"] as? String else { return nil }
        let storeURL = (item["trackViewUrl"] as? String).flatMap(URL.init(string:))
        return UpdateResult(latestVersion: version, sourceName: "Mac App Store catalog",
                            sourceURL: storeURL, brewToken: nil, appStoreURL: storeURL)
    }

    private func checkSteam(app: AppRecord) async -> UpdateResult? {
        // ScreenPlay on Steam uses App ID 672870. Compare Steam's public build ID
        // with the build ID in the user's local appmanifest, not macOS's generic
        // CFBundleShortVersionString (often just "1.0").
        guard app.name.normalizedAppToken == "screenplay",
              let installedBuildID = steamInstalledBuildID(appID: "672870", appPath: app.path),
              let url = URL(string: "https://api.steamcmd.net/v1/info/672870") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("MacUpdateScanner/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObject = json["data"] as? [String: Any],
              let appInfo = dataObject["672870"] as? [String: Any],
              let depots = appInfo["depots"] as? [String: Any],
              let branches = depots["branches"] as? [String: Any],
              let publicBranch = branches["public"] as? [String: Any],
              let latestBuildID = publicBranch["buildid"] as? String else {
            return nil
        }

        return UpdateResult(
            latestVersion: latestBuildID,
            sourceName: "Steam Public Branch",
            sourceURL: URL(string: "https://store.steampowered.com/app/672870/"),
            brewToken: nil,
            appStoreURL: nil,
            installedVersionOverride: installedBuildID
        )
    }

    private func steamInstalledBuildID(appID: String, appPath: URL) -> String? {
        let fileManager = FileManager.default
        let steamRoot = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Steam", isDirectory: true)

        var libraryRoots: [URL] = [steamRoot]
        let libraryFoldersURL = steamRoot
            .appendingPathComponent("steamapps", isDirectory: true)
            .appendingPathComponent("libraryfolders.vdf")

        if let contents = try? String(contentsOf: libraryFoldersURL, encoding: .utf8),
           let regex = try? NSRegularExpression(pattern: #""path"\s+"([^"]+)""#) {
            let range = NSRange(contents.startIndex..<contents.endIndex, in: contents)
            for match in regex.matches(in: contents, range: range) {
                guard let pathRange = Range(match.range(at: 1), in: contents) else { continue }
                let rawPath = String(contents[pathRange]).replacingOccurrences(of: #"\\\\"#, with: #"\"#)
                libraryRoots.append(URL(fileURLWithPath: rawPath, isDirectory: true))
            }
        }

        let resolvedAppPath = appPath.resolvingSymlinksInPath().standardizedFileURL.path
        let buildRegex = try? NSRegularExpression(pattern: #"(?m)^\s*"buildid"\s+"(\d+)""#)
        let appIDRegex = try? NSRegularExpression(pattern: #"(?m)^\s*"appid"\s+"(\d+)""#)
        let installDirRegex = try? NSRegularExpression(pattern: #"(?m)^\s*"installdir"\s+"([^"]+)""#)

        var seenRoots = Set<String>()
        for libraryRoot in libraryRoots {
            let normalizedRoot = libraryRoot.standardizedFileURL
            guard seenRoots.insert(normalizedRoot.path).inserted else { continue }

            let steamApps = normalizedRoot.appendingPathComponent("steamapps", isDirectory: true)
            let manifestURL = steamApps.appendingPathComponent("appmanifest_\(appID).acf")
            guard let manifest = try? String(contentsOf: manifestURL, encoding: .utf8) else { continue }

            let manifestRange = NSRange(manifest.startIndex..<manifest.endIndex, in: manifest)
            guard let appIDRegex,
                  let appIDMatch = appIDRegex.firstMatch(in: manifest, range: manifestRange),
                  let appIDRange = Range(appIDMatch.range(at: 1), in: manifest),
                  String(manifest[appIDRange]) == appID,
                  let installDirRegex,
                  let installMatch = installDirRegex.firstMatch(in: manifest, range: manifestRange),
                  let installRange = Range(installMatch.range(at: 1), in: manifest),
                  let buildRegex,
                  let buildMatch = buildRegex.firstMatch(in: manifest, range: manifestRange),
                  let buildRange = Range(buildMatch.range(at: 1), in: manifest) else {
                continue
            }

            let installDirectory = steamApps
                .appendingPathComponent("common", isDirectory: true)
                .appendingPathComponent(String(manifest[installRange]), isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL.path

            // Do not mark an unrelated copy of ScreenPlay as Steam-managed.
            guard resolvedAppPath == installDirectory
                    || resolvedAppPath.hasPrefix(installDirectory + "/") else {
                continue
            }

            return String(manifest[buildRange])
        }

        return nil
    }

    private func checkHomebrew(app: AppRecord) async -> UpdateResult? {
        // Curated aliases let us verify common apps even when they were not installed with Homebrew.
        // Match exact bundle identifiers first, then exact normalized display names.
        let knownTokensByBundleID: [String: String] = [
            "com.google.Chrome": "google-chrome",
            "org.videolan.vlc": "vlc",
            "us.zoom.xos": "zoom",
            "com.windscribe.Windscribe": "windscribe",
            "com.colliderli.iina": "iina",
            "com.canon.EOS_Utility": "canon-eos-utility",
            "com.playstation.RemotePlay": "sony-ps-remote-play",
            "com.viber.osx": "viber"
        ]
        let knownTokensByName: [String: String] = [
            "googlechrome": "google-chrome",
            "vlc": "vlc",
            "zoom": "zoom",
            "windscribe": "windscribe",
            "iina": "iina",
            "canoneosutility": "canon-eos-utility",
            "remoteplay": "sony-ps-remote-play",
            "rakutenviber": "viber",
            "stremio": "stremio@beta",
            "qbittorrent": "qbittorrent"
        ]

        var candidateToken = knownTokensByBundleID[app.bundleID]
            ?? knownTokensByName[app.name.normalizedAppToken]

        // Preserve support for apps actually installed through Homebrew Cask.
        if candidateToken == nil, let brew = findBrew() {
            let output = run(brew, arguments: ["list", "--cask", "--versions"])
            let appToken = app.name.normalizedAppToken
            candidateToken = output.split(separator: "\n").compactMap { line -> String? in
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                guard parts.count >= 2 else { return nil }
                let token = String(parts[0])
                let normalized = token.normalizedAppToken
                return normalized == appToken ? token : nil
            }.first
        }

        guard let token = candidateToken,
              let url = URL(string: "https://formulae.brew.sh/api/cask/\(token).json"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = json["version"] as? String,
              version.lowercased() != "latest" else { return nil }
        return UpdateResult(latestVersion: version, sourceName: "Homebrew Cask",
                            sourceURL: URL(string: "https://formulae.brew.sh/cask/\(token)"),
                            brewToken: token, appStoreURL: nil)
    }

    private func checkKnownGitHub(app: AppRecord) async -> UpdateResult? {
        // Deliberately small, explicit mapping. Do not infer a GitHub project from a bundle ID.
        let repositories: [String: String] = [
            "org.videolan.vlc": "videolan/vlc",
            "com.microsoft.visual-studio-code": "microsoft/vscode",
            "com.github.wez.wezterm": "wez/wezterm",
            "com.colliderli.iina": "iina/iina"
        ]
        guard let repo = repositories[app.bundleID],
              let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("MacUpdateScanner/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return nil }
        let releaseURL = (json["html_url"] as? String).flatMap(URL.init(string:))
        return UpdateResult(latestVersion: tag, sourceName: "GitHub Releases", sourceURL: releaseURL,
                            brewToken: nil, appStoreURL: nil)
    }


    private func checkCanon(app: AppRecord) async -> UpdateResult? {
        // Canon product pages are mirrored across official regional support sites.
        // Try more than one official mirror because regional endpoints can intermittently fail.
        let nameToken = app.name.lowercased().filter { $0.isLetter || $0.isNumber }
        let entry: (issue: String, product: String, mirrors: [String])?

        switch app.bundleID {
        case "jp.co.canon.ij.scanutilitylite":
            entry = ("0200531785", "IJ Scan Utility Lite", [
                "https://asia.canon/en/support/0200531785",
                "https://my.canon/en/support/0200531785"
            ])
        case "jp.co.canon.cnwidar":
            entry = ("0200525929", "Wi-Fi Connection Assistant", [
                "https://my.canon/en/support/0200525929",
                "https://in.canon/en/support/0200525910",
                "https://id.canon/id/support/0200525910"
            ])
        default:
            switch nameToken {
            case "canonscanutilitylite":
                entry = ("0200531785", "IJ Scan Utility Lite", [
                    "https://asia.canon/en/support/0200531785",
                    "https://my.canon/en/support/0200531785"
                ])
            case "wificonnectionassistant", "canonwificonnectionassistant":
                entry = ("0200525929", "Wi-Fi Connection Assistant", [
                    "https://my.canon/en/support/0200525929",
                    "https://in.canon/en/support/0200525910",
                    "https://id.canon/id/support/0200525910"
                ])
            default:
                entry = nil
            }
        }

        guard let entry else { return nil }

        for rawURL in entry.mirrors {
            guard let url = URL(string: rawURL) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue("MacUpdateScanner/1.0 (macOS app update checker)", forHTTPHeaderField: "User-Agent")
            request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
            request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let html = String(data: data, encoding: .utf8) else {
                continue
            }

            let decoded = html
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .replacingOccurrences(of: "&#160;", with: " ")
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&#46;", with: ".")
                .replacingOccurrences(of: "&ndash;", with: "-")
                .replacingOccurrences(of: "&mdash;", with: "-")
                .replacingOccurrences(of: "\u{00a0}", with: " ")
            let plainText = decoded.replacingOccurrences(
                of: "<[^>]+>",
                with: " ",
                options: .regularExpression
            ).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

            // Prefer a version next to the exact product heading. This avoids
            // accidentally picking an unrelated version elsewhere on Canon's page.
            let escapedProduct = NSRegularExpression.escapedPattern(for: entry.product)
            let patterns = [
                "\(escapedProduct)\\s+Ver\\.?\\s*([0-9]+(?:\\.[0-9]+)+)",
                "File version\\s*:\\s*([0-9]+(?:\\.[0-9]+)+)"
            ]

            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern,
                                                           options: [.caseInsensitive]) else {
                    continue
                }
                let range = NSRange(plainText.startIndex..<plainText.endIndex, in: plainText)
                if let match = regex.firstMatch(in: plainText, range: range),
                   let versionRange = Range(match.range(at: 1), in: plainText) {
                    let version = String(plainText[versionRange])
                    return UpdateResult(latestVersion: version, sourceName: "Canon Support",
                                        sourceURL: url, brewToken: nil, appStoreURL: nil)
                }
            }
        }
        return nil
    }

    private func checkGitLab(app: AppRecord) async -> UpdateResult? {
        // GitLab's public Releases API is supported for explicitly mapped projects.
        // Never infer a project from a bundle identifier or app name.
        let repositories: [String: String] = [:] // Add verified bundle-ID to GitLab project mappings here.
        let infoURL = app.path.appendingPathComponent("Contents/Info.plist")
        let plist = (try? Data(contentsOf: infoURL)).flatMap {
            try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil) as? [String: Any]
        }
        let project = repositories[app.bundleID] ?? (plist?["GitLabProjectPath"] as? String)
        guard let project, !project.isEmpty else { return nil }
        let encodedProject = project.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? project
        guard let url = URL(string: "https://gitlab.com/api/v4/projects/\(encodedProject)/releases/permalink/latest") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.setValue("MacUpdateScanner/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return nil }
        let releaseURL = (json["_links"] as? [String: Any])?["self"] as? String
        return UpdateResult(latestVersion: tag, sourceName: "GitLab Releases",
                            sourceURL: releaseURL.flatMap(URL.init(string:)),
                            brewToken: nil, appStoreURL: nil)
    }

    private func checkSOFA(app: AppRecord) async -> UpdateResult? {
        // SOFA is an Apple-platform feed, not a third-party app catalog.
        // Use it only for Safari, whose releases are represented in the Safari feed.
        guard app.bundleID == "com.apple.Safari" || app.name.localizedCaseInsensitiveCompare("Safari") == .orderedSame,
              let url = URL(string: "https://sofafeed.macadmins.io/v2/safari_data_feed.json"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let versions = json["OSVersions"] as? [[String: Any]] else { return nil }

        for entry in versions {
            let platform = (entry["OSVersion"] as? String) ?? (entry["OSName"] as? String) ?? ""
            guard platform.localizedCaseInsensitiveContains("Safari"),
                  let latest = entry["Latest"] as? [String: Any],
                  let version = latest["ProductVersion"] as? String else { continue }
            return UpdateResult(latestVersion: version, sourceName: "SOFA Apple Updates",
                                sourceURL: URL(string: "https://sofa.macadmins.io/"),
                                brewToken: nil, appStoreURL: nil)
        }
        return nil
    }

    private func findBrew() -> String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    @discardableResult
    private func run(_ executable: String, arguments: [String]) -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = Pipe()
        do { try process.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

private final class SparkleFeedParser: NSObject, XMLParserDelegate {
    private var inItem = false
    private var currentVersion: String?
    private var currentDownload: URL?
    private var found: (version: String, downloadURL: URL?)?

    func parse(xml: String) -> (version: String, downloadURL: URL?)? {
        guard let data = xml.data(using: .utf8) else { return nil }
        let parser = XMLParser(data: data)
        parser.delegate = self
        _ = parser.parse()
        return found
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        if elementName == "item" { inItem = true; currentVersion = nil; currentDownload = nil }
        guard inItem else { return }
        if elementName == "enclosure" {
            if let raw = attributeDict["url"] { currentDownload = URL(string: raw) }
            currentVersion = attributeDict.first(where: { $0.key.lowercased().hasSuffix(":version") })?.value
                ?? attributeDict["version"]
                ?? attributeDict.first(where: { $0.key.lowercased().hasSuffix(":shortversionstring") })?.value
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        // Many feeds expose the version as an enclosure attribute; handled below as a fallback.
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "item" {
            if let version = currentVersion, found == nil { found = (version, currentDownload) }
            inItem = false
        }
    }
}
