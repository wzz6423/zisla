import Foundation

/// Content kinds recognized by the clipboard assistant; each kind can be toggled in Settings.
public enum ClipboardAssistantKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case url
    case ipAddress
    case filePath
    case email
    case phone
    case color
    case math
    /// Legacy raw value retained so persisted settings from the former currency-only control decode.
    case currency
    case conversion
    case dateTime
    case address
    case flight
    case train
    case tracking
    case meeting
    case emojiName
    case code
    case shellCommand
    case nonSystemLanguageText = "chineseText"
    case app
    case appCannotOpen
    case savedContentMatch
    case text
    case image
    case file

    /// `currency` is migrated to `conversion` by `FeatureSettings` and is never shown as a separate control.
    public static let allCases: [Self] = [
        .url,
        .ipAddress,
        .filePath,
        .email,
        .phone,
        .color,
        .math,
        .conversion,
        .dateTime,
        .address,
        .flight,
        .train,
        .tracking,
        .meeting,
        .emojiName,
        .code,
        .shellCommand,
        .nonSystemLanguageText,
        .app,
        .appCannotOpen,
        .savedContentMatch,
        .text,
        .image,
        .file,
    ]

    /// SF Symbol shown in the toast and Settings; language-neutral on purpose.
    public var symbolName: String {
        switch self {
        case .url: "link"
        case .ipAddress: "network"
        case .filePath: "doc.text"
        case .email: "envelope"
        case .phone: "phone"
        case .color: "paintpalette"
        case .math: "equal.square"
        case .currency: "dollarsign"
        case .conversion: "arrow.left.arrow.right"
        case .dateTime: "calendar"
        case .address: "map"
        case .flight: "airplane"
        case .train: "tram"
        case .tracking: "shippingbox"
        case .meeting: "calendar.badge.plus"
        case .emojiName: "smiley"
        case .nonSystemLanguageText: "character.book.closed"
        case .app: "app"
        case .appCannotOpen: "app.badge.checkmark"
        case .savedContentMatch: "doc.text.magnifyingglass"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .shellCommand: "terminal"
        case .text: "text.quote"
        case .image: "photo"
        case .file: "doc"
        }
    }
}

/// Origin of a saved entry matched by Quick Actions.
public enum ClipboardAssistantSavedContentSource: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case quickNotes
    case clipboardHistory

    public var localizedTitleKey: String {
        switch self {
        case .quickNotes: "随记"
        case .clipboardHistory: "剪贴板"
        }
    }
}

/// User-configurable source priority when Quick Actions looks up copied text in Quick Notes and Clipboard History.
public enum ClipboardAssistantSavedContentPriority: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case quickNotesFirst
    case clipboardHistoryFirst

    public var orderedSources: [ClipboardAssistantSavedContentSource] {
        switch self {
        case .quickNotesFirst: [.quickNotes, .clipboardHistory]
        case .clipboardHistoryFirst: [.clipboardHistory, .quickNotes]
        }
    }

    public var menuTitle: String {
        switch self {
        case .quickNotesFirst: "随记优先"
        case .clipboardHistoryFirst: "剪贴板优先"
        }
    }
}

/// Matched entry returned when Quick Actions finds copied text inside Quick Notes or Clipboard History.
public struct ClipboardAssistantSavedContentMatch: Equatable, Sendable {
    public var source: ClipboardAssistantSavedContentSource
    public var content: String
    public var label: String?

    public init(
        source: ClipboardAssistantSavedContentSource,
        content: String,
        label: String? = nil
    ) {
        self.source = source
        self.content = content
        self.label = label
    }
}

/// Search engines offered for the "search copied text" action.
public enum ClipboardAssistantSearchEngine: String, Codable, CaseIterable, Sendable, Equatable {
    case google
    case bing
    case yuanbao
    case baidu
    case sogou
    case quark
    case so360
    case duckduckgo
    case brave
    case yandex
    case custom

    public static func regionalDefault(for locale: Locale = .current) -> Self {
        locale.region?.identifier == "CN" ? .yuanbao : .google
    }

