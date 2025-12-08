import SwiftUI

struct ConsoleView: View {
    let messages: [ConsoleMessage]
    @State private var autoScroll = true

    private func copyLog() {
        let logText = messages.map { message in
            let timeFormatter = DateFormatter()
            timeFormatter.dateFormat = "HH:mm:ss"
            let time = timeFormatter.string(from: message.timestamp)
            return "[\(time)] \(message.text)"
        }.joined(separator: "\n")

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logText, forType: .string)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Console")
                    .font(.headline)
                Spacer()
                Button(action: copyLog) {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy Log")
                Toggle("Auto-scroll", isOn: $autoScroll)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            // Messages
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(messages) { message in
                            ConsoleMessageRow(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(8)
                }
                .background(Color(NSColor.textBackgroundColor))
                .onChange(of: messages.count) { _ in
                    if autoScroll, let lastMessage = messages.last {
                        withAnimation {
                            proxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }
}

struct ConsoleMessageRow: View {
    let message: ConsoleMessage

    private var textColor: Color {
        switch message.type {
        case .error, .stderr:
            return .red
        case .info:
            return .secondary
        case .serverReady:
            return .green
        case .stdout:
            return .primary
        }
    }

    private var icon: String {
        switch message.type {
        case .error, .stderr:
            return "xmark.circle.fill"
        case .info:
            return "info.circle.fill"
        case .serverReady:
            return "checkmark.circle.fill"
        case .stdout:
            return "chevron.right"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .foregroundColor(textColor)
                .font(.caption)
                .frame(width: 14)

            Text(message.text)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(textColor)
                .textSelection(.enabled)

            Spacer()

            Text(formatTime(message.timestamp))
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

#Preview {
    ConsoleView(messages: [
        ConsoleMessage(text: "Server starting...", type: .info),
        ConsoleMessage(text: "Compiled successfully", type: .stdout),
        ConsoleMessage(text: "Server ready on port 5173", type: .serverReady(5173)),
        ConsoleMessage(text: "Error: Module not found", type: .error)
    ])
    .frame(width: 300, height: 400)
}
