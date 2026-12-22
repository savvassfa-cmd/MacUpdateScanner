import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ScannerModel
    @State private var showingUpdateAll = false

    @State private var selectedTab = "Scanner"

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("Section", selection: $selectedTab) {
                Text("My Apps").tag("Scanner")
                Text("Discover Apps").tag("Discover")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            if selectedTab == "Scanner" {
                summary
                toolbar
                Divider()
                if model.apps.isEmpty && !model.isScanning {
                    emptyState
                } else {
                    appList
                }
                footer
            } else {
                DiscoverAppsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
        .alert(item: Binding(get: { model.alertMessage.map(AlertText.init) }, set: { _ in model.alertMessage = nil })) { item in
            Alert(title: Text("MacUpdate Scanner"), message: Text(item.message), dismissButton: .default(Text("OK")))
        }
        .sheet(isPresented: $showingUpdateAll) {
            UpdateAllSheet(
                apps: model.apps.filter { $0.status == .updateAvailable },
                onRescan: {
                    showingUpdateAll = false
                    model.scan()
                }
            )
            .frame(width: 680, height: 650)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                .font(.system(size: 30)).foregroundColor(.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("MacUpdate Scanner").font(.system(size: 22, weight: .semibold))
                Text("Application update discovery for macOS Monterey").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if model.updateCount > 0 {
                Button {
                    showingUpdateAll = true
                } label: {
                    Label("Update All (\(model.updateCount))", systemImage: "arrow.down.circle.fill")
                        .padding(.horizontal, 8).padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .disabled(model.isScanning)
                .help("Review and process all detected updates")
            }
            Button(action: model.scan) {
                Label(model.isScanning ? "Scanning…" : "Scan for Updates", systemImage: "arrow.clockwise")
                    .padding(.horizontal, 8).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isScanning)
        }
        .padding(20)
    }

    private var summary: some View {
        HStack(spacing: 12) {
            SummaryTile(title: "Applications", value: "\(model.apps.count)", icon: "square.grid.2x2", tint: .blue)
            SummaryTile(title: "Updates", value: "\(model.updateCount)", icon: "arrow.down.circle", tint: .orange)
            SummaryTile(title: "Up to date", value: "\(model.upToDateCount)", icon: "checkmark.circle", tint: .green)
            SummaryTile(title: "Unverified", value: "\(model.unverifiedCount)", icon: "questionmark.circle", tint: .secondary)
            SummaryTile(title: "System", value: "\(model.systemAppCount)", icon: "gearshape.2", tint: .secondary)
        }
        .padding(.horizontal, 20).padding(.bottom, 16)
    }

    private var toolbar: some View {
        HStack {
            Picker("Filter", selection: $model.selectedFilter) {
                Text("All").tag("All")
                Text("Updates").tag("Updates")
                Text("Up to date").tag("Up to date")
                Text("Unverified").tag("Unverified")
                Text("System apps").tag("System")
                Text("App Store").tag("App Store")
            }
            .frame(width: 150)
            .labelsHidden()
            TextField("Search applications", text: $model.searchText)
                .textFieldStyle(.roundedBorder).frame(maxWidth: 260)
            Spacer()
            if let date = model.lastScan {
                Text("Last scan: \(date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
    }

    private var appList: some View {
        List(model.visibleApps) { app in
            AppRow(app: app, install: { model.install(app) }, reveal: { model.reveal(app) })
                .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
        }
        .listStyle(.inset)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "macwindow.on.rectangle").font(.system(size: 48)).foregroundColor(.secondary)
            Text("Ready to scan your Mac").font(.title2.weight(.semibold))
            Text("The scanner checks application bundles on the startup disk and mounted volumes, then compares versions against sources it can verify.")
                .font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
            Button("Start Scan", action: model.scan).buttonStyle(.borderedProminent).padding(.top, 6)
            Spacer()
        }
        .padding(30)
    }

    private var footer: some View {
        HStack {
            if model.isScanning { ProgressView().controlSize(.small) }
            Text(model.statusMessage).font(.caption).foregroundColor(.secondary)
            Spacer()
Text("Intel · macOS 12+").font(.caption2).foregroundColor(Color.secondary)        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.title2).foregroundColor(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.title2.weight(.semibold)).monospacedDigit()
                Text(title).font(.caption).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(NSColor.controlBackgroundColor)).cornerRadius(10)
    }
}

private struct AppRow: View {
    let app: AppRecord
    let install: () -> Void
    let reveal: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path.path))
                .resizable().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(app.name).font(.system(size: 13, weight: .semibold))
                    statusBadge
                }
                Text("Installed: \(app.installedVersion)" + (app.latestVersion.map { "  ·  Latest: \($0)" } ?? ""))
                    .font(.caption).foregroundColor(.secondary)
                Text(app.details).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                if app.status == .unverified || app.status == .error {
                    Text("Bundle ID: \(app.bundleID.isEmpty ? "Not available" : app.bundleID)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            if app.canInstall {
                Button("Install / Open") { install() }.buttonStyle(.bordered).controlSize(.small)
            }
            Button(action: reveal) { Image(systemName: "folder") }
                .buttonStyle(.borderless).help("Show in Finder")
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var statusBadge: some View {
        switch app.status {
        case .updateAvailable: Text("UPDATE").font(.system(size: 9, weight: .bold)).foregroundColor(.orange)
        case .upToDate: Text("CURRENT").font(.system(size: 9, weight: .bold)).foregroundColor(.green)
        case .checking: Text("CHECKING").font(.system(size: 9, weight: .bold)).foregroundColor(.blue)
        case .managedBySystem: Text("macOS").font(.system(size: 9, weight: .bold)).foregroundColor(.secondary)
        case .appStoreManaged: Text("APP STORE").font(.system(size: 9, weight: .bold)).foregroundColor(.secondary)
        case .unverified, .error: Text("UNVERIFIED").font(.system(size: 9, weight: .bold)).foregroundColor(.secondary)
        }
    }
}

