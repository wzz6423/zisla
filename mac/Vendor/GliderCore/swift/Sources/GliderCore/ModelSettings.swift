import Foundation

/// How the language model runs, persisted in UserDefaults. Read when a model
/// is created; `setSpeculativeDecoding` brings a change to one that exists.
public struct ModelSettings {
    static let fasterAnswersKey = "glider.fasterAnswers"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Speculative decoding: the drafter in the model file guesses the next
    /// tokens and the model checks them.
    public var fasterAnswers: Bool {
        get { defaults.object(forKey: Self.fasterAnswersKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.fasterAnswersKey) }
    }
}
