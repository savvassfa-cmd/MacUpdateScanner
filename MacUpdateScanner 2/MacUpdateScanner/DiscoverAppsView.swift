import SwiftUI

private struct CatalogApp: Identifiable {
    let id: String
    let name: String
    let category: String
    let description: String
    let developer: String
    let brewToken: String?
    let downloadURL: URL
    let websiteURL: URL
    let compatibility: String
    let featured: Bool

    var canUseHomebrew: Bool { brewToken != nil }
}

struct DiscoverAppsView: View {
    @State private var searchText = ""
    @State private var selectedCategory = "All"
    @State private var selectedApp: CatalogApp?
    @State private var confirmingInstall: CatalogApp?
    @State private var installingID: String?
    @State private var statusMessage: String?
    @State private var installError = false

    private let categories = ["All", "Productivity", "Internet", "Multimedia", "Utilities", "Security", "Development"]

    private var brewPath: String? {
        ["/usr/local/bin/brew", "/opt/homebrew/bin/brew"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var filteredApps: [CatalogApp] {
        catalog.filter { app in
            let matchesCategory = selectedCategory == "All" || app.category == selectedCategory
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty
                || app.name.localizedCaseInsensitiveContains(query)
                || app.developer.localizedCaseInsensitiveContains(query)
                || app.description.localizedCaseInsensitiveContains(query)
            return matchesCategory && matchesSearch
        }
        .sorted { lhs, rhs in
            if lhs.featured != rhs.featured { return lhs.featured && !rhs.featured }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Discover Apps").font(.title2.weight(.semibold))
                Text("Explore useful Mac apps and install them from trusted sources.")
                    .font(.callout).foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search apps or developers", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(9)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.self) { category in
                        Button(category) { selectedCategory = category }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(selectedCategory == category ? .accentColor : .secondary)
                    }
                }
            }

            HStack {
                Text("\(filteredApps.count) applications").font(.caption).foregroundColor(.secondary)
                Spacer()
                if brewPath == nil {
                    Label("Homebrew not detected", systemImage: "info.circle")
                        .font(.caption2).foregroundColor(.secondary)
                } else {
                    Label("One-click install available", systemImage: "checkmark.circle")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(filteredApps) { app in
                        catalogCard(app)
                    }
                }
                .padding(.bottom, 8)
            }

            if let statusMessage {
                Label(statusMessage, systemImage: installError ? "exclamationmark.triangle" : "info.circle")
                    .font(.caption)
                    .foregroundColor(installError ? .orange : .secondary)
                    .textSelection(.enabled)
            }

            Text("Installations use the official Homebrew cask when available. Otherwise, the app's official download page opens in your browser. Review each installer before proceeding.")
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding(20)
        .sheet(item: $selectedApp) { app in
            appDetails(app)
                .frame(width: 520, height: 390)
        }
        .alert(item: $confirmingInstall) { app in
            Alert(
                title: Text("Install \(app.name)?"),
                message: Text("MacUpdate Scanner will run Homebrew to install this application. Homebrew may download additional components."),
                primaryButton: .default(Text("Install")) { installWithHomebrew(app) },
                secondaryButton: .cancel()
            )
        }
    }

