import SwiftUI

@main
struct ArxApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var recentFilesManager = RecentFilesManager.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Clean up any orphaned processes from previous sessions
        BunRunner.cleanupOrphanedProcesses()

        // Register for app termination to cleanup all processes
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { _ in
            AppState.cleanupAllProcesses()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(recentFilesManager)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open TSX/JSX File...") {
                    openFile()
                }
                .keyboardShortcut("o", modifiers: .command)

                Menu("Open Recent") {
                    ForEach(recentFilesManager.recentFiles, id: \.self) { url in
                        Button(url.lastPathComponent) {
                            openRecentFile(url)
                        }
                    }

                    if !recentFilesManager.recentFiles.isEmpty {
                        Divider()
                        Button("Clear Menu") {
                            recentFilesManager.clearRecentFiles()
                        }
                    }
                }
                .disabled(recentFilesManager.recentFiles.isEmpty)

                Divider()

                Button("Close Tab") {
                    appState.closeCurrentTab()
                }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(appState.tabs.isEmpty)
            }
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .init(filenameExtension: "tsx")!,
            .init(filenameExtension: "jsx")!
        ]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        if panel.runModal() == .OK {
            for url in panel.urls {
                appState.openFile(url: url)
                recentFilesManager.addRecentFile(url)
            }
        }
    }

    private func openRecentFile(_ url: URL) {
        // Start accessing security-scoped resource
        guard url.startAccessingSecurityScopedResource() else {
            // File might have been moved or deleted
            return
        }

        defer {
            url.stopAccessingSecurityScopedResource()
        }

        // Check if file exists
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }

        appState.openFile(url: url)
        recentFilesManager.addRecentFile(url)
    }
}

@MainActor
class AppState: ObservableObject {
    @Published var tabs: [TabItem] = []
    @Published var selectedTabId: UUID?

    // Track all active runners for cleanup on app termination (nonisolated for use from termination handler)
    nonisolated(unsafe) private static var activeRunners: [BunRunner] = []
    nonisolated(unsafe) private static var runnersLock = NSLock()

    var selectedTab: TabItem? {
        guard let id = selectedTabId else { return nil }
        return tabs.first { $0.id == id }
    }

    nonisolated static func registerRunner(_ runner: BunRunner) {
        runnersLock.lock()
        activeRunners.append(runner)
        runnersLock.unlock()
    }

    nonisolated static func unregisterRunner(_ runner: BunRunner) {
        runnersLock.lock()
        activeRunners.removeAll { $0 === runner }
        runnersLock.unlock()
    }

    nonisolated static func cleanupAllProcesses() {
        runnersLock.lock()
        let runners = activeRunners
        activeRunners.removeAll()
        runnersLock.unlock()

        for runner in runners {
            runner.stop()
        }
    }

    func openFile(url: URL) {
        // Check if file is already open
        if let existingTab = tabs.first(where: { $0.file.url == url }) {
            selectedTabId = existingTab.id
            return
        }

        let file = TSXFile(url: url)
        let tab = TabItem(file: file)
        tabs.append(tab)
        selectedTabId = tab.id

        addConsoleMessage(to: tab, "Opened: \(url.lastPathComponent)", type: .info)

        // Auto-run
        run(tab: tab)
    }

    func run(tab: TabItem) {
        tab.isRunning = true
        addConsoleMessage(to: tab, "Starting Bun server...", type: .info)

        let runner = BunRunner(tsxFile: tab.file) { [weak self, weak tab] message in
            Task { @MainActor in
                guard let tab = tab else { return }
                self?.addConsoleMessage(to: tab, message.text, type: message.type)
                if case .serverReady(let port) = message.type {
                    tab.serverPort = port
                }
            }
        }

        tab.bunRunner = runner
        AppState.registerRunner(runner)
        runner.start()
    }

    func stop(tab: TabItem) {
        if let runner = tab.bunRunner {
            AppState.unregisterRunner(runner)
            runner.stop()
        }
        tab.bunRunner = nil
        tab.isRunning = false
        tab.serverPort = nil
        addConsoleMessage(to: tab, "Server stopped", type: .info)
    }

    func closeTab(_ tab: TabItem) {
        stop(tab: tab)

        if let index = tabs.firstIndex(where: { $0.id == tab.id }) {
            tabs.remove(at: index)

            // Select adjacent tab
            if tabs.isEmpty {
                selectedTabId = nil
            } else if index < tabs.count {
                selectedTabId = tabs[index].id
            } else {
                selectedTabId = tabs[max(0, index - 1)].id
            }
        }
    }

    func closeCurrentTab() {
        guard let tab = selectedTab else { return }
        closeTab(tab)
    }

    func addConsoleMessage(to tab: TabItem, _ text: String, type: ConsoleMessageType) {
        tab.consoleOutput.append(ConsoleMessage(text: text, type: type))
    }
}

struct ConsoleMessage: Identifiable {
    let id = UUID()
    let text: String
    let type: ConsoleMessageType
    let timestamp = Date()
}

enum ConsoleMessageType {
    case info
    case error
    case stdout
    case stderr
    case serverReady(Int)
}
