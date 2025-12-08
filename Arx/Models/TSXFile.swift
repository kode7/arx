import Foundation

struct TSXFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL

    var name: String {
        url.lastPathComponent
    }

    var path: String {
        url.path
    }

    var directory: URL {
        url.deletingLastPathComponent()
    }

    var content: String? {
        try? String(contentsOf: url, encoding: .utf8)
    }
}
