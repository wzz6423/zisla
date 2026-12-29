import Foundation
import Testing
import ZislaCore
@testable import ZislaKit

struct ClipboardAssistantDetectorTests {
    private let allKinds = Set(ClipboardAssistantKind.allCases)

    @MainActor
    @Test
    func backgroundDetectionLetsTheMainActorHandleInputBeforeItFinishes() async {
        let detection = await ClipboardAssistantDetector.detectInBackground(
            content: .text("echo hello"),
            enabledKinds: [.shellCommand],
            shellCommandExists: { _ in
                let inputHandled = DispatchSemaphore(value: 0)
                Task { @MainActor in inputHandled.signal() }
                return inputHandled.wait(timeout: .now() + 2) == .success
            }
        )
        #expect(detection?.kind == .shellCommand, "The main actor must remain responsive while classification is still running")
    }

    @MainActor
    @Test(arguments: ["", "普通随记内容", "https://example.com/file.zip", "echo hello"])
    func backgroundDetectionPreservesTheSynchronousResult(text: String) async {
        let content = ClipboardHistoryContent.text(text)
        let kinds: Set<ClipboardAssistantKind> = [.text, .url, .shellCommand]
        let expected = ClipboardAssistantDetector.detect(
            content: content, enabledKinds: kinds, offersDownload: true,
            locale: Locale(identifier: "zh-Hans"), shellCommandExists: { _ in false }
        )
        let actual = await ClipboardAssistantDetector.detectInBackground(
            content: content, enabledKinds: kinds, offersDownload: true,
            locale: Locale(identifier: "zh-Hans"), shellCommandExists: { _ in false }
        )
        #expect(actual == expected)
    }

