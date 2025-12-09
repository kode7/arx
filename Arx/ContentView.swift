import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showConsole = false
    @State private var showExpandedLog = false

    var body: some View {
        VStack(spacing: 0) {
            // Tab bar (only show when there are tabs)
            if !appState.tabs.isEmpty {
                TabBarView()
                Divider()
            }

            // Main content
            if let tab = appState.selectedTab {
                ZStack {
                    if showConsole {
                        HSplitView {
                            previewArea(for: tab)
                                .frame(minWidth: 400)
                            ConsoleView(messages: tab.consoleOutput)
                                .frame(minWidth: 250, idealWidth: 300)
                        }
                    } else {
                        previewArea(for: tab)
                    }
                }
            } else {
                FileDropView { url in
                    appState.openFile(url: url)
                }
            }

            // Expanded log overlay
            if showExpandedLog, let tab = appState.selectedTab {
                expandedLogView(for: tab)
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
            if let tab = appState.selectedTab {
                // Left: Running indicator
                if tab.isRunning {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        if let port = tab.serverPort {
                            Text("localhost:\(port)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                        } else {
                            Text("Starting...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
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
                Button(action: {
                    if tab.isRunning {
                        appState.stop(tab: tab)
                    } else {
                        appState.run(tab: tab)
                    }
                }) {
                    Image(systemName: tab.isRunning ? "stop.fill" : "play.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("r", modifiers: .command)

                Spacer()

                // Center: Latest console message (clickable)
                if let lastMessage = tab.consoleOutput.last {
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
                Button(action: { showConsole.toggle() }) {
                    Image(systemName: showConsole ? "terminal.fill" : "terminal")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Toggle Console (shows full log)")
            } else {
                Spacer()
            }
        }
    }

    private func expandedLogView(for tab: TabItem) -> some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Log")
                    .font(.headline)
                Spacer()
                Button(action: { copyLog(for: tab) }) {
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
                        ForEach(tab.consoleOutput) { message in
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
                .onChange(of: tab.consoleOutput.count) { _ in
                    if let lastMessage = tab.consoleOutput.last {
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

    private func copyLog(for tab: TabItem) {
        let logText = tab.consoleOutput.map { $0.text }.joined(separator: "\n")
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
    private func previewArea(for tab: TabItem) -> some View {
        if tab.isRunning, let port = tab.serverPort {
            WebPreviewView(port: port)
                .id(tab.id)  // Force recreation when tab changes
        } else {
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                Text("Starting server...")
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.textBackgroundColor))
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
