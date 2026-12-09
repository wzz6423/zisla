import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct UserCareNoticeSuppressionTests {
    @Test(arguments: [UserCareReminder.rest, .focusCompleted, .noteCreated])
    func optInAndCurrentIslandAvailabilityGateEveryCareMessage(reminder: UserCareReminder) {
        let fixture = UserCareFeedbackFixture()
        fixture.settings.userCareEnabled = false
        #expect(!fixture.present(reminder))
        fixture.settings.userCareEnabled = true
        fixture.allowed = false
        #expect(!fixture.present(reminder))
        fixture.allowed = true
        fixture.settings.sideNoticesEnabled = false
        #expect(fixture.present(reminder), "Island care must remain independent of side-wing notifications")
    }

    @Test(arguments: [UserCareReminder.rest, .focusCompleted, .noteCreated])
    func ordinaryMessagesKeepPriorityAndRevokeCareOwnershipEvenForIdenticalText(reminder: UserCareReminder) {
        let fixture = UserCareFeedbackFixture()
        fixture.message = "An ordinary error"
        #expect(!fixture.present(reminder))
        fixture.dismiss()
        #expect(fixture.message == "An ordinary error")
        fixture.message = nil
        #expect(fixture.present(reminder))
        let sameText = fixture.message
        fixture.message = sameText
        fixture.dismiss()
        #expect(fixture.message == sameText, "An external setter owns its message even when its text is identical")
        #expect(!fixture.present(.water))
    }

    @Test(arguments: [UserCareReminder.focusCompleted, .restCompleted, .noteCreated, .noteUpdated])
    func routineCancellationPreservesEventFeedbackAndExplicitSuppressionClearsIt(reminder: UserCareReminder) {
        let fixture = UserCareFeedbackFixture()
        #expect(fixture.present(reminder))
        let message = fixture.message
        fixture.dismiss(routineOnly: true)
        #expect(fixture.message == message)
        fixture.dismiss()
        #expect(fixture.message == nil)
        fixture.dismiss()
        #expect(fixture.message == nil)
    }

    @Test
    func routineCancellationClearsOnlyItsCurrentCareMessage() {
        let fixture = UserCareFeedbackFixture()
        #expect(fixture.present(.rest))
        fixture.dismiss(routineOnly: true)
        #expect(fixture.message == nil)
        #expect(fixture.present(.water))
        fixture.message = "A later save error"
        fixture.dismiss(routineOnly: true)
        #expect(fixture.message == "A later save error")
        fixture.allowed = false
        fixture.message = nil
        #expect(!fixture.present(.eyes))
        fixture.allowed = true
        #expect(fixture.message == nil, "Ending suppression must not replay discarded care")
    }

    @Test
    func noteAutosavesAreThrottledFromActualFeedbackAndCreationCanPresentImmediately() {
        let fixture = UserCareFeedbackFixture()
        #expect(fixture.present(.noteCreated))
        fixture.message = nil
        fixture.uptime = 29.999
        #expect(!fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        #expect(fixture.message == nil)
        fixture.uptime = 30
        #expect(fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        fixture.message = nil
        fixture.uptime = 31
        #expect(!fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        #expect(fixture.present(.noteCreated))
        fixture.message = nil
        fixture.uptime = 60.999
        #expect(!fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        fixture.uptime = 61
        #expect(fixture.present(.noteUpdated, throttlesNoteUpdates: true))
    }

    @Test
    func explicitContextNoteSavesAreNotThrottledLikeAutomaticQuickNoteSaves() {
        let fixture = UserCareFeedbackFixture()
        #expect(fixture.present(.noteCreated))
        fixture.uptime = 1
        #expect(fixture.present(.noteUpdated))
        #expect(UserCareReminder.noteUpdated.localizedMessages(petEnabled: true, language: .english)
            .contains(fixture.message ?? ""))
    }

    @Test
    func suppressedOrBlockedUpdatesDoNotConsumeTheNextFeedbackWindow() {
        let fixture = UserCareFeedbackFixture()
        fixture.message = "Existing error"
        #expect(!fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        fixture.message = nil
        fixture.allowed = false
        #expect(!fixture.present(.noteUpdated, throttlesNoteUpdates: true))
        fixture.allowed = true
        #expect(fixture.present(.noteUpdated, throttlesNoteUpdates: true))
    }

    @Test(arguments: [UserCareReminder.rest, .focusCompleted, .noteCreated, .noteUpdated, .morning])
    func repeatedPresentationsOfTheSameReminderAvoidAdjacentDuplicateCopy(reminder: UserCareReminder) {
        let fixture = UserCareFeedbackFixture(chooseVariant: { $0.lowerBound })
        let expected = reminder.localizedMessages(petEnabled: true, language: .english)
        var previous: String?
        for step in 0..<6 {
            fixture.uptime = Double(step * 40)
            #expect(fixture.present(reminder))
            let current = fixture.message
            #expect(current != nil && expected.contains(current ?? ""))
            #expect(current != previous, "Consecutive displays of \(reminder) must rotate copy")
            previous = current
        }
    }

    @Test
    func blockedPresentationsDoNotConsumeVariantRotation() {
        var samples = 0
        var decorationSamples = 0
        let fixture = UserCareFeedbackFixture(chooseVariant: { range in
            samples += 1
            return range.lowerBound
        }, chooseDecoration: { range in
            decorationSamples += 1
            return range.lowerBound
        })
        fixture.message = "Existing error"
        #expect(!fixture.present(.focusCompleted))
        fixture.message = nil
        fixture.settings.notificationsMuted = true
        #expect(!fixture.present(.focusCompleted))
        #expect(samples == 0)
        #expect(decorationSamples == 0)
        fixture.settings.notificationsMuted = false
        #expect(fixture.present(.focusCompleted))
        #expect(samples == 1)
        #expect(fixture.message == UserCareReminder.focusCompleted.localizedMessage(
            petEnabled: true, language: .english, variantIndex: 0
        ))
        #expect(fixture.present(.focusCompleted))
        #expect(samples == 2)
        #expect(decorationSamples == 2)
        #expect(fixture.message == UserCareReminder.focusCompleted.localizedMessage(
            petEnabled: true, language: .english, variantIndex: 1
        ))
    }

    @Test(arguments: UserCareReminder.allCases, [false, true])
    func everyDecorationCanBeSelectedIndependentlyOfTheText(reminder: UserCareReminder, petEnabled: Bool) {
        for index in reminder.decorations(petEnabled: petEnabled).indices {
            let fixture = UserCareFeedbackFixture(chooseVariant: { $0.upperBound - 1 }, chooseDecoration: { range in
                #expect(range.contains(index))
                return index
            })
            fixture.settings.petEnabled = petEnabled
            #expect(fixture.present(reminder))
            #expect(fixture.message == reminder.localizedMessage(
                petEnabled: petEnabled, language: .english,
                variantIndex: reminder.localizationKeys(petEnabled: petEnabled).count - 1, decorationIndex: index
            ))
        }
    }
}