    private func catalogCard(_ app: CatalogApp) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: iconName(for: app.category))
                    .font(.system(size: 22))
                    .foregroundColor(.accentColor)
                    .frame(width: 42, height: 42)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).font(.system(size: 13, weight: .semibold))
                    Text(app.developer).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if app.featured {
                    Text("PICK").font(.system(size: 8, weight: .bold)).foregroundColor(.orange)
                }
            }
            Text(app.description)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            HStack {
                Text(app.category).font(.caption2).foregroundColor(.secondary)
                Spacer()
                Button("Details") { selectedApp = app }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button(action: { beginInstall(app) }) {
                    if installingID == app.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(app.canUseHomebrew && brewPath != nil ? "Install" : "Download")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(installingID != nil)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.55))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.16), lineWidth: 1))
        .cornerRadius(10)
    }

    private func appDetails(_ app: CatalogApp) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: iconName(for: app.category))
                    .font(.system(size: 30)).foregroundColor(.accentColor)
                    .frame(width: 58, height: 58)
                    .background(Color(NSColor.controlBackgroundColor)).cornerRadius(12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name).font(.title2.weight(.semibold))
                    Text(app.developer).font(.callout).foregroundColor(.secondary)
                }
                Spacer()
            }
            Divider()
            Text(app.description).font(.body)
            detailRow("Category", app.category)
            detailRow("Compatibility", app.compatibility)
            detailRow("Installation", app.canUseHomebrew ? "Homebrew Cask or official download" : "Official download")
            detailRow("Website", app.websiteURL.host ?? app.websiteURL.absoluteString)
            Spacer()
            HStack {
                Button("Official Website") { NSWorkspace.shared.open(app.websiteURL) }
                    .buttonStyle(.bordered)
                Spacer()
                Button(app.canUseHomebrew && brewPath != nil ? "Install with Homebrew" : "Open Download") {
                    selectedApp = nil
                    beginInstall(app)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundColor(.secondary).frame(width: 105, alignment: .leading)
            Text(value).textSelection(.enabled)
            Spacer()
        }
        .font(.caption)
    }

    private func beginInstall(_ app: CatalogApp) {
        if app.canUseHomebrew, brewPath != nil {
            confirmingInstall = app
        } else {
            NSWorkspace.shared.open(app.downloadURL)
            statusMessage = "Opened the official download page for \(app.name). Finish the installation in its installer."
            installError = false
        }
    }

    private func installWithHomebrew(_ app: CatalogApp) {
        guard let brewPath, let token = app.brewToken else {
            NSWorkspace.shared.open(app.downloadURL)
            statusMessage = "Opened the official download page for \(app.name)."
            return
        }

        installingID = app.id
        statusMessage = "Installing \(app.name) with Homebrew…"
        installError = false

        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            let outputPipe = Pipe()
            process.executableURL = URL(fileURLWithPath: brewPath)
            process.arguments = ["install", "--cask", token]
            process.standardOutput = outputPipe
            process.standardError = outputPipe

            do {
                try process.run()
                let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let output = String(data: data, encoding: .utf8) ?? ""
                let summary = String(output.suffix(900))
                let succeeded = process.terminationStatus == 0
                DispatchQueue.main.async {
                    installingID = nil
                    installError = !succeeded
                    statusMessage = succeeded
                        ? "\(app.name) installation finished. Check the Applications folder."
                        : "Homebrew could not install \(app.name) (exit \(process.terminationStatus)). \(summary)"
                }
            } catch {
                DispatchQueue.main.async {
                    installingID = nil
                    installError = true
                    statusMessage = "Could not start Homebrew: \(error.localizedDescription)"
                }
            }
        }
    }

    private func iconName(for category: String) -> String {
        switch category {
        case "Internet": return "globe"
        case "Multimedia": return "play.rectangle"
        case "Utilities": return "wrench.and.screwdriver"
        case "Security": return "lock.shield"
        case "Development": return "chevron.left.forwardslash.chevron.right"
        default: return "square.grid.2x2"
        }
    }

    private let catalog: [CatalogApp] = [
        CatalogApp(id: "chrome", name: "Google Chrome", category: "Internet", description: "A fast, widely used web browser with a large extension ecosystem.", developer: "Google", brewToken: "google-chrome", downloadURL: URL(string: "https://www.google.com/chrome/")!, websiteURL: URL(string: "https://www.google.com/chrome/")!, compatibility: "Intel Mac supported; confirm current macOS requirements", featured: true),
        CatalogApp(id: "firefox", name: "Firefox", category: "Internet", description: "An independent browser focused on privacy, customization and extensions.", developer: "Mozilla", brewToken: "firefox", downloadURL: URL(string: "https://www.mozilla.org/firefox/new/")!, websiteURL: URL(string: "https://www.mozilla.org/firefox/")!, compatibility: "Intel Mac supported; confirm current macOS requirements", featured: true),
        CatalogApp(id: "vlc", name: "VLC", category: "Multimedia", description: "A versatile media player for a wide range of audio and video formats.", developer: "VideoLAN", brewToken: "vlc", downloadURL: URL(string: "https://www.videolan.org/vlc/")!, websiteURL: URL(string: "https://www.videolan.org/")!, compatibility: "Intel Mac supported", featured: true),
        CatalogApp(id: "spotify", name: "Spotify", category: "Multimedia", description: "Music and podcast streaming with desktop playback controls.", developer: "Spotify", brewToken: "spotify", downloadURL: URL(string: "https://www.spotify.com/download/mac/")!, websiteURL: URL(string: "https://www.spotify.com/")!, compatibility: "Check current macOS requirements", featured: true),
        CatalogApp(id: "obs", name: "OBS Studio", category: "Multimedia", description: "Open-source software for screen recording, live streaming and scene composition.", developer: "OBS Project", brewToken: "obs", downloadURL: URL(string: "https://obsproject.com/download")!, websiteURL: URL(string: "https://obsproject.com/")!, compatibility: "Intel builds may vary by release", featured: true),
        CatalogApp(id: "iina", name: "IINA", category: "Multimedia", description: "A modern macOS media player with a clean interface and broad format support.", developer: "IINA Team", brewToken: "iina", downloadURL: URL(string: "https://iina.io/")!, websiteURL: URL(string: "https://iina.io/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "visual-studio-code", name: "Visual Studio Code", category: "Development", description: "A popular code editor with extensions, debugging and source control tools.", developer: "Microsoft", brewToken: "visual-studio-code", downloadURL: URL(string: "https://code.visualstudio.com/Download")!, websiteURL: URL(string: "https://code.visualstudio.com/")!, compatibility: "Intel Mac builds available where offered", featured: true),
        CatalogApp(id: "rectangle", name: "Rectangle", category: "Utilities", description: "Keyboard shortcuts and window snapping to organize your desktop.", developer: "Rectangle", brewToken: "rectangle", downloadURL: URL(string: "https://rectangleapp.com/")!, websiteURL: URL(string: "https://rectangleapp.com/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "the-unarchiver", name: "The Unarchiver", category: "Utilities", description: "Extracts many common archive formats from Finder.", developer: "MacPaw", brewToken: "the-unarchiver", downloadURL: URL(string: "https://theunarchiver.com/")!, websiteURL: URL(string: "https://theunarchiver.com/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "handbrake", name: "HandBrake", category: "Multimedia", description: "Open-source video transcoder for converting video files.", developer: "HandBrake Team", brewToken: "handbrake", downloadURL: URL(string: "https://handbrake.fr/downloads.php")!, websiteURL: URL(string: "https://handbrake.fr/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "bitwarden", name: "Bitwarden", category: "Security", description: "Password manager for securely storing and syncing credentials.", developer: "Bitwarden", brewToken: "bitwarden", downloadURL: URL(string: "https://bitwarden.com/download/")!, websiteURL: URL(string: "https://bitwarden.com/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "transmission", name: "Transmission", category: "Internet", description: "A lightweight BitTorrent client with a straightforward interface.", developer: "Transmission Project", brewToken: "transmission", downloadURL: URL(string: "https://transmissionbt.com/download/")!, websiteURL: URL(string: "https://transmissionbt.com/")!, compatibility: "Check current release requirements", featured: false),
        CatalogApp(id: "discord", name: "Discord", category: "Internet", description: "Voice, video and text communication for communities and teams.", developer: "Discord", brewToken: "discord", downloadURL: URL(string: "https://discord.com/download")!, websiteURL: URL(string: "https://discord.com/")!, compatibility: "Check current macOS requirements", featured: false),
        CatalogApp(id: "qbittorrent", name: "qBittorrent", category: "Internet", description: "A free, open-source BitTorrent client with a familiar desktop interface.", developer: "qBittorrent Project", brewToken: "qbittorrent", downloadURL: URL(string: "https://www.qbittorrent.org/download")!, websiteURL: URL(string: "https://www.qbittorrent.org/")!, compatibility: "Intel Mac supported by available builds", featured: false)
    ]
}