private struct AlertText: Identifiable {
    let id = UUID()
    let message: String
    init(_ message: String) { self.message = message }
}


private struct UpdateAllSheet: View {
    @Environment(\.dismiss) private var dismiss

    let apps: [AppRecord]
    let onRescan: () -> Void

    @State private var installedCaskTokens: Set<String> = []
    @State private var isLoadingCaskInventory = false
    @State private var homebrewInventoryLoaded = false
    @State private var isRunningHomebrew = false
    @State private var homebrewStatus: String?
    @State private var openedManualIDs: Set<String> = []
    @State private var manualStatus: String?

    private var brewPath: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var automaticApps: [AppRecord] {
        guard brewPath != nil else { return [] }
        return apps.filter { app in
            guard let token = app.brewToken else { return false }
            return installedCaskTokens.contains(token)
        }
    }

    private var automaticIDs: Set<String> {
        Set(automaticApps.map(\.id))
    }

    private var manualApps: [AppRecord] {
        apps.filter { app in
            !automaticIDs.contains(app.id) && (app.appStoreURL != nil || app.sourceURL != nil)
        }
    }

    private var noSourceApps: [AppRecord] {
        let knownIDs = automaticIDs.union(manualApps.map(\.id))
        return apps.filter { !knownIDs.contains($0.id) }
    }

