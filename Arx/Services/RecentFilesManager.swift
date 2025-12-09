import Foundation

class RecentFilesManager: ObservableObject {
    static let shared = RecentFilesManager()

    private let maxRecentFiles = 10
    private let userDefaultsKey = "recentFiles"

    @Published private(set) var recentFiles: [URL] = []

    private init() {
        loadRecentFiles()
    }

    func addRecentFile(_ url: URL) {
        // Remove if already exists (to move to top)
        recentFiles.removeAll { $0 == url }

        // Add to beginning
        recentFiles.insert(url, at: 0)

        // Trim to max
        if recentFiles.count > maxRecentFiles {
            recentFiles = Array(recentFiles.prefix(maxRecentFiles))
        }

        saveRecentFiles()
    }

    func clearRecentFiles() {
        recentFiles = []
        saveRecentFiles()
    }

    private func loadRecentFiles() {
        guard let bookmarks = UserDefaults.standard.array(forKey: userDefaultsKey) as? [Data] else {
            return
        }

        recentFiles = bookmarks.compactMap { bookmarkData in
            var isStale = false
            do {
                let url = try URL(
                    resolvingBookmarkData: bookmarkData,
                    options: .withSecurityScope,
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )

                // Check if file still exists
                if FileManager.default.fileExists(atPath: url.path) {
                    return url
                }
            } catch {
                // Bookmark couldn't be resolved
            }
            return nil
        }
    }

    private func saveRecentFiles() {
        let bookmarks = recentFiles.compactMap { url -> Data? in
            do {
                return try url.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
            } catch {
                return nil
            }
        }

        UserDefaults.standard.set(bookmarks, forKey: userDefaultsKey)
    }
}
