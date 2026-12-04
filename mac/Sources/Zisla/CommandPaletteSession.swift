import Combine
import Foundation

@MainActor
final class CommandPaletteSession: ObservableObject {
    enum Page: Equatable {
        case search
        case prompt(CommandPaletteCommand)
        case reply(title: String, text: String)
    }

    @Published var query = "" {
        didSet { refreshResults(preserveSelection: false) }
    }
    @Published private(set) var results: [CommandPaletteCommand] = []
    @Published private(set) var selectedID: CommandPaletteCommand.ID?
    @Published var page: Page = .search
    @Published var prompt = ""
    @Published var error: String?
    @Published var isLoadingShortcuts = false
    @Published var isRunning = false

    private var searchIndex: CommandPaletteSearchIndex
    let locale: Locale

    init(locale: Locale) {
        self.locale = locale
        searchIndex = CommandPaletteSearchIndex([], locale: locale)
    }

    var selectedCommand: CommandPaletteCommand? {
        results.first { $0.id == selectedID }
    }

    static let maximumPromptLength = 8_000

    private var trimmedPrompt: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isPromptTooLong: Bool {
        trimmedPrompt.count > Self.maximumPromptLength
    }

    var submittedPrompt: String? {
        let text = trimmedPrompt
        return text.isEmpty || text.count > Self.maximumPromptLength ? nil : text
    }

    func updateCommands(_ commands: [CommandPaletteCommand]) {
        searchIndex = CommandPaletteSearchIndex(commands, locale: locale)
        refreshResults(preserveSelection: true)
    }

    func moveSelection(by offset: Int) {
        guard !results.isEmpty else { return }
        let current = results.firstIndex { $0.id == selectedID } ?? 0
        let index = min(results.count - 1, max(0, current + offset))
        selectedID = results[index].id
    }

    private func refreshResults(preserveSelection: Bool) {
        results = searchIndex.results(matching: query)
        if !preserveSelection || selectedCommand == nil {
            selectedID = results.first?.id
        }
    }
}