    @Test
    func convertsUnitsAndRejectsMismatchedDimensions() throws {
        let detection = try #require(ClipboardAssistantDetector.detect(
            text: "10 ft in m", enabledKinds: allKinds, systemLanguageIdentifier: "en",
            now: Date(timeIntervalSince1970: 0), timeZone: TimeZone(secondsFromGMT: 0)!, locale: Locale(identifier: "en")
        ))
        #expect(detection.kind == .conversion)
        #expect(detection.title.contains("3.048"))
        #expect(detection.fullContent?.contains("ft") == true)
        #expect(ClipboardAssistantDetector.parseUnitConversion("10 kg in lb")?.result ?? 0 > 22.04)
        #expect(ClipboardAssistantDetector.parseUnitConversion("10 ft in kg") == nil)
        #expect(ClipboardAssistantDetector.parseUnitConversion("10 ft in m of prose") == nil)
    }

    @Test
    func supportsCurrencyInSyntaxAlongsideExistingRobustForms() throws {
        let detection = try #require(ClipboardAssistantDetector.detect(
            text: "100 USD in CNY", enabledKinds: allKinds, preferredCurrencyCode: "CNY"
        ))
        guard case .currencyExpression(let amount, "100", "USD", "CNY")? = detection.detail else {
            Issue.record("expected the natural-language currency request")
            return
        }
        #expect(detection.kind == .conversion)
        #expect(amount == 100)
    }

    @Test
    func computesDateIntervalsAgainstAnInjectedDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 14, hour: 12)))
        let interval = try #require(ClipboardAssistantDetector.parseDateInterval("how many days until 2026-09-20?", now: now, timeZone: calendar.timeZone))
        #expect(interval.days == 6)
        #expect(ClipboardAssistantDetector.parseDateInterval("ordinary text", now: now, timeZone: calendar.timeZone) == nil)
        #expect(ClipboardAssistantDetector.parseDateInterval("until 2026-02-30", now: now, timeZone: calendar.timeZone) == nil)
    }

    @Test
    func convertsAZoneAwareTimestampAndRejectsAmbiguousZoneAbbreviations() throws {
        let conversion = try #require(ClipboardAssistantDetector.parseTimeZoneConversion(
            "2026-01-01 12:00 Asia/Shanghai to America/New_York"
        ))
        #expect(conversion.targetText.contains("2025-12-31 23:00:00"))
        #expect(ClipboardAssistantDetector.parseTimeZoneConversion("12:00 CST to UTC") == nil)
    }

    @Test
    func detectsPlainHTTPAndHTTPSURLs() {
        for text in ["http://example.com/path?q=1", "https://example.com/path?q=1"] {
            let detection = ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: allKinds,
                offersDownload: true
            )
            #expect(detection?.kind == .url)
            #expect(detection?.title == "example.com")
            #expect(detection?.secondaryActions.isEmpty == true)
            if case .openURL(let url)? = detection?.action {
                #expect(url.absoluteString == text)
            } else {
                Issue.record("URL action expected")
            }
        }
    }

    @Test
    func detectsBareAndMarkdownURLs() throws {
        let expectedBareURL = try #require(URL(string: "https://cy.ncss.cn"))
        let bareDetection = ClipboardAssistantDetector.detect(
            text: "cy.ncss.cn",
            enabledKinds: allKinds,
            offersDownload: true
        )
        #expect(bareDetection?.kind == .url)
        #expect(bareDetection?.title == "cy.ncss.cn")
        #expect(bareDetection?.action == .openURL(expectedBareURL))
        #expect(bareDetection?.secondaryActions.isEmpty == true)

        let expectedMarkdownURL = try #require(URL(string: "https://example.com/path?q=1"))
        let markdownDetection = ClipboardAssistantDetector.detect(
            text: "[Example link](https://example.com/path?q=1)",
            enabledKinds: allKinds,
            offersDownload: true
        )
        #expect(markdownDetection?.kind == .url)
        #expect(markdownDetection?.title == "example.com")
        #expect(markdownDetection?.action == .openURL(expectedMarkdownURL))
        #expect(markdownDetection?.secondaryActions.isEmpty == true)

        let expectedShareURL = try #require(URL(string: "https://v.douyin.com/example/"))
        let shareDetection = ClipboardAssistantDetector.detect(
            text: "3.56 复制打开抖音，看看【测试】 https://v.douyin.com/example/ 11/12",
            enabledKinds: allKinds,
            offersDownload: true
        )
        #expect(shareDetection?.kind == .url)
        #expect(shareDetection?.title == "v.douyin.com")
        #expect(shareDetection?.action == .openURL(expectedShareURL))
        #expect(shareDetection?.secondaryActions == [.openDownload(expectedShareURL)])
    }

    @Test
    func offersDownloadForSupportedURLWhenEnabled() throws {
        let url = try #require(URL(string: "https://youtu.be/example"))
        let detection = ClipboardAssistantDetector.detect(
            text: url.absoluteString,
            enabledKinds: allKinds,
            offersDownload: true
        )

        #expect(detection?.action == .openURL(url))
        #expect(detection?.secondaryActions == [.openDownload(url)])
    }

    @Test
    func offersDownloadForBilibiliURLWhenEnabled() throws {
        let url = try #require(URL(string: "https://www.bilibili.com/video/BV1c7GA6kEqN/"))
        let detection = ClipboardAssistantDetector.detect(
            text: url.absoluteString,
            enabledKinds: allKinds,
            offersDownload: true
        )

        #expect(detection?.action == .openURL(url))
        #expect(detection?.secondaryActions == [.openDownload(url)])
    }

    @Test
    func doesNotTreatArbitraryWordsAsURL() {
        let detection = ClipboardAssistantDetector.detect(text: "hello world", enabledKinds: allKinds)
        #expect(detection?.kind != .url)
    }

    @Test
    func detectsExistingLocalFilePathWithTilde() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
        let fileURL = temporaryDirectory.appendingPathComponent("zisla-assistant-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let detection = ClipboardAssistantDetector.detect(
            text: fileURL.path,
            enabledKinds: allKinds
        )
        #expect(detection?.kind == .filePath)
        #expect(detection?.title == fileURL.lastPathComponent)
        if case .revealInFinder(let url)? = detection?.action {
            #expect(url == fileURL.standardizedFileURL)
        } else {
            Issue.record("reveal action expected")
        }
        #expect(detection?.secondaryActions == [.compress(fileURL.standardizedFileURL)])
    }

    @Test
    func unresolvablePathKeepsPathKindWithoutCopyAction() {
        // Temp files get cleaned up and other apps' containers are unreachable; the copied value is
        // still a path, so it must not fall through to the Chinese/plain text branch.
        let path = "/zisla-missing-root-\(UUID().uuidString)/VKTemp/01E3BE85-1731/图像.png"
        let detection = ClipboardAssistantDetector.detect(text: path, enabledKinds: allKinds)
        #expect(detection?.kind == .filePath)
        #expect(detection?.title == "图像.png")
        #expect(detection?.detail == .path(path))
        #expect(detection?.actions.isEmpty == true)
    }

    @Test
    func missingFileInAnExistingFolderRevealsThatFolder() {
        let directory = FileManager.default.temporaryDirectory
        let missing = directory.appendingPathComponent("zisla-assistant-gone-\(UUID().uuidString).png")
        let detection = ClipboardAssistantDetector.detect(text: missing.path, enabledKinds: allKinds)
        #expect(detection?.kind == .filePath)
        if case .revealInFinder(let url)? = detection?.action {
            #expect(url.path == directory.path)
        } else {
            Issue.record("reveal action for the surviving parent directory expected")
        }
        #expect(detection?.secondaryActions.isEmpty == true)
    }

    @Test
    func rejectsValuesThatOnlyLookVaguelyLikePaths() {
        for text in ["/help", "hello world", "not/a/path"] {
            let detection = ClipboardAssistantDetector.detect(text: text, enabledKinds: allKinds)
            #expect(detection?.kind != .filePath, "expected \(text) not to read as a path")
        }
        // Whitespace in an unresolvable value means a command line, not a path.
        #expect(ClipboardAssistantDetector.filePathCandidate(from: "/usr/bin/env python3 main.py") == nil)
    }

    @Test
    func detectsEmailAddresses() {
        let detection = ClipboardAssistantDetector.detect(text: "someone@example.com", enabledKinds: allKinds)
        #expect(detection?.kind == .email)
        if case .composeMail(let address)? = detection?.action {
            #expect(address == "someone@example.com")
        } else {
            Issue.record("mail action expected")
        }
    }

    @Test
    func rejectsInvalidEmailShapes() {
        #expect(ClipboardAssistantDetector.isEmailAddress("not-an-email") == false)
        #expect(ClipboardAssistantDetector.isEmailAddress("a@b") == false)
        #expect(ClipboardAssistantDetector.isEmailAddress("@example.com") == false)
    }

    @Test
    func detectsPhoneNumbersWithDialAction() {
        let detection = ClipboardAssistantDetector.detect(text: "+86 138 0013 8000", enabledKinds: allKinds)
        #expect(detection?.kind == .phone)
        if case .callPhone(let value)? = detection?.action {
            #expect(value == "+8613800138000")
        } else {
            Issue.record("call action expected")
        }
        #expect(detection?.secondaryActions.isEmpty == true)
    }

    @Test
    func phoneDetectionDoesNotSwallowShortMath() {
        // "10-3" is arithmetic, not a phone number.
        let detection = ClipboardAssistantDetector.detect(text: "10-3", enabledKinds: allKinds)
        #expect(detection?.kind == .math)
    }

    @Test
    func parsesHexColorsIncludingShortForm() {
        for text in ["#0166ef", "#168", "#0166EF"] {
            let detection = ClipboardAssistantDetector.parseColor(text)
            #expect(detection?.kind == .color, "expected \(text) to parse")
        }
        let detection = ClipboardAssistantDetector.parseColor("#0166ef")
        #expect(abs((detection?.colorComponents?.blue ?? 0) - (0xef / 255.0)) < 0.01)
        if case .copyText(let value)? = detection?.action {
            #expect(value == "#0166ef")
        } else {
            Issue.record("copy action expected")
        }
    }

    @Test
    func parsesRGBAndHSLFunctions() {
        let rgb = ClipboardAssistantDetector.parseColor("rgb(1, 102, 239)")
        #expect(rgb?.kind == .color)
        #expect(abs((rgb?.colorComponents?.green ?? 0) - (102 / 255.0)) < 0.01)

        let hsl = ClipboardAssistantDetector.parseColor("hsl(210, 100%, 50%)")
        #expect(hsl?.kind == .color)
        #expect(abs((hsl?.colorComponents?.red ?? 1)) < 0.02)

        #expect(ClipboardAssistantDetector.parseColor("rgb(999, 0, 0)") == nil)
        #expect(ClipboardAssistantDetector.parseColor("#12") == nil)
        #expect(ClipboardAssistantDetector.parseColor("plain text") == nil)
    }

    @Test
    func evaluatesArithmeticExpressions() {
        #expect(ClipboardAssistantDetector.evaluateArithmetic("99999*99999") == 9_999_800_001)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("(1+2)*3") == 9)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("10/4") == 2.5)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("3 × 4 ÷ 2") == 6)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("-5+2") == -3)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("3 ** 2") == 9)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("3 ^2") == 9)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("2 ^ 3 ^ 2") == 512)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("1\t+\n1 =") == 2)
    }

    @Test
    func arithmeticDetectionSupportsTrailingEqualsAndBothCopyResults() {
        let detection = ClipboardAssistantDetector.detect(
            text: "1 + 2 =",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )

        #expect(detection?.kind == .math)
        #expect(detection?.detail == .mathExpression("1 + 2"))
        #expect(detection?.actions == [
            .copyText("3"),
            .copyFullExpression("1 + 2 = 3"),
        ])
        #expect(detection?.fullContent == "1 + 2 = 3")

        let compact = ClipboardAssistantDetector.detect(
            text: "1+1=",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(compact?.kind == .math)
        #expect(compact?.actions == [.copyText("2"), .copyFullExpression("1+1 = 2")])
    }

    @Test
    func rejectsMalformedArithmeticWithoutCrashing() {
        #expect(ClipboardAssistantDetector.evaluateArithmetic("1++") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("(") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("(1+2") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("abc+1") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("10/0") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("42") == nil)
        #expect(ClipboardAssistantDetector.evaluateArithmetic("") == nil)
    }

    @Test
    func formatsNumbersWithoutTrailingZeros() {
        #expect(ClipboardAssistantDetector.formatNumber(123456789) == "123456789")
        #expect(ClipboardAssistantDetector.formatNumber(2.5) == "2.5")
    }

    // MARK: - Date and time

    @Test
    func parsesISOStyleDates() {
        for text in ["2024-03-05", "2024/03/05", "2024年3月5日", "Mar 5, 2024"] {
            let parsed = ClipboardAssistantDetector.parseDateTime(text)
            #expect(parsed != nil, "expected \(text) to parse as a date")
        }
        let parsed = ClipboardAssistantDetector.parseDateTime("2024-03-05 14:30")
        #expect(parsed?.isDateOnly == false)
    }

    @Test
    func parsesTimeOfDayAsTimedEventOnToday() {
        let parsed = ClipboardAssistantDetector.parseDateTime("14:30")
        #expect(parsed?.isDateOnly == false)
        #expect(parsed != nil)
    }

    @Test
    func rejectsShortNumericTextAsDate() {
        // Short arithmetic must never become a calendar event.
        #expect(ClipboardAssistantDetector.parseDateTime("10-3") == nil)
        #expect(ClipboardAssistantDetector.parseDateTime("3.5") == nil)
        #expect(ClipboardAssistantDetector.parseDateTime("hello world") == nil)
        #expect(ClipboardAssistantDetector.parseDateTime("v1.2.3-beta") == nil)
    }

    @Test
    func dateTimeDetectionOffersCalendarAndCopyActions() {
        let detection = ClipboardAssistantDetector.detect(text: "2024-03-05", enabledKinds: allKinds)
        #expect(detection?.kind == .dateTime)
        #expect(detection?.actions.count == 2)
        if case .createCalendarEvent(_, let date, let isAllDay)? = detection?.action {
            #expect(isAllDay)
            let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
            #expect(components.year == 2024)
            #expect(components.month == 3)
            #expect(components.day == 5)
        } else {
            Issue.record("calendar action expected")
        }
        if case .copyText(let value)? = detection?.actions.last {
            #expect(value == "2024-03-05 00:00")
        } else {
            Issue.record("copy action expected")
        }
    }

    // MARK: - Non-current-system-language text

    @Test
    func detectsNonCurrentSystemLanguageTextWithTranslateAction() {
        let detection = ClipboardAssistantDetector.detect(
            text: "这是一段中文内容，用于验证语言识别。",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .nonSystemLanguageText)
        if case .translate(let text)? = detection?.action {
            #expect(text == "这是一段中文内容，用于验证语言识别。")
        } else {
            Issue.record("translate action expected")
        }
        #expect(detection?.actions.contains(.autoTranslate("这是一段中文内容，用于验证语言识别。")) == true)
        if case .characterCount(let count)? = detection?.detail {
            #expect(count == 18)
        } else {
            Issue.record("character count detail expected")
        }
    }

    @Test
    func automaticTranslationCanBeTheDefaultWithoutTruncatingTheForeignText() throws {
        let text = String(repeating: "这是一段用于验证完整翻译的中文内容。\n", count: 80)
        let detection = try #require(ClipboardAssistantDetector.detect(
            text: text,
            enabledKinds: [.nonSystemLanguageText],
            systemLanguageIdentifier: "en"
        ))
        let ordered = ClipboardAssistantActionOrder.ordered(
            detection.actions,
            for: .nonSystemLanguageText,
            using: [.nonSystemLanguageText: [.autoTranslate, .translate]]
        )
        let fullText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(ordered.first == .autoTranslate(fullText))
        #expect(ordered.contains(.translate(fullText)))
        #expect(detection.title.count < fullText.count)
    }

    @Test
    func currentSystemLanguageTextRemainsPlainText() {
        let detection = ClipboardAssistantDetector.detect(
            text: "plain English words used to verify language recognition",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .text)
    }

    @Test
    func shortEnglishWordsRemainPlainTextForEnglishInterface() {
        for text in ["no", "copy", "test", "run", "walk"] {
            let detection = ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "en"
            )
            #expect(detection?.kind == .text, "\(text) should not be treated as foreign text")
        }
    }

    @Test
    func englishEmojiNamesResolveInsteadOfPlainText() {
        // Emoji names are intentionally matched before plain text: a copied
        // "gift" or "OK" offers the emoji action instead of search/translate.
        for (text, emoji) in ["OK": "👌", "gift": "🎁", ":fire:": "🔥"] {
            let detection = ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "en"
            )
            #expect(detection?.kind == .emojiName, "\(text) is a known emoji name")
            #expect(detection?.emoji == emoji, "\(text) should resolve to \(emoji)")
        }
    }

    @Test
    func englishTextIsDetectedWhenTheSystemLanguageIsChinese() {
        let detection = ClipboardAssistantDetector.detect(
            text: "plain English words used to verify language recognition",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "zh-Hans"
        )
        #expect(detection?.kind == .nonSystemLanguageText)
    }

    @Test(arguments: AppLanguage.allCases)
    func textLanguageClassificationUsesAppLocale(language: AppLanguage) {
        let text = "This is an ordinary English paragraph with enough context for language detection."
        let detection = ClipboardAssistantDetector.detect(
            text: text,
            enabledKinds: [.text, .nonSystemLanguageText],
            locale: language.locale
        )
        let expectedKind: ClipboardAssistantKind = language == .english ? .text : .nonSystemLanguageText
        #expect(detection?.kind == expectedKind, "Classification must follow the selected app language: \(language.rawValue)")
        #expect(detection?.actions.contains(.autoTranslate(text)) == (language != .english))
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .traditionalChinese])
    func chineseScriptsRemainTextInBothChineseAppLanguages(language: AppLanguage) {
        for text in ["这是一段中文内容，用于验证语言识别。", "這是一段中文內容，用於驗證語言識別。"] {
            let detection = ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: [.text, .nonSystemLanguageText],
                locale: language.locale
            )
            #expect(detection?.kind == .text, "Chinese scripts must share the same primary language")
            #expect(detection?.actions.contains(.autoTranslate(text)) == false)
        }
    }

    @Test @MainActor
    func appLanguageChangesAffectTheNextContentDetection() throws {
        let suiteName = "Zisla.ClipboardAssistantDetectorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let languageStore = AppLanguageStore(defaults: defaults)
        let text = "This is an ordinary English paragraph with enough context for language detection."

        for language in [AppLanguage.english, .simplifiedChinese, .english] {
            languageStore.language = language
            let detection = ClipboardAssistantDetector.detect(
                content: .text(text),
                enabledKinds: [.text, .nonSystemLanguageText],
                locale: languageStore.language.locale
            )
            let expectedKind: ClipboardAssistantKind = language == .english ? .text : .nonSystemLanguageText
            #expect(detection?.kind == expectedKind, "Changing the app language must affect the next detection")
        }
    }

    @Test
    func appLanguageDetectionPreservesEmptyInputAndDisabledKinds() {
        for text in ["", " \n\t ", "12345", "💫"] {
            #expect(ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: [.nonSystemLanguageText],
                locale: AppLanguage.english.locale
            ) == nil)
        }

        let text = "这是一段中文内容，用于验证语言识别。"
        let detection = ClipboardAssistantDetector.detect(
            text: text,
            enabledKinds: [.text],
            locale: AppLanguage.english.locale
        )
        #expect(detection?.kind == .text)
        #expect(detection?.actions.contains(.autoTranslate(text)) == false)
    }

    // MARK: - Code

    @Test
    func detectsMultiLineCodeSnippets() {
        let code = """
        func greet(name: String) -> String {
            return "Hello \\(name)"
        }
        """
        let detection = ClipboardAssistantDetector.detect(text: code, enabledKinds: allKinds)
        #expect(detection?.kind == .code)
        if case .codeLines(let lines)? = detection?.detail {
            #expect(lines == 3)
        } else {
            Issue.record("code line detail expected")
        }
        if case .saveText? = detection?.action {
            // Saved snippets keep the full source.
        } else {
            Issue.record("save action expected")
        }
    }

    @Test
    func singleLineImportIsCode() {
        let detection = ClipboardAssistantDetector.detect(text: "import Foundation", enabledKinds: allKinds)
        #expect(detection?.kind == .code)
    }

    @Test
    func ordinaryProseIsNotCode() {
        let prose = "This is just an ordinary sentence without any structure."
        let detection = ClipboardAssistantDetector.detect(
            text: prose,
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .text)
    }

    @Test
    func detectsSnippetsWithoutStructuralPunctuation() {
        // Declarations, calls and imports carry no braces or semicolons, yet they are plainly code.
        for snippet in [
            "let count = 1\nlet total = count + 2",
            "print(\"hello\")",
            "const handler = buildHandler(config)",
            "x = compute(a, b)\ny = x * 2",
            "from pathlib import Path\np = Path.home()",
            ".card {\n  color: red;\n}",
            "SELECT name FROM users",
            "SELECT name FROM users;",
            "SELECT * FROM users WHERE id = 1",
            "(SELECT DISTINCT id FROM accounts)",
            "DELETE FROM tmp; SELECT id FROM users",
            "-- active users\nSELECT id FROM users",
            "SELECT id FROM users ORDER BY created_at DESC",
            "SELECT id FROM users LIMIT 10",
            "@State private var isOn = false",
            "viewModel.reload(force: true)",
            "builder\n  .build()",
            "{\"name\": \"zisla\", \"pinned\": true}",
            "<div class=\"row\">",
            "    total += price\n    count += 1",
        ] {
            let detection = ClipboardAssistantDetector.detect(text: snippet, enabledKinds: allKinds)
            #expect(detection?.kind == .code, "expected code for: \(snippet)")
        }

        // Qualified aliases ending in `.id` match the URL detector ahead of code detection, so
        // exercise the code classification path directly for these SQL shapes.
        for sql in [
            "select u.id, count(*) as total from public.users group by u.id;",
            "SELECT a.id FROM accounts JOIN users ON users.account_id = a.id",
        ] {
            let detection = ClipboardAssistantDetector.detect(text: sql, enabledKinds: [.code])
            #expect(detection?.kind == .code, "expected code for: \(sql)")
        }
    }

    @Test
    func proseWithParentheticalsAndFilenamesStaysText() {
        for prose in [
            "We finished the first draft. Tomorrow (Monday) we will review it.",
            "End of sentence. Next(1)",
            "Open report.pdf (attached) before noon.",
        ] {
            let detection = ClipboardAssistantDetector.detect(
                text: prose,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "en"
            )
            #expect(detection?.kind == .text, "expected text for: \(prose)")
            let expectedAction: ClipboardAssistantAction = prose.count > ClipboardAssistantDefaults.saveableTextLength
                ? .saveText(prose)
                : .search(prose)
            #expect(detection?.actions.contains(expectedAction) == true, "expected \(expectedAction) for: \(prose)")
        }
    }

    @Test
    func proseWithSelectAndFromStaysTextAndPreservesAutoTranslate() {
        for prose in [
            "Please select an option from the menu.",
            "Select an option from the menu.",
            "Select files from Finder.",
            "Users select tools carefully.\nResults vary from team to team.",
        ] {
            let english = ClipboardAssistantDetector.detect(
                text: prose,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "en"
            )
            #expect(english?.kind == .text, "expected text for: \(prose)")

            let foreign = ClipboardAssistantDetector.detect(
                text: prose,
                enabledKinds: allKinds,
                locale: Locale(identifier: "zh-Hans")
            )
            #expect(foreign?.kind == .nonSystemLanguageText, "expected nonSystemLanguageText for: \(prose)")
            #expect(foreign?.actions.contains(.autoTranslate(prose)) == true, "expected autoTranslate for: \(prose)")
            let expectedAction: ClipboardAssistantAction = prose.count > ClipboardAssistantDefaults.saveableTextLength
                ? .saveText(prose)
                : .search(prose)
            #expect(foreign?.actions.contains(expectedAction) == true, "expected \(expectedAction) for: \(prose)")
        }
    }

    @Test
    func proseSharingKeywordsWithCodeStaysText() {
        for prose in [
            "Let me know: are we still meeting tomorrow?",
            "The report came from the finance team and needs a review",
            "We should print the invoice and file it away",
            "Send me the file: report.pdf when you get a chance",
        ] {
            let detection = ClipboardAssistantDetector.detect(
                text: prose,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "en"
            )
            #expect(detection?.kind == .text, "expected text for: \(prose)")
        }

        let chinese = ClipboardAssistantDetector.detect(
            text: "从今天开始，我们要更认真地对待这件事情，不能再拖延了。",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(chinese?.kind == .nonSystemLanguageText)
    }

    @Test
    func chineseProgressTranscriptWithTechnicalFragmentsStaysText() {
        let prose = """
        进度 40%：按照项目的协作规则，我会先检查真实差异，再独立运行测试，不会直接照搬工具的结论。
        已在 8s 内运行 claude --model claude-opus-5 -p，并读取 /Users/example/project 下的文件。
        进度 42%：命令返回 403，后续由主线程继续；stream disconnected before completion: network error。
        已查看 1 张图像，也读取了文件并运行了命令。
        """

        let detection = ClipboardAssistantDetector.detect(
            text: prose,
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .nonSystemLanguageText)
    }

    @Test
    func guessesUsefulFileExtensions() {
        #expect(ClipboardAssistantDetector.guessCodeFileExtension("#include <stdio.h>") == "cpp")
        #expect(ClipboardAssistantDetector.guessCodeFileExtension("def main():\n    pass") == "py")
        #expect(ClipboardAssistantDetector.guessCodeFileExtension("const x = () => 1;") == "js")
    }

    // MARK: - Plain text

    @Test
    func shortPlainTextSearchesAndTranslates() {
        let detection = ClipboardAssistantDetector.detect(
            text: "hello world",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .text)
        #expect(detection?.actions.count == 2)
        if case .search(let query)? = detection?.action {
            #expect(query == "hello world")
        } else {
            Issue.record("search action expected")
        }
        if case .translate? = detection?.actions.last {
            // Translate is offered as the secondary action.
        } else {
            Issue.record("translate secondary action expected")
        }
    }

    @Test
    func shortForeignWordsOfferTranslationForChineseLanguage() {
        for text in ["hello", "world", "bonjour"] {
            let detection = ClipboardAssistantDetector.detect(
                text: text,
                enabledKinds: allKinds,
                systemLanguageIdentifier: "zh-Hans"
            )
            #expect(detection?.kind == .nonSystemLanguageText, "A copied foreign word must offer translation: \(text)")
            #expect(detection?.actions.contains(.translate(text)) == true)
            #expect(detection?.actions.contains(.autoTranslate(text)) == true)
        }
    }

    @Test
    func longPlainTextOffersSaveAction() {
        let longText = String(
            repeating: "This is an ordinary English paragraph with enough context for language detection. ",
            count: 2
        )
        let detection = ClipboardAssistantDetector.detect(
            text: longText,
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.kind == .text)
        if case .saveText(let saved)? = detection?.action {
            #expect(saved == longText.trimmingCharacters(in: .whitespaces))
        } else {
            Issue.record("save action expected for content over \(ClipboardAssistantDefaults.saveableTextLength) characters")
        }
    }

    @Test
    func textDetailCarriesCharacterAndWordCounts() {
        let detection = ClipboardAssistantDetector.detect(
            text: "one two three",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en"
        )
        #expect(detection?.detail == .characterAndWordCount(characters: 13, words: 3))

        let preview = ClipboardAssistantDetector.previewText(String(repeating: "x", count: 200))
        #expect(preview.count == 121)
        #expect(preview.hasSuffix("…"))
    }

    @Test
    func disabledKindsAreSkippedInPriorityOrder() {
        let kinds: Set<ClipboardAssistantKind> = [.math, .text]
        let urlDetection = ClipboardAssistantDetector.detect(text: "https://example.com", enabledKinds: kinds)
        #expect(urlDetection?.kind == .text, "URL kind disabled → falls through to text")

        let mathDetection = ClipboardAssistantDetector.detect(text: "(1+2)*3", enabledKinds: kinds)
        #expect(mathDetection?.kind == .math)

        let noneDetection = ClipboardAssistantDetector.detect(text: "hello world", enabledKinds: [.email])
        #expect(noneDetection == nil)

        let chineseFallback = ClipboardAssistantDetector.detect(
            text: "这是中文",
            enabledKinds: [ClipboardAssistantKind.text]
        )
        #expect(chineseFallback?.kind == .text, "non-system-language kind disabled → falls through to plain text")
    }

    @Test
    func detectsFileReferenceContentSize() async throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
        let fileURL = temporaryDirectory.appendingPathComponent("zisla-assistant-\(UUID().uuidString).bin")
        try Data(repeating: 7, count: 2048).write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let content = try ClipboardHistoryContent.file(at: fileURL)
        let detection = await ClipboardAssistantDetector.detectInBackground(content: content, enabledKinds: allKinds)
        #expect(detection?.kind == .file)
        #expect(detection?.title == fileURL.lastPathComponent)
        if case .fileSize(let bytes)? = detection?.detail {
            #expect(bytes == 2048)
        } else {
            Issue.record("file size detail expected")
        }
        #expect(detection?.secondaryActions == [.compress(fileURL.standardizedFileURL)])
    }

    @Test
    func imageDetectionReportsDimensionsOrReturnsNilForGarbage() async {
        // 1×1 red PNG
        let base64PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        guard let pngData = Data(base64Encoded: base64PNG) else {
            Issue.record("fixture decode failed")
            return
        }
        let detection = await ClipboardAssistantDetector.detectInBackground(content: .image(pngData), enabledKinds: allKinds)
        #expect(detection?.kind == .image)
        #expect(detection?.title.contains("1 × 1") == true)
        if case .imageSize(let wide, let high, _)? = detection?.detail {
            #expect(wide == 1)
            #expect(high == 1)
        } else {
            Issue.record("image size detail expected")
        }

        let garbage = await ClipboardAssistantDetector.detectInBackground(content: .image(Data([0x00, 0x01])), enabledKinds: allKinds)
        #expect(garbage == nil)
    }

    // MARK: - Installed applications

    private let safari = InstalledApplication(
        bundleIdentifier: "com.apple.Safari",
        displayName: "Safari",
        matchKeys: ["safari"]
    )

    @Test
    func detectsInstalledApplicationByCopiedName() {
        let detection = ClipboardAssistantDetector.detect(
            text: "safari",
            enabledKinds: allKinds,
            installedApplications: [safari]
        )
        #expect(detection?.kind == .app)
        #expect(detection?.title == "Safari")
        #expect(detection?.action == .openApp(
            bundleIdentifier: "com.apple.Safari", appName: "Safari"
        ))
    }

    @Test
    func appDetectionMatchesTheLocalizedDisplayName() {
        let weChat = InstalledApplication(
            bundleIdentifier: "com.tencent.xinWeChat",
            displayName: "微信",
            matchKeys: ["微信", "wechat"]
        )
        let detection = ClipboardAssistantDetector.detect(
            text: "微信",
            enabledKinds: allKinds,
            installedApplications: [weChat]
        )
        #expect(detection?.kind == .app)
        #expect(detection?.title == "微信")
    }

    @Test
    func appDetectionRunsBeforeForeignLanguageAndTextBranches() {
        // On a Chinese system "Safari" reads as English text; the exact application
        // name match must win so the user gets the launch action they copied for.
        let detection = ClipboardAssistantDetector.detect(
            text: "Safari",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "zh-CN",
            installedApplications: [safari]
        )
        #expect(detection?.kind == .app)
    }

    @Test
    func unknownTextStillFallsThroughToPlainTextField() {
        let detection = ClipboardAssistantDetector.detect(
            text: "hello world",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en",
            installedApplications: [safari]
        )
        #expect(detection?.kind == .text)
    }

    @Test
    func copiedNamesThatAreNotInstalledStayText() {
        // Deliberately ordinary English wording: an uninstalled name must simply
        // keep the plain-text behavior it had before the application branch.
        let detection = ClipboardAssistantDetector.detect(
            text: "Fancy New Editor",
            enabledKinds: allKinds,
            systemLanguageIdentifier: "en",
            installedApplications: [safari]
        )
        #expect(detection?.kind == .text, "actual kind: \(String(describing: detection?.kind))")
    }

    @Test
    func appKindDisabledKeepsTextBehavior() {
        var kinds = allKinds
        kinds.remove(.app)
        let detection = ClipboardAssistantDetector.detect(
            text: "safari",
            enabledKinds: kinds,
            systemLanguageIdentifier: "en",
            installedApplications: [safari]
        )
        #expect(detection?.kind == .text)
    }

    @Test
    func appOrderDefaultsToOpenThenSearchThenNoteThenShare() {
        #expect(ClipboardAssistantKind.allCases.contains(.app))
        #expect(ClipboardAssistantActionOrder.defaults(for: .app) == [
            .openApp, .search, .addToQuickNote, .share,
        ])
    }
}