    /// Builds the search URL for a query; returns `nil` for queries that cannot be encoded.
    public func queryURL(for text: String, customURL: String = "") -> URL? {
        if self == .custom {
            return Self.customQueryURL(for: text, template: customURL)
        }
        guard let endpoint else { return nil }
        var components = URLComponents(string: endpoint)
        components?.queryItems = [URLQueryItem(name: queryParameter, value: text)]
        // Yuanbao decodes literal plus signs as spaces in its search query.
        if self == .yuanbao, let encodedQuery = components?.percentEncodedQuery {
            components?.percentEncodedQuery = encodedQuery.replacingOccurrences(of: "+", with: "%2B")
        }
        return components?.url
    }

    private var endpoint: String? {
        switch self {
        case .google: "https://www.google.com/search"
        case .bing: "https://www.bing.com/search"
        case .yuanbao: "https://so.qq.com/isearch"
        case .baidu: "https://www.baidu.com/s"
        case .sogou: "https://www.sogou.com/web"
        case .quark: "https://quark.sm.cn/s"
        case .so360: "https://www.so.com/s"
        case .duckduckgo: "https://duckduckgo.com/"
        case .brave: "https://search.brave.com/search"
        case .yandex: "https://yandex.com/search/"
        case .custom: nil
        }
    }

    private var queryParameter: String {
        switch self {
        case .baidu: "wd"
        case .yuanbao, .sogou: "query"
        case .yandex: "text"
        default: "q"
        }
    }

    private static func customQueryURL(for text: String, template: String) -> URL? {
        let template = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !template.isEmpty else { return nil }

        if template.contains("{query}") {
            guard let encodedQuery = percentEncodedQuery(text) else { return nil }
            return webURL(from: template.replacingOccurrences(of: "{query}", with: encodedQuery))
        }

        guard var components = URLComponents(string: template),
              isWebURL(components) else {
            return nil
        }
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "q", value: text)]
        return components.url
    }

    private static func percentEncodedQuery(_ text: String) -> String? {
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "q", value: text)]
        return components.percentEncodedQuery.map { String($0.dropFirst(2)) }
    }

    private static func webURL(from value: String) -> URL? {
        guard let components = URLComponents(string: value), isWebURL(components) else {
            return nil
        }
        return components.url
    }

    private static func isWebURL(_ components: URLComponents) -> Bool {
        guard let scheme = components.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && components.host != nil
    }
}

/// Builds a translation web URL for the given text and BCP-47-ish target language code.
public enum ClipboardAssistantTranslate {
    public enum Provider: Equatable, Sendable {
        case google
        case baidu
    }

    public static func provider(forCountryCode countryCode: String?) -> Provider {
        countryCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "CN"
            ? .baidu
            : .google
    }

    public static func url(
        text: String,
        targetLanguageCode code: String,
        provider: Provider = .google
    ) -> URL? {
        switch provider {
        case .baidu:
            var components = URLComponents(string: "https://fanyi.baidu.com/mtpe-individual/transText")
            components?.queryItems = [
                URLQueryItem(name: "ext_channel", value: "Aldtype"),
                URLQueryItem(name: "query", value: text),
                URLQueryItem(name: "lang", value: "auto2\(baiduTargetLanguageCode(for: code))"),
            ]
            components?.fragment = "/"
            return components?.url
        case .google:
            var components = URLComponents(string: "https://translate.google.com/")
            let normalized = code.hasPrefix("zh") ? "zh-CN" : code
            components?.queryItems = [
                URLQueryItem(name: "sl", value: "auto"),
                URLQueryItem(name: "tl", value: normalized),
                URLQueryItem(name: "op", value: "translate"),
                URLQueryItem(name: "text", value: text),
            ]
            return components?.url
        }
    }

    private static func baiduTargetLanguageCode(for code: String) -> String {
        switch code {
        case "zh-CN": "zh"
        case "zh-TW": "cht"
        case "ja": "jp"
        case "ko": "kor"
        case "fr": "fra"
        case "es": "spa"
        case "pt-BR": "pot"
        case "ar": "ara"
        case "vi": "vie"
        default: code
        }
    }
}

