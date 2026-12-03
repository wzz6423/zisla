import SwiftUI
import ZislaCore
import ZislaKit

struct DurationIntervalDraft: Equatable {
    var hours: String
    var minutes: String
    var seconds: String

    init(interval: TimeInterval) {
        let total = Int(UserCareInterval.normalized(interval))
        hours = String(total / 3_600)
        minutes = String(total / 60 % 60)
        seconds = String(total % 60)
    }

    var interval: TimeInterval? {
        guard let hours = Self.parseComponent(hours),
              let minutes = Self.parseComponent(minutes),
              let seconds = Self.parseComponent(seconds) else { return nil }
        return UserCareInterval.seconds(hours: hours, minutes: minutes, seconds: seconds)
    }

    static func parseComponent(_ text: String) -> Int? {
        var digits = ""
        for character in text {
            guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
            digits.append(String(digit))
        }
        return Int(digits)
    }
}

struct DurationIntervalControl: View {
    let identifierPrefix: String
    @Binding private var interval: TimeInterval
    @State private var draft: DurationIntervalDraft
    @Environment(\.locale) private var locale

    init(interval: Binding<TimeInterval>, identifierPrefix: String) {
        self.identifierPrefix = identifierPrefix
        _interval = interval
        _draft = State(initialValue: DurationIntervalDraft(interval: interval.wrappedValue))
    }

    var body: some View {
        HStack(spacing: 8) {
            durationInput("小时", text: $draft.hours, identifier: "hours")
            durationInput("分钟", text: $draft.minutes, identifier: "minutes")
            durationInput("秒", text: $draft.seconds, identifier: "seconds")
            Button(action: save) {
                AppLocalizedText("保存")
            }
            .disabled(draft.interval == nil || draft.interval == interval)
            .accessibilityIdentifier("\(identifierPrefix)-save")
        }
        .font(.system(size: 11))
        .onChange(of: interval) { _, value in
            draft = DurationIntervalDraft(interval: value)
        }
    }

    private func durationInput(_ title: String, text: Binding<String>, identifier: String) -> some View {
        HStack(spacing: 4) {
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.body)
                .multilineTextAlignment(.trailing)
                .frame(width: 44)
                .accessibilityLabel(AppLocalization.string(title, locale: locale))
                .accessibilityIdentifier("\(identifierPrefix)-\(identifier)")
                .onSubmit(save)
            AppLocalizedText(title)
                .foregroundStyle(.secondary)
        }
    }

    private func save() {
        guard let value = draft.interval, value != interval else { return }
        interval = value
    }
}