struct ClipboardAssistantSearchEngineTests {
    @Test
    func buildsQueryURLsForEachEngine() throws {
        let google = try #require(ClipboardAssistantSearchEngine.google.queryURL(for: "swift ui"))
        #expect(google.absoluteString.hasPrefix("https://www.google.com/search?q="))

        let bing = try #require(ClipboardAssistantSearchEngine.bing.queryURL(for: "hello"))
        #expect(bing.host == "www.bing.com")

        let baidu = try #require(ClipboardAssistantSearchEngine.baidu.queryURL(for: "你好"))
        #expect(baidu.host == "www.baidu.com")
        #expect(baidu.query?.contains("wd=") == true)

        let duck = try #require(ClipboardAssistantSearchEngine.duckduckgo.queryURL(for: "duck"))
        #expect(duck.host == "duckduckgo.com")

        let sogou = try #require(ClipboardAssistantSearchEngine.sogou.queryURL(for: "hello"))
        #expect(sogou.host == "www.sogou.com")
        #expect(sogou.query?.contains("query=") == true)

        let quark = try #require(ClipboardAssistantSearchEngine.quark.queryURL(for: "hello"))
        #expect(quark.host == "quark.sm.cn")

        let so360 = try #require(ClipboardAssistantSearchEngine.so360.queryURL(for: "hello"))
        #expect(so360.host == "www.so.com")

        let brave = try #require(ClipboardAssistantSearchEngine.brave.queryURL(for: "hello"))
        #expect(brave.host == "search.brave.com")

        let yandex = try #require(ClipboardAssistantSearchEngine.yandex.queryURL(for: "hello"))
        #expect(yandex.host == "yandex.com")
        #expect(yandex.query?.contains("text=") == true)
    }

