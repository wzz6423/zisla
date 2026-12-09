import Testing

@testable import ZislaCore

struct UserCareMessageTests {
    @Test(arguments: UserCareReminder.allCases, [false, true])
    func displayedMessageKeepsTheLocalizedBodyAndAddsOneSharedDecoration(reminder: UserCareReminder, petEnabled: Bool) {
        let keys = reminder.localizationKeys(petEnabled: petEnabled)
        #expect(keys.count >= 2)
        #expect(Set(keys).count == keys.count)
        #expect(keys.count == reminder.localizationKeys(petEnabled: !petEnabled).count)
        #expect(reminder.localizationKey(petEnabled: petEnabled) == keys[0])
        for (index, key) in keys.enumerated() {
            let body = AppLocalization.string(key, language: .english)
            let message = reminder.localizedMessage(petEnabled: petEnabled, language: .english, variantIndex: index)
            #expect(message.hasPrefix(body + " "))
            let decoration = String(message.dropFirst(body.count + 1))
            #expect(!decoration.isEmpty && !decoration.contains(" "))
            #expect(!message.contains("%"))
        }
        let primary = reminder.localizedMessage(petEnabled: petEnabled, language: .english)
        #expect(reminder.localizedMessage(petEnabled: petEnabled, language: .english, variantIndex: -1) == primary)
        #expect(reminder.localizedMessage(petEnabled: petEnabled, language: .english, variantIndex: keys.count) == primary)
    }

    @Test
    func completionAndStretchMessagesUseTheRequestedFriendlyVoice() {
        #expect(UserCareReminder.focusCompleted.localizedMessage(petEnabled: true, language: .simplifiedChinese)
            == "人，时间到啦，该休息了～ 🍵")
        #expect(UserCareReminder.restCompleted.localizedMessage(petEnabled: false, language: .simplifiedChinese)
            == "休息结束啦，按自己的节奏继续吧～ 🌿")
        #expect(UserCareReminder.stretch.localizedMessage(petEnabled: true, language: .simplifiedChinese)
            == "人，放松肩颈，和我伸个懒腰吧。 (๑•̀ㅂ•́)و✧")
        #expect(UserCareReminder.water.localizedMessage(petEnabled: false, language: .english)
            == "Have a sip of water. Take your time. 💧")
    }

    @Test
    func notesUseTheirOwnCreationAndUpdateVoicesAndDecorations() {
        #expect(UserCareReminder.noteCreated.localizedMessage(petEnabled: false, language: .simplifiedChinese)
            == "我记住了，记得回来看看～ 📝")
        #expect(UserCareReminder.noteCreated.localizedMessage(petEnabled: true, language: .simplifiedChinese)
            == "人，我记住了，记得回来看看～ 📝")
        #expect(UserCareReminder.noteUpdated.localizedMessage(petEnabled: false, language: .simplifiedChinese)
            == "更新好了，记得回来看看～ 📌")
        #expect(UserCareReminder.noteUpdated.localizedMessage(petEnabled: true, language: .simplifiedChinese)
            == "人，更新好了，记得回来看看～ 📌")
    }

    @Test
    func eyeDropCopyIsConditionalAndDefersToTheExistingPrescription() {
        #expect(UserCareReminder.eyeDrops.localizationKey(petEnabled: false)
            == "有在用眼药水的话，记得按医嘱使用哦。")
        #expect(UserCareReminder.eyeDrops.localizationKey(petEnabled: true)
            == "人，有在用眼药水的话，记得按医嘱使用哦。")
        #expect(UserCareReminder.blink.localizedMessage(petEnabled: false, language: .simplifiedChinese)
            == "轻轻眨眨眼，让眼睛歇一会儿吧。 👀")
    }

    @Test(arguments: UserCareReminder.allCases, [false, true])
    func decorationPoolsRenderEveryChoiceWithoutChangingTheLocalizedBody(reminder: UserCareReminder, petEnabled: Bool) {
        let decorations = reminder.decorations(petEnabled: petEnabled)
        #expect(decorations.count >= 3)
        #expect(Set(decorations).count == decorations.count)
        let body = AppLocalization.string(reminder.localizationKey(petEnabled: petEnabled), language: .english)
        for (index, decoration) in decorations.enumerated() {
            #expect(!decoration.isEmpty && !decoration.contains(" ") && !decoration.contains("%"))
            #expect(reminder.localizedMessage(petEnabled: petEnabled, language: .english,
                                              variantIndex: 0, decorationIndex: index) == "\(body) \(decoration)")
        }
        for invalidIndex in [-1, decorations.count] {
            #expect(reminder.localizedMessage(petEnabled: petEnabled, language: .english,
                                              variantIndex: 0, decorationIndex: invalidIndex)
                    == reminder.localizedMessage(petEnabled: petEnabled, language: .english))
        }
    }

    @Test
    func requestedDrinkRestAndWalkingChoicesRemainTopicSpecific() {
        #expect(UserCareReminder.water.decorations(petEnabled: false) == ["💧", "☕️", "🍵", "🥛"])
        for decoration in ["🛌", "🛏️", "😌", "😴", "🍵"] {
            #expect(UserCareReminder.rest.decorations(petEnabled: false).contains(decoration))
        }
        for decoration in ["🍃", "🌿", "🚶", "🚶🏻", "🚶🏼", "🚶🏽", "🚶🏾", "🚶🏿"] {
            #expect(UserCareReminder.walk.decorations(petEnabled: false).contains(decoration))
        }
        for decoration in ["☕️", "🍵", "🥛"] {
            #expect(!UserCareReminder.eyeDrops.decorations(petEnabled: false).contains(decoration))
        }
    }
}
