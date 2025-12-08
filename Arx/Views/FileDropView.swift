import SwiftUI
import UniformTypeIdentifiers

struct FileDropView: View {
    let onDrop: (URL) -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 64))
                .foregroundColor(isTargeted ? .accentColor : .secondary)

            Text("Drop a TSX or JSX file here")
                .font(.title2)
                .foregroundColor(isTargeted ? .primary : .secondary)

            Text("or")
                .foregroundColor(.secondary)

            Button("Open File...") {
                openFilePicker()
            }
            .buttonStyle(.borderedProminent)

            Text("Supports React files (.tsx, .jsx)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 2, dash: [8])
                )
                .foregroundColor(isTargeted ? .accentColor : .secondary.opacity(0.3))
                .padding(20)
        )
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