    @Test
    func yuanbaoPreservesTheSearchTermInItsResultURL() throws {
        let text = "Swift 语言 C++ & #编程"
        let url = try #require(ClipboardAssistantSearchEngine.yuanbao.queryURL(for: text))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "so.qq.com")
        #expect(components.path == "/isearch")
        #expect(components.queryItems == [URLQueryItem(name: "query", value: text)])
        #expect(components.percentEncodedQuery?.contains("C%2B%2B") == true)
    }

    @Test
    func encodesQueryParameters() throws {
        let url = try #require(ClipboardAssistantSearchEngine.google.queryURL(for: "a b&c=d"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = try #require(components.queryItems)
        #expect(query.first(where: { $0.name == "q" })?.value == "a b&c=d")
    }

    @Test
    func buildsCustomQueryURLsAndRejectsNonWebURLs() throws {
        let templated = try #require(ClipboardAssistantSearchEngine.custom.queryURL(
            for: "a b&c=d",
            customURL: "https://search.example.com/search?term={query}"
        ))
        let templatedComponents = try #require(URLComponents(url: templated, resolvingAgainstBaseURL: false))
        #expect(templatedComponents.queryItems?.first(where: { $0.name == "term" })?.value == "a b&c=d")

        let appended = try #require(ClipboardAssistantSearchEngine.custom.queryURL(
            for: "zisla",
            customURL: "https://search.example.com/search?lang=zh"
        ))
        let appendedComponents = try #require(URLComponents(url: appended, resolvingAgainstBaseURL: false))
        #expect(appendedComponents.queryItems?.first(where: { $0.name == "lang" })?.value == "zh")
        #expect(appendedComponents.queryItems?.first(where: { $0.name == "q" })?.value == "zisla")

        #expect(ClipboardAssistantSearchEngine.custom.queryURL(
            for: "zisla",
            customURL: "file:///tmp/search"
        ) == nil)
    }

    @Test
    func buildsTranslateURLWithTargetLanguage() throws {
        let url = try #require(ClipboardAssistantTranslate.url(text: "你好", targetLanguageCode: "en"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = try #require(components.queryItems)
        #expect(items.first(where: { $0.name == "tl" })?.value == "en")
        #expect(items.first(where: { $0.name == "sl" })?.value == "auto")

        // Chinese interface languages map onto Google's zh-CN code.
        let chinese = try #require(ClipboardAssistantTranslate.url(text: "hi", targetLanguageCode: "zh-CN"))
        #expect(chinese.absoluteString.contains("tl=zh-CN"))
    }

    @Test
    func choosesTranslationProviderByCountryCode() throws {
        #expect(ClipboardAssistantTranslate.provider(forCountryCode: "CN") == .baidu)
        #expect(ClipboardAssistantTranslate.provider(forCountryCode: " cn\n") == .baidu)
        #expect(ClipboardAssistantTranslate.provider(forCountryCode: "US") == .google)
        #expect(ClipboardAssistantTranslate.provider(forCountryCode: nil) == .google)

        let baidu = try #require(ClipboardAssistantTranslate.url(
            text: "hello & 你好",
            targetLanguageCode: "zh-CN",
            provider: .baidu
        ))
        let baiduComponents = try #require(URLComponents(url: baidu, resolvingAgainstBaseURL: false))
        let baiduItems = try #require(baiduComponents.queryItems)
        #expect(baidu.host == "fanyi.baidu.com")
        #expect(baiduItems.first(where: { $0.name == "query" })?.value == "hello & 你好")
        #expect(baiduItems.first(where: { $0.name == "lang" })?.value == "auto2zh")
        #expect(baiduComponents.fragment == "/")

        let traditionalChinese = try #require(ClipboardAssistantTranslate.url(
            text: "hello",
            targetLanguageCode: "zh-TW",
            provider: .baidu
        ))
        #expect(traditionalChinese.query?.contains("lang=auto2cht") == true)

        let japanese = try #require(ClipboardAssistantTranslate.url(
            text: "hello",
            targetLanguageCode: "ja",
            provider: .baidu
        ))
        #expect(japanese.query?.contains("lang=auto2jp") == true)
    }

    @Test
    func appLanguageMapsToTranslateTargets() {
        #expect(AppLanguage.simplifiedChinese.translateTargetCode == "zh-CN")
        #expect(AppLanguage.traditionalChinese.translateTargetCode == "zh-TW")
        #expect(AppLanguage.brazilianPortuguese.translateTargetCode == "pt-BR")
    }
}