/// Defaults for the clipboard assistant quick trigger.
public enum ClipboardAssistantDefaults {
    /// Keep the additional trigger separate from the numbered action shortcuts.
    public static let triggerHotkey = VoiceInputHotkeyPreset(
        keyCode: 45, // kVK_ANSI_N
        carbonModifiers: 0x0100, // cmdKey
        keyDisplayName: "N"
    )
    public static let dismissHotkey = VoiceInputHotkeyPreset(
        keyCode: 51,
        carbonModifiers: 0x0100,
        keyDisplayName: "⌫"
    )
    /// Text longer than this many characters offers a dedicated "save as file" action.
    public static let saveableTextLength = 50
}

/// Assistant keyboard configuration. A dedicated enum (instead of an optional preset)
/// so a cleared trigger persists as `.none`: JSONEncoder omits nil optionals entirely,
/// which would resurrect the default hotkey on every relaunch.
public enum ClipboardAssistantTriggerConfiguration: Codable, Equatable, Sendable {
    case none
    case hotkey(VoiceInputHotkeyPreset)

    public var hotkey: VoiceInputHotkeyPreset? {
        if case .hotkey(let preset) = self { return preset }
        return nil
    }

    public static let `default` = ClipboardAssistantTriggerConfiguration.hotkey(
        ClipboardAssistantDefaults.triggerHotkey
    )
}

/// Stable action identities stored in Settings. Runtime payloads stay in
/// `ClipboardAssistantAction`; only the order is persisted.
public enum ClipboardAssistantActionKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case openURL
    case lookupIP
    case openDownload
    case revealInFinder
    case search
    case translate
    case autoTranslate
    case composeMail
    case copyText
    case copyFullExpression
    case copyEmoji
    case compress
    case share
    case callPhone
    case addToQuickNote
    case sendToTeleprompter
    case saveImage
    case saveText
    case runShellCommand
    case runShellCommandInBackground
    case createCalendarEvent
    case openApp
    case repairAndOpenApp

    public var symbolName: String {
        switch self {
        case .openURL: "arrow.up.right.square"
        case .lookupIP: "network"
        case .openDownload: "arrow.down.circle"
        case .revealInFinder: "folder"
        case .search: "magnifyingglass"
        case .translate: "character.book.closed"
        case .autoTranslate: "character.bubble"
        case .composeMail: "envelope"
        case .copyText: "doc.on.doc"
        case .copyFullExpression: "doc.on.doc"
        case .copyEmoji: "smiley"
        case .compress: "archivebox"
        case .share: "square.and.arrow.up"
        case .callPhone: "phone"
        case .addToQuickNote: "note.text"
        case .sendToTeleprompter: "text.viewfinder"
        case .saveImage: "photo.badge.arrow.down"
        case .saveText: "square.and.arrow.down"
        case .runShellCommand: "terminal"
        case .runShellCommandInBackground: "gearshape"
        case .createCalendarEvent: "calendar.badge.plus"
        case .openApp: "arrow.up.forward.app"
        case .repairAndOpenApp: "app.badge.checkmark"
        }
    }
}

