import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct VoiceTranslationAndStyleLocalizationTests {
    @Test
    func everyLanguageTranslatesVoiceTranslationAndAppStyleKeys() throws {
        let keys = try Self.expectedKeys()
        #expect(keys.count >= 35)
        #expect(AppLanguage.allCases.count == 17)

        let englishTable = try #require(Self.stringsTable(for: .english))
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) is missing \"\(key)\"")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) mismatched placeholders for \"\(key)\": \(value)"
                )
                #expect(AppLocalization.string(key, locale: language.locale) == value)
                if language != .english && language != .simplifiedChinese && key != "%ld / %ld" {
                    #expect(value != englishTable[key], "\(language.rawValue) copied English for \"\(key)\"")
                }
            }
        }

        #expect(AppLocalization.string("语音直译", locale: Locale(identifier: "en")) == "Direct Voice Translation")
        #expect(AppLocalization.string("按应用切换风格", locale: Locale(identifier: "en")) == "Per-App Style")
        #expect(AppLocalization.string("语音直译", locale: Locale(identifier: "ar")) == "الترجمة الصوتية المباشرة")
        #expect(AppLocalization.string("按应用切换风格", locale: Locale(identifier: "ja")) == "アプリ別スタイル")
    }

    @Test
    @MainActor
    func resolveVoiceTranslationUsesLLMFirstAndFallsBackToBuiltInService() async throws {
        let dummyTarget = AppModel.AIProcessingTarget.http(
            endpoint: AIEndpoint(name: "Test", baseURL: "http://127.0.0.1:11434/v1", kind: .openAICompatible),
            protocolKind: .openAICompatible,
            model: "test-model",
            apiKey: nil,
            effort: nil,
            localInference: true,
            localThinkingEnabled: false
        )

        // 1. LLM success bypasses built-in translation.
        var builtInCalls = 0
        let llmResult = try await AppModel.resolveVoiceTranslation(
            rawTranscript: "你好世界",
            lexiconNormalizedTranscript: "你好世界",
            targetLanguage: .english,
            enabledLexicons: [],
            customHotwords: [],
            resolveLLMTarget: { dummyTarget },
            llmComplete: { _, _, _ in "Hello world" },
            builtInTranslate: { _, _ in
                builtInCalls += 1
                return "Should not run"
            }
        )
        #expect(llmResult == "Hello world")
        #expect(builtInCalls == 0)

        // 2. LLM failure falls back to built-in translation.
        let fallbackAfterError = try await AppModel.resolveVoiceTranslation(
            rawTranscript: "Open a new app",
            lexiconNormalizedTranscript: "Open a new app",
            targetLanguage: .simplifiedChinese,
            enabledLexicons: [.computerTerms],
            customHotwords: [],
            resolveLLMTarget: { dummyTarget },
            llmComplete: { _, _, _ in throw AIChatClientError.http(statusCode: 500) },
            builtInTranslate: { text, target in
                #expect(text == "Open a new app")
                #expect(target == .simplifiedChinese)
                return "打开一个新应用"
            }
        )
        #expect(fallbackAfterError == "打开一个新应用")

        // 3. Target resolution failure falls back to built-in translation.
        let fallbackAfterTargetError = try await AppModel.resolveVoiceTranslation(
            rawTranscript: "你好",
            lexiconNormalizedTranscript: "你好",
            targetLanguage: .english,
            enabledLexicons: [],
            customHotwords: [],
            resolveLLMTarget: { throw AIAgentSecretStoreError.storageFailed("secret-token-never-logged") },
            llmComplete: { _, _, _ in
                Issue.record("LLM must not run when target resolution fails")
                return ""
            },
            builtInTranslate: { _, _ in "Hello" }
        )
        #expect(fallbackAfterTargetError == "Hello")

        // 4. Missing LLM falls back directly to built-in translation.
        let noLLMResult = try await AppModel.resolveVoiceTranslation(
            rawTranscript: "你好",
            lexiconNormalizedTranscript: "你好",
            targetLanguage: .traditionalChinese,
            enabledLexicons: [],
            customHotwords: [],
            resolveLLMTarget: { nil },
            llmComplete: { _, _, _ in
                Issue.record("LLM must not run when unconfigured")
                return ""
            },
            builtInTranslate: { _, target in
                #expect(target.translationServiceCode == "zh-TW")
                return "你好"
            }
        )
        #expect(noLLMResult == "你好")

        // 5. Both failing surfaces only non-sensitive error code/domain.
        do {
            _ = try await AppModel.resolveVoiceTranslation(
                rawTranscript: "sensitive transcript",
                lexiconNormalizedTranscript: "sensitive transcript",
                targetLanguage: .english,
                enabledLexicons: [],
                customHotwords: [],
                resolveLLMTarget: { dummyTarget },
                llmComplete: { _, _, _ in throw AIChatClientError.invalidEndpoint("https://user:secret@host.invalid") },
                builtInTranslate: { _, _ in throw URLError(.timedOut) }
            )
            Issue.record("Expected failure when both LLM and built-in translation fail")
        } catch let failure as AppModel.VoiceTranslationFailure {
            #expect(failure.reason == "\(URLError.errorDomain) (\(URLError.timedOut.rawValue))")
            #expect(!failure.reason.contains("sensitive"))
            #expect(!failure.reason.contains("secret"))
        }

        // 6. Empty built-in result is rejected as invalidResponse.
        do {
            _ = try await AppModel.resolveVoiceTranslation(
                rawTranscript: "你好",
                lexiconNormalizedTranscript: "你好",
                targetLanguage: .english,
                enabledLexicons: [],
                customHotwords: [],
                resolveLLMTarget: { nil },
                llmComplete: { _, _, _ in "" },
                builtInTranslate: { _, _ in "   " }
            )
            Issue.record("Expected invalidResponse for blank fallback output")
        } catch let failure as AppModel.VoiceTranslationFailure {
            #expect(failure.reason == "invalidResponse")
        }

        // 7. Cancellation propagates without invoking built-in fallback.
        builtInCalls = 0
        do {
            _ = try await AppModel.resolveVoiceTranslation(
                rawTranscript: "你好",
                lexiconNormalizedTranscript: "你好",
                targetLanguage: .english,
                enabledLexicons: [],
                customHotwords: [],
                resolveLLMTarget: { dummyTarget },
                llmComplete: { _, _, _ in throw CancellationError() },
                builtInTranslate: { _, _ in
                    builtInCalls += 1
                    return "Hello"
                }
            )
            Issue.record("Expected CancellationError to propagate")
        } catch is CancellationError {
            #expect(builtInCalls == 0)
        }
    }

    @Test
    @MainActor
    func builtInTranslationServiceForwardsNormalizedTargetLanguageCode() async throws {
        actor Recorder {
            var code: String?
            func record(_ value: String) { code = value }
        }
        let recorder = Recorder()
        let service = ClipboardTranslationService(providers: [
            { text, code in
                await recorder.record(code)
                return "[\(code)] \(text)"
            },
        ])
        let bridge = ClipboardSystemTranslationBridge()
        let result = try await AppModel.translateWithBuiltInService(
            "Open a new app",
            targetLanguage: .simplifiedChinese,
            bridge: bridge,
            service: service
        )
        #expect(await recorder.code == "zh-CN")
        #expect(result == "[zh-CN] Open a new app")
    }

    @Test
    @MainActor
    func builtInTranslationShortCircuitsSameLanguageButTranslatesAcrossChineseScripts() async throws {
        let failingService = ClipboardTranslationService(providers: [
            { _, _ in
                Issue.record("Same-language text should return before calling translation providers")
                throw ClipboardTranslationError.unavailable
            },
        ])
        let bridge = ClipboardSystemTranslationBridge()
        let sameLanguageResult = try await AppModel.translateWithBuiltInService(
            "  Hello world, how are you doing today?  ",
            targetLanguage: .english,
            bridge: bridge,
            service: failingService
        )
        #expect(sameLanguageResult == "Hello world, how are you doing today?")

        let convertingService = ClipboardTranslationService(providers: [
            { _, code in
                #expect(code == "zh-TW")
                return "這是一段簡體中文測試"
            },
        ])
        let scriptConversion = try await AppModel.translateWithBuiltInService(
            "这是一段简体中文测试",
            targetLanguage: .traditionalChinese,
            bridge: bridge,
            service: convertingService
        )
        #expect(scriptConversion == "這是一段簡體中文測試")
    }

    @Test
    @MainActor
    func voiceTranslationErrorSummaryRedactsSensitiveDetails() {
        #expect(AppModel.voicePostProcessingErrorSummary(AIChatClientError.http(statusCode: 500)) == "HTTP 500")
        #expect(AppModel.voicePostProcessingErrorSummary(AIChatClientError.invalidEndpoint("https://api-key@secret.example")) == "invalidEndpoint")
        #expect(AppModel.voicePostProcessingErrorSummary(AIChatClientError.invalidResponse) == "invalidResponse")
        #expect(AppModel.voicePostProcessingErrorSummary(AIAgentSecretStoreError.storageFailed("secret-token")) == "credentialStorageFailed")
        #expect(AppModel.voicePostProcessingErrorSummary(URLError(.timedOut)) == "\(URLError.errorDomain) (\(URLError.timedOut.rawValue))")
        #expect(AppModel.voiceTranslationErrorSummary(AIChatClientError.http(statusCode: 503)) == "HTTP 503")
        #expect(AppModel.voiceTranslationErrorSummary(AIChatClientError.invalidEndpoint("https://api-key@secret.example")) == "invalidEndpoint")
        #expect(AppModel.voiceTranslationErrorSummary(AIChatClientError.invalidResponse) == "invalidResponse")
        #expect(AppModel.voiceTranslationErrorSummary(ClipboardTranslationError.unavailable) == "unavailable")
        #expect(AppModel.voiceTranslationErrorSummary(ClipboardTranslationError.invalidResponse) == "invalidResponse")
        #expect(AppModel.voiceTranslationErrorSummary(ClipboardTranslationError.invalidInput) == "invalidInput")
    }

    @Test
    @MainActor
    func searchFindsTranslationAndAppStyleInEnglishAndArabic() {
        var configured = FeatureSettings.default
        configured.voiceModelConfiguration = .local(UUID())
        for language in [AppLanguage.english, .arabic, .simplifiedChinese] {
            let translationQuery = AppLocalization.string("语音直译", language: language)
            let styleQuery = AppLocalization.string("按应用切换风格", language: language)
            let translationResults = SettingsSearchIndex.results(
                for: translationQuery, settings: .default, locale: language.locale
            )
            let unconfiguredStyleResults = SettingsSearchIndex.results(
                for: styleQuery, settings: .default, locale: language.locale
            )
            let configuredStyleResults = SettingsSearchIndex.results(
                for: styleQuery, settings: configured, locale: language.locale
            )
            #expect(translationResults.contains { $0.section == .voice && $0.anchor == .group("语音直译") })
            #expect(!unconfiguredStyleResults.contains { $0.section == .voice && $0.title == "按应用切换风格" })
            #expect(configuredStyleResults.contains { $0.section == .voice && $0.anchor == .row("按应用切换风格") })
        }
    }

    private static let indirectKeys: [String] = [
        "语音直译快捷键",
        "默认忠实",
        "轻松聊天",
        "正式邮件",
        "技术代码",
        "精简笔记",
        "自定义",
        "保持现有忠实清理，不额外调整语气",
        "语气自然轻松，去掉多余停顿词，适合即时聊天",
        "措辞礼貌清晰、结构规整，适合邮件与正式沟通",
        "优先保留英文术语、标识符、命令、路径与数字写法",
        "精简重复口语并保持要点清晰，适合记录笔记",
        "使用自定义偏好提示（不超过 300 字）",
        "正在录音并直译为 %@",
        "正在准备直译为 %@",
        "正在直译为 %@…",
        "正在直译为 %@",
        "语音直译结果已保存",
        "语音直译完成；记录保存失败",
        "语音转写完成；直译失败",
        "语音转写完成；直译失败（%@）",
        "语音转写完成；整理失败（%@）",
        "直译（%@）：%@",
        "翻译",
        "直译",
        "应用风格",
    ]

    private static func expectedKeys() throws -> [String] {
        var keys = Set(indirectKeys)
        let viewSource = try String(
            contentsOf: packageRootURL.appendingPathComponent("Sources/Zisla/VoiceTranslationAndStyleSettingsView.swift"),
            encoding: .utf8
        )
        let patterns = [
            #"AppLocalization\.(?:string|format)\("((?:[^"\\]|\\.)*)""#,
            #"AppLocalizedText\("((?:[^"\\]|\\.)*)""#,
            #"(?:title|detail):\s*"((?:[^"\\]|\\.)*)""#,
            #"groupCard\("((?:[^"\\]|\\.)*)""#,
        ]
        for pattern in patterns {
            let regex = try NSRegularExpression(pattern: pattern)
            for match in regex.matches(in: viewSource, range: NSRange(viewSource.startIndex..., in: viewSource)) {
                guard let range = Range(match.range(at: 1), in: viewSource) else { continue }
                let candidate = String(viewSource[range])
                if !candidate.isEmpty {
                    keys.insert(candidate)
                }
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = packageRootURL
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
