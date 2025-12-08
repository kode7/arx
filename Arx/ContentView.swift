import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showConsole = true

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            toolbar
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // Main content
            if appState.currentFile != nil {
                HSplitView {
                    // Preview area
                    previewArea
                        .frame(minWidth: 400)

                    if showConsole {
                        // Console
                        ConsoleView(messages: appState.consoleOutput)
                            .frame(minWidth: 250, idealWidth: 300)
                    }
                }
            } else {
                // Drop zone when no file
                FileDropView { url in
                    appState.openFile(url: url)
                }
            }
        }
        .frame(minWidth: 800, minHeight: 600)
    }

    private var toolbar: some View {
        HStack {
            // File info
            if let file = appState.currentFile {
                Image(systemName: "doc.text")
                    .foregroundColor(.secondary)
                Text(file.name)
                    .fontWeight(.medium)
            } else {
                Text("No file open")
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Status indicator
            if appState.isRunning {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    if let port = appState.serverPort {
                        Text("Running on port \(port)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        Text("Starting...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            // Controls
            HStack(spacing: 12) {
                Button(action: {
                    if appState.isRunning {
                        appState.stop()
                    } else {
                        appState.run()
                    }
                }) {
                    Label(
                        appState.isRunning ? "Stop" : "Run",
                        systemImage: appState.isRunning ? "stop.fill" : "play.fill"
                    )
                }
                .disabled(appState.currentFile == nil)
                .keyboardShortcut("r", modifiers: .command)

                Button(action: { showConsole.toggle() }) {
                    Image(systemName: showConsole ? "terminal.fill" : "terminal")
                }
                .help("Toggle Console")
            }
        }
    }

    @ViewBuilder
    private var previewArea: some View {
        if appState.isRunning, let port = appState.serverPort {
            WebPreviewView(port: port)
        } else if appState.currentFile != nil {
            VStack(spacing: 16) {
                Image(systemName: "play.circle")
                    .font(.system(size: 48))
                    .foregroundColor(.secondary)
                Text("Press Run to start the preview")
                    .foregroundColor(.secondary)
                Button("Run") {
                    appState.run()
                }
                .keyboardShortcut(.return, modifiers: .command)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.textBackgroundColor))
        } else {
            Color(NSColor.textBackgroundColor)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