struct ClipboardAssistantCurrencyDetectionTests {
    private let allKinds = Set(ClipboardAssistantKind.allCases)
    /// Detaches the tests from the machine's interface language: zh users convert to CNY.
    private let preferred = "CNY"

    @Test(arguments: AppLanguage.allCases)
    func defaultTargetCurrencyTracksInterfaceLanguage(language: AppLanguage) throws {
        let expectedCurrencies: [AppLanguage: String] = [
            .simplifiedChinese: "CNY", .traditionalChinese: "TWD", .english: "USD",
            .japanese: "JPY", .korean: "KRW", .french: "EUR", .german: "EUR",
            .spanish: "EUR", .brazilianPortuguese: "BRL", .italian: "EUR",
            .dutch: "EUR", .russian: "RUB", .arabic: "EGP", .thai: "THB",
            .indonesian: "IDR", .vietnamese: "VND", .turkish: "TRY",
        ]
        let expected = try #require(expectedCurrencies[language])
        let preferred = ClipboardAssistantDetector.currentPreferredCurrencyCode(language: language)
        #expect(preferred == expected)
        let source = expected == "USD" ? "EUR" : "USD"
        let detection = ClipboardAssistantDetector.detect(
            content: .text("100\(source)"),
            enabledKinds: allKinds,
            preferredCurrencyCode: preferred
        )
        #expect(detection?.detail == .currencyExpression(
            amount: 100, amountText: "100", sourceCurrencyCode: source, targetCurrencyCode: expected
        ))
    }

    private func detection(_ text: String) -> ClipboardAssistantDetection? {
        ClipboardAssistantDetector.detect(
            text: text,
            enabledKinds: allKinds,
            preferredCurrencyCode: preferred,
            locale: Locale(identifier: "en_US_POSIX")
        )
    }

    private func expression(_ detection: ClipboardAssistantDetection?)
        -> ClipboardAssistantDetail? {
        guard detection?.kind == .conversion else { return nil }
        return detection?.detail
    }

    @Test
    func detectsDefaultConversionRequestsWithoutTarget() {
        for text in ["100$", "100$=", "100dollar", "100dollar=", "100 dollar", "$100="] {
            guard case .currencyExpression(
                let amount, let amountText, let source, let target
            )? = expression(detection(text)) else {
                Issue.record("expected a currency conversion for \(text)")
                continue
            }
            #expect(amount == 100, "unexpected amount for \(text)")
            #expect(amountText == "100", "unexpected amount text for \(text)")
            #expect(source == "USD", "unexpected source for \(text)")
            #expect(target == "CNY", "expected the preferred currency as the default target for \(text)")
        }
    }

    @Test
    func detectsExplicitSymbolAndCodeTargets() {
        guard case .currencyExpression(100, "100", "USD", "CNY")? = expression(detection("100$=¥")) else {
            Issue.record("expected ¥ to resolve to the preferred currency")
            return
        }
        guard case .currencyExpression(100, "100", "USD", "EUR")? = expression(detection("100$=€")) else {
            Issue.record("expected € to resolve to EUR")
            return
        }
        for text in ["100$=CNY", "100usd=cny", "100 USD = CNY", "100$=CNY "] {
            guard case .currencyExpression(100, "100", "USD", "CNY")? = expression(detection(text)) else {
                Issue.record("expected \(text) to target CNY")
                continue
            }
        }
    }

    @Test
    func detectsNamedAndCodeSourceCurrencies() {
        for (text, source) in [("100eur", "EUR"), ("100 euros", "EUR"), ("100GBP", "GBP"),
                               ("100元=$", "CNY"), ("100美元=", "USD"), ("100rupees", "INR")] {
            guard case .currencyExpression(100, "100", source, _)? = expression(detection(text)) else {
                Issue.record("expected \(text) to read as \(source)")
                continue
            }
        }
    }

    @Test
    func recognizesJapaneseRegionalYenSymbol() {
        #expect(expression(detection("JP¥14,500")) == .currencyExpression(
            amount: 14500, amountText: "14,500", sourceCurrencyCode: "JPY", targetCurrencyCode: "CNY"
        ))
    }

    @Test
    func recognizesCurrencyCodesBeforeFractionalAmountsWithNonbreakingSpaces() {
        #expect(expression(detection("PHP\u{00A0}5,339.84")) == .currencyExpression(
            amount: 5339.84, amountText: "5,339.84", sourceCurrencyCode: "PHP", targetCurrencyCode: "CNY"
        ))
    }

    @Test(arguments: [
        ("JP¥", "JPY"), ("CN¥", "CNY"),
        ("US$", "USD"), ("$US", "USD"), ("HK$", "HKD"), ("$HK", "HKD"),
        ("A$", "AUD"), ("AU$", "AUD"), ("$AU", "AUD"),
        ("C$", "CAD"), ("CA$", "CAD"), ("$CA", "CAD"),
        ("S$", "SGD"), ("SG$", "SGD"), ("$SG", "SGD"),
        ("NZ$", "NZD"), ("$NZ", "NZD"), ("MX$", "MXN"), ("$MX", "MXN"),
        ("NT$", "TWD"), ("R$", "BRL"), ("EC$", "XCD"),
        ("$AR", "ARS"), ("$CL", "CLP"), ("$CO", "COP"), ("$UY", "UYU"),
        ("UK£", "GBP"), ("£GB", "GBP"),
    ])
    func regionalCurrencySymbolsWorkAsPrefixesSuffixesAndTargets(symbol: String, code: String) throws {
        for query in ["\(symbol)14,500", "14,500 \(symbol)"] {
            let parsed = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
                query, preferredCurrencyCode: "EUR"
            ), "expected a currency amount for \(query)")
            #expect(parsed.amount == 14500)
            #expect(parsed.amountText == "14,500")
            #expect(parsed.sourceCurrencyCode == code)
            #expect(parsed.targetCurrencyCode == nil)
        }
        let explicit = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
            "€14,500 to \(symbol)", preferredCurrencyCode: "EUR"
        ))
        #expect(explicit.sourceCurrencyCode == "EUR")
        #expect(explicit.targetCurrencyCode == code)
        #expect(explicit.amount == 14500)
    }

    @Test(arguments: [
        ("jp￥", "JPY"), ("ＪＰ￥", "JPY"), ("au$", "AUD"), ("ＣＡ＄", "CAD"),
        ("ＵＳ＄", "USD"), ("￦", "KRW"), ("cn￥", "CNY"),
    ])
    func currencySymbolsIgnoreLetterCaseAndCharacterWidth(symbol: String, code: String) throws {
        for query in ["\(symbol)14,500", "14,500 \(symbol)"] {
            let parsed = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
                query, preferredCurrencyCode: "EUR"
            ))
            #expect(parsed.amount == 14500)
            #expect(parsed.amountText == "14,500")
            #expect(parsed.sourceCurrencyCode == code)
        }
        #expect(ClipboardAssistantDetector.parseCurrencyConversion(
            "€100 = \(symbol)", preferredCurrencyCode: "EUR"
        )?.targetCurrencyCode == code)
    }

    @Test(arguments: [
        ("JPY", "JPY"), ("USD", "USD"), ("CHF", "CHF"),
        ("RMB", "CNY"), ("CNH", "CNY"), ("NTD", "TWD"),
        ("Rp", "IDR"), ("RM", "MYR"), ("Rs", "INR"), ("ｕｓｄ", "USD"),
    ])
    func currencyCodesAndAliasesAlsoWorkBeforeAmounts(token: String, code: String) throws {
        let parsed = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
            "\(token) 14,500", preferredCurrencyCode: "EUR"
        ))
        #expect(parsed.amount == 14500)
        #expect(parsed.amountText == "14,500")
        #expect(parsed.sourceCurrencyCode == code)
    }

    @Test
    func recognizesUnambiguousSystemCurrencySymbolsAcrossInterfaceLanguages() throws {
        let codes = Locale.commonISOCurrencyCodes.filter {
            ClipboardAssistantDetector.resolveCurrencyToken($0, preferred: "USD") == $0
        }
        var symbols: [String: Set<String>] = [:]
        var examples: [(symbol: String, text: String, code: String, locale: Locale)] = []
        for language in AppLanguage.allCases {
            let formatter = NumberFormatter()
            formatter.locale = language.locale
            formatter.numberStyle = .currency
            for code in codes {
                formatter.currencyCode = code
                let symbol = try #require(formatter.currencySymbol)
                    .folding(options: .widthInsensitive, locale: Locale(identifier: "en_US_POSIX"))
                    .uppercased()
                symbols[symbol, default: []].insert(code)
                examples.append((symbol, try #require(formatter.string(from: 14500)), code, language.locale))
            }
        }
        for (symbol, currencies) in symbols where currencies.count == 1 {
            let code = try #require(currencies.first)
            let parsed = ClipboardAssistantDetector.parseCurrencyConversion(
                "\(symbol) 1,234.56", preferredCurrencyCode: "USD"
            )
            #expect(parsed?.sourceCurrencyCode == code, "unrecognized system currency symbol: \(symbol.debugDescription) for \(code)")
            #expect(parsed?.amount == 1234.56, "incorrect amount for system currency symbol: \(symbol.debugDescription)")
            #expect(ClipboardAssistantDetector.resolveCurrencyToken(symbol, preferred: "USD") == code)
        }
        for example in examples where symbols[example.symbol]?.count == 1 {
            let parsed = ClipboardAssistantDetector.parseCurrencyConversion(
                example.text, preferredCurrencyCode: "USD", locale: example.locale
            )
            #expect(parsed?.sourceCurrencyCode == example.code, "unrecognized formatted currency: \(example.text.debugDescription)")
            #expect(parsed?.amount == 14500, "incorrect amount for formatted currency: \(example.text.debugDescription)")
        }
    }

    @Test(arguments: ["F CFA", "F\u{00A0}CFA", "F\u{202F}CFA"])
    func currencySymbolsPreserveSignificantInternalSpaces(symbol: String) {
        for query in ["\(symbol)100", "100\(symbol)"] {
            #expect(ClipboardAssistantDetector.parseCurrencyConversion(
                query, preferredCurrencyCode: "EUR"
            )?.sourceCurrencyCode == "XOF")
        }
        #expect(ClipboardAssistantDetector.parseCurrencyConversion(
            "FCFA100", preferredCurrencyCode: "EUR"
        )?.sourceCurrencyCode == "XAF")
    }

    @Test(arguments: ["\u{061C}", "\u{200E}", "\u{200F}"])
    func currencyAmountsAcceptOnlyFormattingDirectionMarksAtBoundaries(mark: String) throws {
        for query in ["\(mark)PHP\(mark)\u{00A0}5,339.84\(mark)", "\(mark)5,339.84\(mark)PHP\(mark)"] {
            let parsed = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
                query, preferredCurrencyCode: "CNY"
            ))
            #expect(parsed.amount == 5339.84)
            #expect(parsed.amountText == "5,339.84")
            #expect(parsed.sourceCurrencyCode == "PHP")
        }
    }

    @Test(arguments: [
        ("$", "CAD", "CAD"), ("$", "EUR", "USD"),
        ("¥", "JPY", "JPY"), ("¥", "EUR", "CNY"), ("￥", "CNY", "CNY"),
    ])
    func bareCurrencySymbolsKeepTheirPreferredCurrencyRules(symbol: String, preferred: String, source: String) {
        for query in ["\(symbol)100", "100\(symbol)"] {
            #expect(ClipboardAssistantDetector.parseCurrencyConversion(
                query, preferredCurrencyCode: preferred
            )?.sourceCurrencyCode == source)
        }
    }

    @Test(arguments: [
        ("CA$1 to cents", "CAD", 100.0), ("CN¥1 to 角", "CNY", 10.0),
        ("ＵＳＤ1 to cents", "USD", 100.0), ("100 cents to ca$", "CAD", 1.0),
    ])
    func regionalCurrenciesAlsoWorkWithMoneyDenominations(query: String, code: String, expected: Double) throws {
        let conversion = try #require(ClipboardAssistantDetector.parseMoneyConversion(
            query, preferredCurrencyCode: "CNY"
        ))
        #expect(conversion.source.currencyCode == code)
        #expect(conversion.target.currencyCode == code)
        #expect(conversion.amount * conversion.unitRate(from: 1) == expected)
    }

    @Test(arguments: [
        "", "JP¥", "JP¥14,50", "JP¥14,500.5.0", "JP¥14,500 extra", "price: JP¥14,500",
        "JP$14,500", "CN$14,500", "XX$14,500", "$XX14,500", "XYZ14,500",
        "JPY$14,500", "JP¥14,500 USD", "US$JP¥14,500", "US$14,500JP¥",
        "JP¥14,500==USD", "JP¥14,500 to XYZ", "JP¥14,500 to JPY",
        "JP¥14,500\u{0}", "JP¥14,500\u{202E}", "\u{202E}PHP5,339.84", "PHP5,339.84\u{2066}",
    ])
    func rejectsMalformedAndConflictingRegionalCurrencyAmounts(query: String) {
        #expect(ClipboardAssistantDetector.parseCurrencyConversion(query, preferredCurrencyCode: "EUR") == nil)
        #expect(ClipboardAssistantDetector.detect(
            text: query, enabledKinds: [.conversion], preferredCurrencyCode: "EUR", locale: Locale(identifier: "en_US_POSIX")
        ) == nil)
    }

    @Test
    func explicitRegionsOverridePreferredCurrenciesAndRespectTheFeatureSwitch() {
        for (query, preferred, source) in [
            ("JP¥14,500", "CNY", "JPY"), ("CN¥14,500", "JPY", "CNY"),
            ("US$14,500", "CAD", "USD"), ("CA$14,500", "USD", "CAD"),
            ("AU$14,500", "CAD", "AUD"), ("SG$14,500", "AUD", "SGD"),
        ] {
            let result = ClipboardAssistantDetector.detect(
                text: query, enabledKinds: allKinds, preferredCurrencyCode: preferred, locale: Locale(identifier: "en_US_POSIX")
            )
            #expect(result?.detail == .currencyExpression(
                amount: 14500, amountText: "14,500", sourceCurrencyCode: source, targetCurrencyCode: preferred
            ))
            #expect(ClipboardAssistantDetector.detect(
                text: query, enabledKinds: [.conversion], preferredCurrencyCode: source
            ) == nil)
            #expect(ClipboardAssistantDetector.detect(
                text: query, enabledKinds: [.math], preferredCurrencyCode: preferred
            ) == nil)
        }
    }

    @Test
    func regionalCurrencyAmountsKeepInputBoundsAndSeededAmountProperties() throws {
        let bounded = "JP¥" + String(repeating: " ", count: 191) + "14,500"
        #expect(bounded.count == 200)
        #expect(ClipboardAssistantDetector.parseCurrencyConversion(bounded, preferredCurrencyCode: "CNY")?.amount == 14500)
        #expect(ClipboardAssistantDetector.parseCurrencyConversion(bounded + "0", preferredCurrencyCode: "CNY") == nil)

        var seed: UInt64 = 0xC0FFEE
        for _ in 0..<32 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let amount = Int((seed >> 32) % 20001) - 10000
            let symbol = ["JP¥", "CA$", "AU$", "SG$"][Int(seed % 4)]
            let prefix = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
                "\(symbol)\(amount)", preferredCurrencyCode: "EUR"
            ))
            let suffix = try #require(ClipboardAssistantDetector.parseCurrencyConversion(
                "\(amount)\(symbol)", preferredCurrencyCode: "EUR"
            ))
            #expect(prefix == suffix)
            #expect(prefix.amount == Double(amount))
            #expect(ClipboardAssistantDetector.parseCurrencyConversion(
                "\(symbol)\(amount)=EUR trailing", preferredCurrencyCode: "EUR"
            ) == nil)
        }
    }

    @Test
    func keepsGroupedAndFractionalAmounts() {
        guard case .currencyExpression(let amount, "1,000.50", "USD", "CNY")? = expression(detection("$1,000.50=")) else {
            Issue.record("expected grouped amount to parse")
            return
        }
        #expect(amount == 1000.5)
    }

    @Test
    func crossCurrencyConversionsWithAmbiguousPreferredTarget() {
        // An amount in yuan with a CNY preference converts nothing: source equals the default target,
        // so the value must not read as a conversion.
        #expect(detection("100元")?.kind != .conversion)
        // Naming a different target still works.
        guard case .currencyExpression(100, "100", "CNY", "USD")? = expression(detection("100元=$")) else {
            Issue.record("expected 100元=$ to target USD")
            return
        }
        // Same reasoning for USD users copying dollars.
        #expect(
            ClipboardAssistantDetector.detect(
                text: "100$=USD",
                enabledKinds: allKinds,
                preferredCurrencyCode: "USD"
            )?.kind != .conversion
        )
        #expect(
            ClipboardAssistantDetector.detect(
                text: "100$",
                enabledKinds: allKinds,
                preferredCurrencyCode: "USD"
            )?.kind != .conversion
        )
    }

    @Test
    func rejectsValuesThatOnlyLookLikeConversions() {
        for text in ["2+2=", "100", "100%", "100 apples", "100$==¥", "hello world"] {
            #expect(detection(text)?.kind != .conversion, "expected \(text) not to read as a conversion")
        }
        // Arithmetic keeps the math branch; a stray currency token after the arithmetic is not
        // a conversion either (both parsers reject it, so it stays plain text).
        #expect(detection("2+2=")?.kind == .math)
        #expect(detection("100+50$=")?.kind != .conversion)
    }
}