final class UserCareFeedbackFixture {
    var feedback: UserCareFeedback
    var settings = FeatureSettings(userCareEnabled: true, petEnabled: true)
    var allowed = true
    var uptime: TimeInterval = 0
    var language = AppLanguage.english
    var message: String? {
        didSet { feedback.messageDidChange() }
    }

    init(
        chooseVariant: @escaping (Range<Int>) -> Int = { Int.random(in: $0) },
        chooseDecoration: @escaping (Range<Int>) -> Int = { $0.lowerBound }
    ) {
        feedback = UserCareFeedback(chooseVariant: chooseVariant, chooseDecoration: chooseDecoration)
    }

    @discardableResult
    func present(_ reminder: UserCareReminder, throttlesNoteUpdates: Bool = false) -> Bool {
        guard let presentation = feedback.presentation(for: reminder, settings: settings,
                                                       presentationAllowed: allowed, currentMessage: self.message, uptime: uptime, language: language,
                                                       throttlesNoteUpdates: throttlesNoteUpdates) else { return false }
        self.message = presentation.message
        feedback.didPresent(reminder, variantIndex: presentation.variantIndex, at: uptime)
        return true
    }

    func dismiss(routineOnly: Bool = false) {
        if feedback.dismiss(routineOnly: routineOnly) { message = nil }
    }
}