    private var nextManualApp: AppRecord? {
        manualApps.first { !openedManualIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Update All").font(.title2.weight(.semibold))
                    Text("\(apps.count) update(s) found. Review how each one can be installed.")
                        .font(.callout).foregroundColor(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    automaticSection
                    manualSection
                    unavailableSection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let homebrewStatus {
                Text(homebrewStatus)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            if let manualStatus {
                Text(manualStatus)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack {
                Button("Scan Again") { onRescan() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .onAppear(perform: loadHomebrewInventory)
    }

    @ViewBuilder
    private var automaticSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Automatic updates").font(.headline)
                Spacer()
                if isLoadingCaskInventory {
                    ProgressView().controlSize(.small)
                } else {
                    Text("\(automaticApps.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }

            if isLoadingCaskInventory {
                Text("Checking which applications are actually managed by Homebrew…")
                    .font(.caption).foregroundColor(.secondary)
            } else if brewPath == nil {
                Label("Homebrew is not installed. Automatic cask updates are unavailable on this Mac.", systemImage: "info.circle")
                    .font(.caption).foregroundColor(.secondary)
            } else if automaticApps.isEmpty {
                Text("No pending updates are confirmed as installed Homebrew casks. Other applications are listed under manual updates.")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(automaticApps) { app in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).font(.subheadline.weight(.medium))
                            Text("\(app.installedVersion) → \(app.latestVersion ?? "Latest version")")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("Homebrew")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(.secondary)
                    }
                }

                Button {
                    runHomebrewUpdates()
                } label: {
                    if isRunningHomebrew {
                        ProgressView().controlSize(.small)
                        Text("Updating with Homebrew…")
                    } else {
                        Label("Update \(automaticApps.count) Homebrew app(s)", systemImage: "arrow.down.circle")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunningHomebrew || automaticApps.isEmpty)
            }
        }
    }

    @ViewBuilder
    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Manual updates").font(.headline)
                Spacer()
                Text("\(manualApps.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }

            if manualApps.isEmpty {
                Text("There are no manual update sources in this scan.")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(manualApps) { app in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).font(.subheadline.weight(.medium))
                            Text("\(app.sourceName ?? (app.appStoreURL != nil ? "Mac App Store" : "Official source")) · \(app.installedVersion) → \(app.latestVersion ?? "Latest version")")
                                .font(.caption).foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if openedManualIDs.contains(app.id) {
                            Label("Opened", systemImage: "checkmark")
                                .font(.caption2).foregroundColor(.secondary)
                        } else {
                            Button("Open source") { openSource(for: app) }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                }

                Text("Opening a source does not install or verify the update. Complete each update in its own app or installer, then scan again.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    private var unavailableSection: some View {
        if !noSourceApps.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text("Needs attention").font(.headline)
                ForEach(noSourceApps) { app in
                    Text("\(app.name): no installation link is available.")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
        }
    }

    private func loadHomebrewInventory() {
        guard !homebrewInventoryLoaded else { return }
        guard let brewPath else {
            homebrewInventoryLoaded = true
            return
        }

        isLoadingCaskInventory = true
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = ["list", "--cask", "--versions"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        DispatchQueue.global(qos: .utility).async {
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let output = String(data: data, encoding: .utf8) ?? ""
                let tokens = Set(output.split(separator: "\n").compactMap { line -> String? in
                    guard let token = line.split(whereSeparator: { $0.isWhitespace }).first else { return nil }
                    return String(token)
                })

                DispatchQueue.main.async {
                    installedCaskTokens = tokens
                    isLoadingCaskInventory = false
                    homebrewInventoryLoaded = true
                }
            } catch {
                DispatchQueue.main.async {
                    isLoadingCaskInventory = false
                    homebrewInventoryLoaded = true
                    homebrewStatus = "Could not read the Homebrew cask inventory: \(error.localizedDescription)"
                }
            }
        }
    }

    private func runHomebrewUpdates() {
        guard let brewPath else {
            homebrewStatus = "Homebrew is not installed."
            return
        }
        let tokens = Array(Set(automaticApps.compactMap(\.brewToken))).sorted()
        guard !tokens.isEmpty else { return }

        isRunningHomebrew = true
        homebrewStatus = "Homebrew is processing \(tokens.count) cask update(s)…"

        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = ["upgrade", "--cask"] + tokens
        process.standardOutput = pipe
        process.standardError = pipe

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let output = String(data: data, encoding: .utf8) ?? ""
                let shortenedOutput = String(output.suffix(1800))
                let exitCode = process.terminationStatus

                DispatchQueue.main.async {
                    isRunningHomebrew = false
                    if exitCode == 0 {
                        homebrewStatus = "Homebrew finished. Run Scan Again to verify the installed versions."
                    } else {
                        homebrewStatus = "Homebrew exited with code \(exitCode).\n\(shortenedOutput)"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    isRunningHomebrew = false
                    homebrewStatus = "Could not start Homebrew: \(error.localizedDescription)"
                }
            }
        }
    }

    private func openSource(for app: AppRecord) {
        guard let url = app.appStoreURL ?? app.sourceURL else { return }
        if NSWorkspace.shared.open(url) {
            openedManualIDs.insert(app.id)
            manualStatus = "Opened the update source for \(app.name). Finish the update there before opening the next one."
        } else {
            manualStatus = "Could not open the update source for \(app.name)."
        }
    }
}
