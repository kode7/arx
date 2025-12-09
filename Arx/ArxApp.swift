import SwiftUI

@main
struct ArxApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var recentFilesManager = RecentFilesManager.shared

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
            }
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .init(filenameExtension: "tsx")!,
            .init(filenameExtension: "jsx")!
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            appState.openFile(url: url)
            recentFilesManager.addRecentFile(url)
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
    @Published var currentFile: TSXFile?
    @Published var isRunning = false
    @Published var consoleOutput: [ConsoleMessage] = []
    @Published var serverPort: Int?

    private var bunRunner: BunRunner?

    func openFile(url: URL) {
        // Stop any running server
        stop()

        currentFile = TSXFile(url: url)
        consoleOutput = []
        addConsoleMessage("Opened: \(url.lastPathComponent)", type: .info)

        // Auto-run
        run()
    }

    func run() {
        guard let file = currentFile else { return }

        isRunning = true
        addConsoleMessage("Starting Bun server...", type: .info)

        bunRunner = BunRunner(tsxFile: file) { [weak self] message in
            Task { @MainActor in
                self?.addConsoleMessage(message.text, type: message.type)
                if case .serverReady(let port) = message.type {
                    self?.serverPort = port
                }
            }
        }

        bunRunner?.start()
    }

    func stop() {
        bunRunner?.stop()
        bunRunner = nil
        isRunning = false
        serverPort = nil
        addConsoleMessage("Server stopped", type: .info)
    }

    func addConsoleMessage(_ text: String, type: ConsoleMessageType) {
        consoleOutput.append(ConsoleMessage(text: text, type: type))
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
