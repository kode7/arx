import Foundation

class TabItem: Identifiable, ObservableObject, Equatable {
    let id = UUID()
    let file: TSXFile

    @Published var isRunning = false
    @Published var serverPort: Int?
    @Published var consoleOutput: [ConsoleMessage] = []

    var bunRunner: BunRunner?

    init(file: TSXFile) {
        self.file = file
    }

    static func == (lhs: TabItem, rhs: TabItem) -> Bool {
        lhs.id == rhs.id
    }
}