public enum ClipboardAssistantActionOrder {
    /// Provider lookups share the openURL kind; ordinary search needs its own entry to remain selectable.
    public static func defaults(for kind: ClipboardAssistantKind) -> [ClipboardAssistantActionKind] {
        switch kind {
        case .url: [.openURL, .openDownload, .addToQuickNote, .share]
        case .ipAddress: [.lookupIP, .openURL, .copyText, .addToQuickNote, .share]
        case .filePath: [.revealInFinder, .compress, .addToQuickNote, .share]
        case .file: [.revealInFinder, .compress, .copyText, .addToQuickNote, .share]
        case .email: [.composeMail, .addToQuickNote, .share]
        case .phone: [.callPhone, .addToQuickNote, .share]
        case .color: [.copyText, .addToQuickNote, .share]
        case .math: [.copyText, .copyFullExpression, .addToQuickNote, .sendToTeleprompter, .share]
        case .currency, .conversion: [.copyText, .copyFullExpression, .addToQuickNote, .sendToTeleprompter, .share]
        case .dateTime: [.createCalendarEvent, .copyText, .copyFullExpression, .addToQuickNote, .share]
        case .address: [.openURL, .copyText, .addToQuickNote, .share]
        case .flight, .train, .tracking: [.openURL, .search, .copyText, .addToQuickNote, .share]
        case .meeting: [.createCalendarEvent, .addToQuickNote, .share]
        case .emojiName: [.copyEmoji, .addToQuickNote, .share]
        case .nonSystemLanguageText: [.translate, .autoTranslate, .search, .saveText, .addToQuickNote, .sendToTeleprompter, .share]
        case .code: [.saveText, .addToQuickNote, .sendToTeleprompter, .share]
        case .shellCommand: [.runShellCommand, .runShellCommandInBackground, .search, .saveText, .addToQuickNote, .sendToTeleprompter, .share]
        case .app: [.openApp, .search, .addToQuickNote, .share]
        case .appCannotOpen: [.repairAndOpenApp]
        case .savedContentMatch: [.copyText, .search, .translate, .addToQuickNote, .share]
        case .text: [.search, .saveText, .translate, .addToQuickNote, .sendToTeleprompter, .share]
        case .image: [.saveImage, .addToQuickNote, .share]
        }
    }

    public static func normalized(
        _ order: [ClipboardAssistantActionKind],
        for kind: ClipboardAssistantKind
    ) -> [ClipboardAssistantActionKind] {
        let defaults = defaults(for: kind)
        var seen: Set<ClipboardAssistantActionKind> = []
        let normalized = (order + defaults).filter { defaults.contains($0) && seen.insert($0).inserted }
        // The first auto-translation upgrade appended it to the saved default order.
        if kind == .nonSystemLanguageText,
           !order.contains(.autoTranslate) || order == defaults.filter({ $0 != .autoTranslate }) + [.autoTranslate] {
            return normalized.filter { $0 != .autoTranslate }.flatMap {
                $0 == .translate ? [.translate, .autoTranslate] : [$0]
            }
        }
        return normalized
    }

    public static func normalized(
        _ orders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]]
    ) -> [ClipboardAssistantKind: [ClipboardAssistantActionKind]] {
        Dictionary(uniqueKeysWithValues: ClipboardAssistantKind.allCases.map { kind in
            var savedOrder = orders[kind] ?? defaults(for: kind)
            // Earlier IP preferences stored the lookup priority as openURL.
            if kind == .ipAddress, !savedOrder.contains(.lookupIP) {
                savedOrder = savedOrder.map { $0 == .openURL ? .lookupIP : $0 }
            }
            let order: [ClipboardAssistantActionKind]
            if let legacyDefault = legacyDefault(for: kind), savedOrder == legacyDefault {
                order = defaults(for: kind)
            } else {
                order = savedOrder
            }
            return (kind, normalized(order, for: kind))
        })
    }

    private static func legacyDefault(for kind: ClipboardAssistantKind) -> [ClipboardAssistantActionKind]? {
        switch kind {
        case .flight, .train: [.openURL, .copyText, .addToQuickNote, .share]
        case .math: [.copyText, .addToQuickNote, .share, .sendToTeleprompter]
        case .nonSystemLanguageText: [.translate, .search, .saveText, .addToQuickNote, .share, .sendToTeleprompter]
        case .code: [.saveText, .addToQuickNote, .share, .sendToTeleprompter]
        case .text: [.search, .saveText, .translate, .addToQuickNote, .share, .sendToTeleprompter]
        default: nil
        }
    }

    public static func ordered(
        _ actions: [ClipboardAssistantAction],
        for kind: ClipboardAssistantKind,
        using orders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]]
    ) -> [ClipboardAssistantAction] {
        let order = normalized(orders[kind] ?? defaults(for: kind), for: kind)
        let ranked = actions.enumerated().compactMap { index, action -> (Int, Int, ClipboardAssistantAction)? in
            guard let actionKind = action.kind else { return nil }
            return (order.firstIndex(of: actionKind) ?? order.count, index, action)
        }
        .sorted { lhs, rhs in lhs.0 == rhs.0 ? lhs.1 < rhs.1 : lhs.0 < rhs.0 }
        .map(\.2)
        return ranked + actions.filter { $0.kind == nil }
    }
}

