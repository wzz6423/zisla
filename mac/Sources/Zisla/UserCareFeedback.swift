import Foundation
import ZislaCore

struct UserCarePresentation: Equatable {
    let message: String
    let variantIndex: Int
}

struct UserCareFeedback {
    private var ownedReminder: UserCareReminder?
    private var lastNoteFeedbackUptime: TimeInterval?
    private var lastVariantByReminder: [UserCareReminder: Int] = [:]
    private let chooseVariant: (Range<Int>) -> Int
    private let chooseDecoration: (Range<Int>) -> Int

    init(
        chooseVariant: @escaping (Range<Int>) -> Int = { Int.random(in: $0) },
        chooseDecoration: @escaping (Range<Int>) -> Int = { Int.random(in: $0) }
    ) {
        self.chooseVariant = chooseVariant
        self.chooseDecoration = chooseDecoration
    }

    func presentation(
        for reminder: UserCareReminder,
        settings: FeatureSettings,
        presentationAllowed: Bool,
        currentMessage: String?,
        uptime: TimeInterval,
        language: AppLanguage,
        throttlesNoteUpdates: Bool = false,
        previewVariantIndex: Int? = nil
    ) -> UserCarePresentation? {
        guard settings.userCareEnabled, presentationAllowed,
              currentMessage == nil || ownedReminder != nil else { return nil }
        if previewVariantIndex == nil, [.focusCompleted, .restCompleted].contains(reminder), settings.notificationsMuted { return nil }
        if throttlesNoteUpdates, reminder == .noteUpdated, let lastNoteFeedbackUptime,
           uptime < lastNoteFeedbackUptime + 30 { return nil }
        let variantIndex = previewVariantIndex ?? nextVariantIndex(for: reminder, petEnabled: settings.petEnabled)
        return UserCarePresentation(
            message: reminder.localizedMessage(
                petEnabled: settings.petEnabled,
                language: language,
                variantIndex: variantIndex,
                decorationIndex: chooseDecoration(reminder.decorations(petEnabled: settings.petEnabled).indices)
            ),
            variantIndex: variantIndex
        )
    }

    mutating func didPresent(_ reminder: UserCareReminder, variantIndex: Int, at uptime: TimeInterval) {
        ownedReminder = reminder
        lastVariantByReminder[reminder] = variantIndex
        if [.noteCreated, .noteUpdated].contains(reminder) { lastNoteFeedbackUptime = uptime }
    }

    mutating func messageDidChange() {
        ownedReminder = nil
    }

    mutating func dismiss(routineOnly: Bool = false) -> Bool {
        guard let ownedReminder else { return false }
        if routineOnly, [.focusCompleted, .restCompleted, .noteCreated, .noteUpdated].contains(ownedReminder) {
            return false
        }
        self.ownedReminder = nil
        return true
    }

    private func nextVariantIndex(for reminder: UserCareReminder, petEnabled: Bool) -> Int {
        let indices = Array(reminder.localizationKeys(petEnabled: petEnabled).indices)
        let candidates = if let last = lastVariantByReminder[reminder] {
            indices.filter { $0 != last }
        } else {
            indices
        }
        return candidates[chooseVariant(candidates.indices)]
    }
}
