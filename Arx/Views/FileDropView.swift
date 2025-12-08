import SwiftUI
import UniformTypeIdentifiers

struct FileDropView: View {
    let onDrop: (URL) -> Void
    @State private var isTargeted = false

    // ASCII art logo
    private let asciiLogo = """
          ╭─────────────────────────────╮
          │                             │
          │    <    ╳    >    Arx       │
          │                             │
          ╰─────────────────────────────╯
    """

    private let featureList = [
        ("⚡", "Run React artifacts instantly"),
        ("🎨", "Live preview with hot reload"),
        ("📦", "Auto-detects dependencies"),
        ("💾", "Save & load data from files"),
    ]

    var body: some View {
        VStack(spacing: 16) {
            // ASCII Logo
            Text(asciiLogo)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(isTargeted ? Color(red: 0.29, green: 0.87, blue: 0.5) : .secondary)
                .multilineTextAlignment(.center)

            // Tagline
            Text("Run Claude artifacts as native apps")
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.secondary)
                .padding(.bottom, 8)

            // Drop zone
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 32))
                    .foregroundColor(isTargeted ? Color(red: 0.29, green: 0.87, blue: 0.5) : .secondary)

                Text("Drop .tsx or .jsx file")
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(isTargeted ? .primary : .secondary)
            }
            .frame(maxWidth: 280)
            .padding(.vertical, 24)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        style: StrokeStyle(lineWidth: 2, dash: [6])
                    )
                    .foregroundColor(isTargeted ? Color(red: 0.29, green: 0.87, blue: 0.5) : .secondary.opacity(0.3))
            )

            // Or divider
            HStack {
                Rectangle()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(width: 40, height: 1)
                Text("or")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
                Rectangle()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(width: 40, height: 1)
            }

            // Open button
            Button(action: openFilePicker) {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text("Open File")
                }
                .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.29, green: 0.87, blue: 0.5))

            Spacer()
                .frame(height: 16)

            // Features
            VStack(alignment: .leading, spacing: 8) {
                ForEach(featureList, id: \.1) { icon, text in
                    HStack(spacing: 8) {
                        Text(icon)
                            .font(.system(size: 12))
                        Text(text)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()
                .frame(height: 8)

            // Keyboard shortcut hint
            Text("⌘O to open file")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.textBackgroundColor))
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private static let supportedExtensions = ["tsx", "jsx"]

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            onDrop(url)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil),
                  Self.supportedExtensions.contains(url.pathExtension.lowercased()) else {
                return
            }

            DispatchQueue.main.async {
                onDrop(url)
            }
        }

        return true
    }
}

#Preview {
    FileDropView { url in
        print("Dropped: \(url)")
    }
}