/// An executable next-step action offered by the clipboard assistant.
public enum ClipboardAssistantAction: Equatable, Sendable {
    case openURL(URL)
    case openService(service: ClipboardAssistantService, url: URL)
    case openDownload(URL)
    case revealInFinder(URL)
    case openFolder(URL)
    case showContextNote(UUID)
    case copyContextNote(UUID)
    case deleteContextNote(UUID)
    case search(String)
    case translate(String)
    case autoTranslate(String)
    case composeMail(String)
    case copyText(String)
    case copyFullExpression(String)
    case copyEmoji(String)
    case compress(URL)
    case share
    case callPhone(String)
    case blockSourceApp(bundleIdentifier: String, appName: String)
    case addToQuickNote
    case sendToTeleprompter
    case saveImage(Data)
    case saveText(String)
    case runShellCommand(String)
    case runShellCommandInBackground(String)
    case createCalendarEvent(title: String, date: Date, isAllDay: Bool)
    case editCalendarEvent(ClipboardCalendarDraft)
    case openApp(bundleIdentifier: String, appName: String)
    case repairAndOpenApp(URL)

    /// Stable identity used by SwiftUI to disambiguate buttons.
    public var identifier: String {
        switch self {
        case .openURL: "openURL"
        case .openService(let service, _): "openService:\(service.rawValue)"
        case .openDownload: "openDownload"
        case .revealInFinder: "revealInFinder"
        case .openFolder: "openFolder"
        case .showContextNote: "showContextNote"
        case .copyContextNote: "copyContextNote"
        case .deleteContextNote: "deleteContextNote"
        case .search: "search"
        case .translate: "translate"
        case .autoTranslate: "autoTranslate"
        case .composeMail: "composeMail"
        case .copyText: "copyText"
        case .copyFullExpression: "copyFullExpression"
        case .copyEmoji(let emoji): "copyEmoji:\(emoji)"
        case .compress: "compress"
        case .share: "share"
        case .callPhone: "callPhone"
        case .blockSourceApp: "blockSourceApp"
        case .addToQuickNote: "addToQuickNote"
        case .sendToTeleprompter: "sendToTeleprompter"
        case .saveImage: "saveImage"
        case .saveText: "saveText"
        case .runShellCommand: "runShellCommand"
        case .runShellCommandInBackground: "runShellCommandInBackground"
        case .createCalendarEvent: "createCalendarEvent"
        case .editCalendarEvent: "editCalendarEvent"
        case .openApp: "openApp"
        case .repairAndOpenApp: "repairAndOpenApp"
        }
    }

    public var kind: ClipboardAssistantActionKind? {
        switch self {
        case .openURL: .openURL
        case .openService(let service, _): service == .ipInfo ? .lookupIP : .openURL
        case .openDownload: .openDownload
        case .revealInFinder: .revealInFinder
        case .openFolder, .showContextNote, .copyContextNote, .deleteContextNote: nil
        case .search: .search
        case .translate: .translate
        case .autoTranslate: .autoTranslate
        case .composeMail: .composeMail
        case .copyText: .copyText
        case .copyFullExpression: .copyFullExpression
        case .copyEmoji: .copyEmoji
        case .compress: .compress
        case .share: .share
        case .callPhone: .callPhone
        case .blockSourceApp: nil
        case .addToQuickNote: .addToQuickNote
        case .sendToTeleprompter: .sendToTeleprompter
        case .saveImage: .saveImage
        case .saveText: .saveText
        case .runShellCommand: .runShellCommand
        case .runShellCommandInBackground: .runShellCommandInBackground
        case .createCalendarEvent: .createCalendarEvent
        case .editCalendarEvent: .createCalendarEvent
        case .openApp: .openApp
        case .repairAndOpenApp: .repairAndOpenApp
        }
    }
}

