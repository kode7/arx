import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showConsole = false

    var body: some View {
        VStack(spacing: 0) {
            // Main content
            if appState.currentFile != nil {
                ZStack {
                    if showConsole {
                        HSplitView {
                            previewArea
                                .frame(minWidth: 400)
                            ConsoleView(messages: appState.consoleOutput)
                                .frame(minWidth: 250, idealWidth: 300)
                        }
                    } else {
                        previewArea
                    }
                }
            } else {
                FileDropView { url in
                    appState.openFile(url: url)
                }
            }

            Divider()

            // Status bar
            statusBar
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(minWidth: 600, minHeight: 400)
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            // Left: Running indicator
            if appState.isRunning {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    if let port = appState.serverPort {
                        Text("localhost:\(port)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    } else {
                        Text("Starting...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } else if appState.currentFile != nil {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.gray)
                        .frame(width: 8, height: 8)
                    Text("Stopped")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            // Controls
            if appState.currentFile != nil {
                Button(action: {
                    if appState.isRunning {
                        appState.stop()
                    } else {
                        appState.run()
                    }
                }) {
                    Image(systemName: appState.isRunning ? "stop.fill" : "play.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("r", modifiers: .command)

                Button(action: { showConsole.toggle() }) {
                    Image(systemName: showConsole ? "terminal.fill" : "terminal")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Toggle Console (shows full log)")
            }

            Spacer()

            // Right: Latest console message
            if let lastMessage = appState.consoleOutput.last {
                Text(lastMessage.text)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(messageColor(for: lastMessage.type))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func messageColor(for type: ConsoleMessageType) -> Color {
        switch type {
        case .error, .stderr:
            return .red
        case .info:
            return .secondary
        case .serverReady:
            return .green
        case .stdout:
            return .secondary
        }
    }

    @ViewBuilder
    private var previewArea: some View {
        if appState.isRunning, let port = appState.serverPort {
            WebPreviewView(port: port)
        } else if appState.currentFile != nil {
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                Text("Starting server...")
                    .foregroundColor(.secondary)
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
