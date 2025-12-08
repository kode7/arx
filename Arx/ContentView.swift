import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showConsole = false
    @State private var showExpandedLog = false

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

            // Expanded log overlay
            if showExpandedLog {
                expandedLogView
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

            // Play/Stop control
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
            }

            Spacer()

            // Center: Latest console message (clickable)
            if let lastMessage = appState.consoleOutput.last {
                Text(lastMessage.text)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(messageColor(for: lastMessage.type))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .onTapGesture {
                        showExpandedLog.toggle()
                    }
                    .help("Click to expand log")
            }

            Spacer()

            // Right: Console toggle
            if appState.currentFile != nil {
                Button(action: { showConsole.toggle() }) {
                    Image(systemName: showConsole ? "terminal.fill" : "terminal")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Toggle Console (shows full log)")
            }
        }
    }

    private var expandedLogView: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Log")
                    .font(.headline)
                Spacer()
                Button(action: copyLog) {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Copy Log")
                Button(action: { showExpandedLog = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Close")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            // Scrollable log
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(appState.consoleOutput) { message in
                            HStack(alignment: .top, spacing: 6) {
                                Text(message.text)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(messageColor(for: message.type))
                                    .textSelection(.enabled)
                                Spacer()
                            }
                            .padding(.vertical, 1)
                            .id(message.id)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: appState.consoleOutput.count) { _ in
                    if let lastMessage = appState.consoleOutput.last {
                        withAnimation {
                            proxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }
            .background(Color(NSColor.textBackgroundColor))
        }
        .frame(height: 200)
    }

    private func copyLog() {
        let logText = appState.consoleOutput.map { $0.text }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logText, forType: .string)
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
                .id(appState.currentFile?.url)  // Force recreation when file changes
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