/// Structured secondary line of a detection result. The presentation layer renders it with
/// locale-aware formatters so the detector itself stays free of user-facing strings.
public enum ClipboardAssistantDetail: Equatable, Sendable {
    case characterCount(Int)
    case characterAndWordCount(characters: Int, words: Int)
    case chineseCharacterCount(Int)
    case codeLines(Int)
    case imageSize(pixelsWide: Int, pixelsHigh: Int, byteCount: Int)
    case fileSize(bytes: Int)
    case mathExpression(String)
    /// Currency conversion preview while the live rate is still being fetched:
    /// "100 USD → CNY". Carries the numeric amount so callers can finish the math once the
    /// quote arrives without re-parsing user input.
    case currencyExpression(amount: Double, amountText: String, sourceCurrencyCode: String, targetCurrencyCode: String)
    /// Fetched live rate backing a completed conversion: "1 USD = 7.2340 CNY".
    case currencyRate(sourceCurrencyCode: String, targetCurrencyCode: String, rate: Double)
    case rgb(red: Double, green: Double, blue: Double, hex: String)
    case path(String)
    case localizedMessage(String)
    case savedContentMatch(source: ClipboardAssistantSavedContentSource, label: String?)
}

public struct ClipboardAssistantMoneyConversion: Equatable, Sendable {
    public struct Unit: Equatable, Sendable {
        public let currencyCode: String
        public let name: String
        public let majorUnitValue: Double

        public init(currencyCode: String, name: String, majorUnitValue: Double) {
            self.currencyCode = currencyCode
            self.name = name
            self.majorUnitValue = majorUnitValue
        }
    }

    public let amount: Double
    public let amountText: String
    public let source: Unit
    public let target: Unit

    public init(amount: Double, amountText: String, source: Unit, target: Unit) {
        self.amount = amount
        self.amountText = amountText
        self.source = source
        self.target = target
    }

    public func unitRate(from majorUnitRate: Double) -> Double {
        source.majorUnitValue * majorUnitRate / target.majorUnitValue
    }
}

/// Detection result rendered by the assistant toast.
public struct ClipboardAssistantDetection: Equatable, Sendable {
    public var kind: ClipboardAssistantKind
    /// One-line preview shown as the toast title (content preview or intrinsic value).
    public var title: String
    /// Secondary structured line rendered by the presentation layer.
    public var detail: ClipboardAssistantDetail?
    /// Offered actions; the first entry is the primary one fired by the quick trigger.
    public var actions: [ClipboardAssistantAction]
    /// Fill color preview for CSS color values (sRGB components).
    public var colorComponents: ColorComponents?
    /// Emoji character preview for emoji-name detections; `nil` otherwise.
    public var emoji: String?
    /// Full content available through the expandable preview; `nil` when there is nothing more
    /// to show than the one-line title.
    public var fullContent: String?
    public var moneyConversion: ClipboardAssistantMoneyConversion?
    public var contextNoteAddedAt: Date?

    public struct ColorComponents: Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public init(
        kind: ClipboardAssistantKind,
        title: String,
        detail: ClipboardAssistantDetail? = nil,
        actions: [ClipboardAssistantAction] = [],
        colorComponents: ColorComponents? = nil,
        fullContent: String? = nil,
        emoji: String? = nil,
        moneyConversion: ClipboardAssistantMoneyConversion? = nil,
        contextNoteAddedAt: Date? = nil
    ) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.actions = actions
        self.colorComponents = colorComponents
        self.fullContent = fullContent
        self.emoji = emoji
        self.moneyConversion = moneyConversion
        self.contextNoteAddedAt = contextNoteAddedAt
    }

    /// The primary action fired by the action button or the quick trigger.
    public var action: ClipboardAssistantAction? { actions.first }

    /// Additional actions rendered after the primary button.
    public var secondaryActions: [ClipboardAssistantAction] { Array(actions.dropFirst()) }
}
