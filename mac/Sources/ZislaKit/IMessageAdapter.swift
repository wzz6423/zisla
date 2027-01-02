import AppKit
import Contacts
import Darwin
import Foundation
import SQLite3
import ZislaCore

public struct IMResolvedContact: Equatable, Sendable {
    public let displayName: String
    public let avatarData: Data?

    public init(displayName: String, avatarData: Data? = nil) {
        self.displayName = displayName
        self.avatarData = avatarData
    }
}

public enum IMContactAccessStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

public protocol IMContactResolving: Sendable {
    func authorizationStatus() -> IMContactAccessStatus
    func requestAccessIfNeeded() async -> Bool
    func resolve(handle: String) -> IMResolvedContact?
    func cachedResolve(handle: String) -> IMResolvedContact?
    func invalidateCache()
}

public extension IMContactResolving {
    func authorizationStatus() -> IMContactAccessStatus { .denied }
    func requestAccessIfNeeded() async -> Bool { false }
    func cachedResolve(handle: String) -> IMResolvedContact? { resolve(handle: handle) }
    func invalidateCache() {}
}

public struct IMContactEntry: Equatable, Sendable {
    public let displayName: String
    public let phoneNumbers: [String]
    public let emailAddresses: [String]
    public let avatarData: Data?

    public init(
        displayName: String,
        phoneNumbers: [String] = [],
        emailAddresses: [String] = [],
        avatarData: Data? = nil
    ) {
        self.displayName = displayName
        self.phoneNumbers = phoneNumbers
        self.emailAddresses = emailAddresses
        self.avatarData = avatarData
    }
}

/// Pure normalized contact lookup index supporting exact phones, CN/US national variants, and emails.
public struct IMContactIndex: Sendable {
    private let exactPhones: [String: IMResolvedContact]
    private let suffixPhones: [String: IMResolvedContact]
    private let emails: [String: IMResolvedContact]

    public init(entries: [IMContactEntry]) {
        var exactPhones: [String: IMResolvedContact] = [:]
        var suffixCandidates: [String: IMResolvedContact] = [:]
        var ambiguousSuffixes: Set<String> = []
        var emails: [String: IMResolvedContact] = [:]

        for entry in entries {
            let trimmedName = entry.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }
            let resolved = IMResolvedContact(displayName: trimmedName, avatarData: entry.avatarData)

            for rawPhone in entry.phoneNumbers {
                let digits = Self.phoneDigits(from: rawPhone)
                guard !digits.isEmpty else { continue }
                if exactPhones[digits] == nil {
                    exactPhones[digits] = resolved
                }
                if let national = Self.nationalPhoneKey(from: digits) {
                    if let existing = suffixCandidates[national], existing.displayName != resolved.displayName {
                        ambiguousSuffixes.insert(national)
                        suffixCandidates.removeValue(forKey: national)
                    } else if !ambiguousSuffixes.contains(national) {
                        suffixCandidates[national] = resolved
                    }
                }
            }

            for rawEmail in entry.emailAddresses {
                let normalized = Self.normalizedEmail(from: rawEmail)
                guard !normalized.isEmpty, emails[normalized] == nil else { continue }
                emails[normalized] = resolved
            }
        }

        self.exactPhones = exactPhones
        suffixPhones = suffixCandidates
        self.emails = emails
    }

    public func resolve(handle: String) -> IMResolvedContact? {
        let stripped = Self.stripHandleScheme(handle)
        guard !stripped.isEmpty else { return nil }
        if stripped.contains("@") {
            return emails[Self.normalizedEmail(from: stripped)]
        }
        let digits = Self.phoneDigits(from: stripped)
        guard !digits.isEmpty else { return nil }
        if let exact = exactPhones[digits] {
            return exact
        }
        if let national = Self.nationalPhoneKey(from: digits) {
            if let exactNational = exactPhones[national] {
                return exactNational
            }
            if let suffixMatch = suffixPhones[national] {
                return suffixMatch
            }
        }
        return suffixPhones[digits]
    }

    private static func stripHandleScheme(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("mailto:") {
            trimmed = String(trimmed.dropFirst("mailto:".count))
        } else if lower.hasPrefix("tel:") {
            trimmed = String(trimmed.dropFirst("tel:".count))
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizedEmail(from raw: String) -> String {
        stripHandleScheme(raw).lowercased()
    }

    private static func phoneDigits(from raw: String) -> String {
        let digits = String(raw.unicodeScalars.filter { $0.isASCII && $0 >= "0" && $0 <= "9" })
        if digits.hasPrefix("00"), digits.count > 4 {
            return String(digits.dropFirst(2))
        }
        return digits
    }

    private static func nationalPhoneKey(from digits: String) -> String? {
        if digits.count == 13, digits.hasPrefix("86") {
            return String(digits.dropFirst(2))
        }
        if digits.count == 11, digits.hasPrefix("1") {
            return String(digits.dropFirst(1))
        }
        return nil
    }
}

public final class SystemIMContactResolver: IMContactResolving, @unchecked Sendable {
    public static let shared = SystemIMContactResolver()

    private static let maxAvatarBytes = 256_000
    private let lock = NSLock()
    private var cachedIndex: IMContactIndex?
    private var isBuildingIndex = false
    private var changeObserver: NSObjectProtocol?

    private init() {
        changeObserver = NotificationCenter.default.addObserver(
            forName: .CNContactStoreDidChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.invalidateCache()
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    public func authorizationStatus() -> IMContactAccessStatus {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    public func requestAccessIfNeeded() async -> Bool {
        switch authorizationStatus() {
        case .authorized:
            return true
        case .denied:
            return false
        case .notDetermined:
            let granted = await withCheckedContinuation { continuation in
                CNContactStore().requestAccess(for: .contacts) { allowed, _ in
                    continuation.resume(returning: allowed)
                }
            }
            if granted {
                invalidateCache()
            }
            return granted
        }
    }

    public func resolve(handle: String) -> IMResolvedContact? {
        let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, authorizationStatus() == .authorized else { return nil }
        return loadIndexIfNeeded().resolve(handle: trimmed)
    }

    public func cachedResolve(handle: String) -> IMResolvedContact? {
        let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, authorizationStatus() == .authorized else { return nil }
        let (existing, shouldStartBuild) = lock.withLock { () -> (IMContactIndex?, Bool) in
            if let cachedIndex {
                return (cachedIndex, false)
            }
            if isBuildingIndex {
                return (nil, false)
            }
            isBuildingIndex = true
            return (nil, true)
        }
        if let existing {
            return existing.resolve(handle: trimmed)
        }
        if shouldStartBuild {
            Task.detached(priority: .utility) { [weak self] in
                let built = Self.buildIndexFromStore()
                self?.lock.withLock {
                    self?.cachedIndex = built
                    self?.isBuildingIndex = false
                }
            }
        }
        return nil
    }

    public func invalidateCache() {
        lock.withLock {
            cachedIndex = nil
        }
    }

    private func loadIndexIfNeeded() -> IMContactIndex {
        if let existing = lock.withLock({ cachedIndex }) {
            return existing
        }
        let built = Self.buildIndexFromStore()
        lock.withLock {
            cachedIndex = built
        }
        return built
    }

    private static func buildIndexFromStore() -> IMContactIndex {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            CNContactNicknameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactImageDataAvailableKey as CNKeyDescriptor,
            CNContactThumbnailImageDataKey as CNKeyDescriptor,
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var entries: [IMContactEntry] = []
        try? store.enumerateContacts(with: request) { contact, _ in
            let fullName = CNContactFormatter.string(from: contact, style: .fullName)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let nickname = contact.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            let org = contact.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = !nickname.isEmpty ? nickname : (!fullName.isEmpty ? fullName : org)
            guard !displayName.isEmpty else { return }
            let phones = contact.phoneNumbers.map { $0.value.stringValue }
            let emails = contact.emailAddresses.map { $0.value as String }
            let avatarData: Data? = if contact.imageDataAvailable,
                                       let data = contact.thumbnailImageData,
                                       !data.isEmpty,
                                       data.count <= maxAvatarBytes {
                data
            } else {
                nil
            }
            entries.append(IMContactEntry(
                displayName: displayName,
                phoneNumbers: phones,
                emailAddresses: emails,
                avatarData: avatarData
            ))
        }
        return IMContactIndex(entries: entries)
    }
}

public enum IMessageSendResult: Equatable, Sendable {
    case sent
    case automationDenied
    case failed
}

public protocol IMessageComposing: Sendable {
    @MainActor func composeMessage(to recipient: String, body: String) async -> Bool
    @MainActor func sendMessage(toChatGUID chatGUID: String, body: String) async -> IMessageSendResult
}

public extension IMessageComposing {
    @MainActor func sendMessage(toChatGUID chatGUID: String, body: String) async -> IMessageSendResult {
        .failed
    }
}

public struct NativeIMessageComposer: IMessageComposing, Sendable {
    private static let automationDeniedErrorCode = -1743
    private static let maxChatGUIDLength = 256

    static let sendMessageScriptSource = """
    on run argv
        set targetChatID to item 1 of argv
        set messageText to item 2 of argv
        tell application id "com.apple.MobileSMS"
            set targetChat to missing value
            try
                set targetChat to chat id targetChatID
            end try
            if targetChat is missing value then
                set previousDelimiters to AppleScript's text item delimiters
                try
                    set AppleScript's text item delimiters to ";"
                    set chatSuffix to last text item of targetChatID
                    set AppleScript's text item delimiters to previousDelimiters
                on error
                    set AppleScript's text item delimiters to previousDelimiters
                    set chatSuffix to targetChatID
                end try
                if chatSuffix is not "" then
                    repeat with candidate in chats
                        if (id of candidate) ends with (";" & chatSuffix) then
                            set targetChat to candidate
                            exit repeat
                        end if
                    end repeat
                end if
            end if
            if targetChat is missing value then error "chat not found" number -1728
            send messageText to targetChat
        end tell
    end run
    """

    public init() {}

    @MainActor public func sendMessage(toChatGUID chatGUID: String, body: String) async -> IMessageSendResult {
        guard !chatGUID.isEmpty,
              chatGUID.count <= Self.maxChatGUIDLength,
              !chatGUID.contains("\0"),
              !body.isEmpty,
              !body.contains("\0")
        else {
            return .failed
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: Self.executeSendScript(chatGUID: chatGUID, body: body))
            }
        }
    }

    private static func executeSendScript(chatGUID: String, body: String) -> IMessageSendResult {
        guard let script = NSAppleScript(source: sendMessageScriptSource) else {
            return .failed
        }
        // Pass chat GUID and message body strictly as Apple Event data, never interpolated into script source.
        let arguments = NSAppleEventDescriptor.list()
        arguments.insert(NSAppleEventDescriptor(string: chatGUID), at: 1)
        arguments.insert(NSAppleEventDescriptor(string: body), at: 2)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(arguments, forKeyword: AEKeyword(keyDirectObject))
        var error: NSDictionary?
        script.executeAppleEvent(event, error: &error)
        if let error {
            let code = (error[NSAppleScript.errorNumber] as? NSNumber)?.intValue
            return code == automationDeniedErrorCode ? .automationDenied : .failed
        }
        return .sent
    }

    @MainActor public func composeMessage(to recipient: String, body: String) async -> Bool {
        if let service = NSSharingService(named: .composeMessage),
           service.canPerform(withItems: [body]) {
            NSApp.activate(ignoringOtherApps: true)
            let token = UUID()
            return await withCheckedContinuation { continuation in
                let delegate = ComposeDelegate { succeeded in
                    Task { @MainActor in
                        DelegateStore.shared.delegates.removeValue(forKey: token)
                        continuation.resume(returning: succeeded)
                    }
                }
                DelegateStore.shared.delegates[token] = delegate
                service.delegate = delegate
                service.recipients = [recipient]
                service.perform(withItems: [body])
            }
        }
        guard let url = Self.fallbackComposeURL(recipient: recipient, body: body) else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    static func fallbackComposeURL(recipient: String, body: String) -> URL? {
        guard !recipient.isEmpty,
              !recipient.contains("\0"),
              !body.contains("\0")
        else { return nil }
        var components = URLComponents()
        components.scheme = "imessage"
        components.path = recipient
        components.queryItems = [URLQueryItem(name: "body", value: body)]
        return components.url
    }

    @MainActor
    private final class DelegateStore {
        static let shared = DelegateStore()
        var delegates: [UUID: ComposeDelegate] = [:]
    }

    private final class ComposeDelegate: NSObject, NSSharingServiceDelegate {
        private var completion: ((Bool) -> Void)?

        init(completion: @escaping (Bool) -> Void) {
            self.completion = completion
        }

        func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
            finish(true)
        }

        func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
            finish(false)
        }

        private func finish(_ succeeded: Bool) {
            guard let completion else { return }
            self.completion = nil
            completion(succeeded)
        }
    }
}

public struct IMessageAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .messages

    private static let typedStreamHeader = [UInt8]([0x04, 0x0B]) + Array("streamtyped".utf8)
    private static let nsStringClassMarker = [UInt8]([0x08]) + Array("NSString".utf8)
    private static let maxAttributedBodyBytes = 1_048_576
    private static let maxDecodedTextBytes = 262_144
    private static let groupChatStyle: Int32 = 43
    private static let objectReplacementScalar = "\u{FFFC}"

    private let databaseURL: URL
    private let isEnabled: @Sendable () -> Bool
    private let permissionStatus: @Sendable () -> OnboardingPermissionStatus
    private let composer: any IMessageComposing
    private let contactResolver: any IMContactResolving
    private let locale: @Sendable () -> Locale

    public init(
        databaseURL: URL = IMessageAdapter.defaultDatabaseURL(),
        isEnabled: @escaping @Sendable () -> Bool,
        permissionStatus: @escaping @Sendable () -> OnboardingPermissionStatus = {
            IMessageAdapter.currentFullDiskAccessStatus()
        },
        composer: any IMessageComposing = NativeIMessageComposer(),
        contactResolver: any IMContactResolving = SystemIMContactResolver.shared,
        locale: @escaping @Sendable () -> Locale = { AppLocalization.currentLanguage.locale }
    ) {
        self.databaseURL = databaseURL
        self.isEnabled = isEnabled
        self.permissionStatus = permissionStatus
        self.composer = composer
        self.contactResolver = contactResolver
        self.locale = locale
    }

    public static func currentFullDiskAccessStatus() -> OnboardingPermissionStatus {
        SystemPermissionStatusReader().read(.fullDiskAccess)
    }

    public static func defaultDatabaseURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        home.appendingPathComponent("Library/Messages/chat.db")
    }

    public func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard permissionStatus() == .granted else {
            throw IMNotificationAdapterError.permissionRequired(.fullDiskAccess)
        }
        let boundedLimit = min(max(limit, 1), IMNotificationService.maxMessagesPerPlatform)
        return try await Task.detached(priority: .userInitiated) { [self] in
            try self.readMessages(channelID: nil, limit: boundedLimit)
        }.value
    }

    public func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard permissionStatus() == .granted else {
            throw IMNotificationAdapterError.permissionRequired(.fullDiskAccess)
        }
        let trimmedChannel = channelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedChannel.isEmpty, !trimmedChannel.contains("\0") else {
            return []
        }
        let boundedLimit = min(max(limit, 1), 100)
        let fetched = try await Task.detached(priority: .userInitiated) { [self] in
            try self.readMessages(channelID: trimmedChannel, limit: boundedLimit)
        }.value
        var seen: Set<String> = []
        var deduped: [IMNotificationMessage] = []
        deduped.reserveCapacity(fetched.count)
        for message in fetched where seen.insert(message.messageID).inserted {
            deduped.append(message)
        }
        return deduped.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        let recipient = message.replyTarget?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let chatGUID = message.chatGUID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard message.canReply,
              (!recipient.isEmpty && !recipient.contains("\0")) || (!chatGUID.isEmpty && !chatGUID.contains("\0"))
        else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMNotificationAdapterError.emptyReply
        }
        if !chatGUID.isEmpty, !chatGUID.contains("\0") {
            switch await composer.sendMessage(toChatGUID: chatGUID, body: trimmed) {
            case .sent:
                return
            case .automationDenied:
                throw IMNotificationAdapterError.permissionRequired(.automation)
            case .failed:
                guard !message.isGroup, !recipient.isEmpty, recipient != chatGUID else {
                    throw IMNotificationAdapterError.replyComposeFailed
                }
            }
        }
        guard !recipient.isEmpty, !recipient.contains("\0") else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        let sent = await composer.composeMessage(to: recipient, body: trimmed)
        guard sent else {
            throw IMNotificationAdapterError.replyComposeFailed
        }
    }

    private func readMessages(channelID: String?, limit: Int) throws -> [IMNotificationMessage] {
        var info = stat()
        guard lstat(databaseURL.path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else {
            throw IMNotificationAdapterError.databaseUnavailable
        }
        let parentPath = databaseURL.deletingLastPathComponent().path
        var resolvedParent = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(parentPath, &resolvedParent) != nil else {
            throw IMNotificationAdapterError.databaseUnavailable
        }
        let parent = String(
            decoding: resolvedParent.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        let openPath = parent + "/" + databaseURL.lastPathComponent

        // Keep WAL active on normal reads; only retry with immutable=1 when open/prepare hits a read-only WAL/SHM error.
        do {
            return try queryMessages(at: openPath, messagesRoot: parent, channelID: channelID, limit: limit, immutable: false)
        } catch QueryFailure.readOnlyWALBlocked {
            do {
                return try queryMessages(at: openPath, messagesRoot: parent, channelID: channelID, limit: limit, immutable: true)
            } catch {
                throw IMNotificationAdapterError.databaseUnavailable
            }
        } catch {
            throw IMNotificationAdapterError.databaseUnavailable
        }
    }

    private enum QueryFailure: Error {
        case readOnlyWALBlocked
        case unavailable
    }

    private enum ChannelQueryMode {
        case all
        case channelJoined
        case unjoinedHandle
    }

    private struct AttachmentColumns {
        let hasGUID: Bool
        let hasFilename: Bool
        let hasTransferName: Bool
        let hasUTI: Bool
        let hasMimeType: Bool
        let hasTotalBytes: Bool
        let hasIsSticker: Bool
    }

    private static func selectSQL(
        mode: ChannelQueryMode,
        includeChatGUID: Bool,
        includeExpressiveStyle: Bool,
        includeAttachments: Bool
    ) -> String {
        let expressiveExpression = includeExpressiveStyle
            ? "COALESCE(NULLIF(m.expressive_send_style_id, ''), '')"
            : "''"
        let contentPredicate = includeAttachments
            ? "((m.text IS NOT NULL AND m.text != '') OR m.attributedBody IS NOT NULL OR EXISTS (SELECT 1 FROM message_attachment_join maj WHERE maj.message_id = m.ROWID))"
            : "((m.text IS NOT NULL AND m.text != '') OR m.attributedBody IS NOT NULL)"

        switch mode {
        case .channelJoined:
            let guidExpression = includeChatGUID ? "COALESCE(NULLIF(c.guid, ''), '')" : "''"
            return """
            SELECT
                m.ROWID,
                COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
                COALESCE(NULLIF(h.id, ''), ''),
                COALESCE(NULLIF(c.chat_identifier, ''), NULLIF(h.id, ''), ''),
                COALESCE(c.style, 0),
                COALESCE(NULLIF(c.display_name, ''), ''),
                m.text,
                m.attributedBody,
                m.date,
                COALESCE(m.is_read, 0),
                COALESCE(m.is_from_me, 0),
                \(guidExpression),
                \(expressiveExpression)
            FROM chat c
            JOIN chat_message_join cmj ON cmj.chat_id = c.ROWID
            JOIN message m ON m.ROWID = cmj.message_id
            LEFT JOIN handle h ON h.ROWID = m.handle_id
            WHERE c.chat_identifier = ?1
              AND COALESCE(m.associated_message_type, 0) = 0
              AND COALESCE(m.item_type, 0) = 0
              AND COALESCE(m.date_retracted, 0) = 0
              AND \(contentPredicate)
            ORDER BY m.date DESC
            LIMIT ?2
            """
        case .unjoinedHandle:
            return """
            SELECT
                m.ROWID,
                COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
                COALESCE(NULLIF(h.id, ''), ''),
                COALESCE(NULLIF(h.id, ''), ''),
                0,
                '',
                m.text,
                m.attributedBody,
                m.date,
                COALESCE(m.is_read, 0),
                COALESCE(m.is_from_me, 0),
                '',
                \(expressiveExpression)
            FROM message m
            JOIN handle h ON h.ROWID = m.handle_id
            WHERE h.id = ?1
              AND NOT EXISTS (SELECT 1 FROM chat_message_join cmj WHERE cmj.message_id = m.ROWID)
              AND COALESCE(m.associated_message_type, 0) = 0
              AND COALESCE(m.item_type, 0) = 0
              AND COALESCE(m.date_retracted, 0) = 0
              AND \(contentPredicate)
            ORDER BY m.date DESC
            LIMIT ?2
            """
        case .all:
            let guidExpression = if includeChatGUID {
                """
                COALESCE((
                    SELECT NULLIF(c.guid, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), '')
                """
            } else {
                "''"
            }
            return """
            SELECT
                m.ROWID,
                COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
                COALESCE(NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT NULLIF(c.chat_identifier, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT c.style
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), 0),
                COALESCE((
                    SELECT NULLIF(c.display_name, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), ''),
                m.text,
                m.attributedBody,
                m.date,
                COALESCE(m.is_read, 0),
                COALESCE(m.is_from_me, 0),
                \(guidExpression),
                \(expressiveExpression)
            FROM message m
            LEFT JOIN handle h ON h.ROWID = m.handle_id
            WHERE m.is_from_me = 0
              AND COALESCE(m.associated_message_type, 0) = 0
              AND COALESCE(m.item_type, 0) = 0
              AND COALESCE(m.date_retracted, 0) = 0
              AND \(contentPredicate)
            ORDER BY m.date DESC
            LIMIT ?1
            """
        }
    }

    private static func table(_ database: OpaquePointer, named tableName: String, hasColumn columnName: String) -> Bool {
        let pragma: String
        switch tableName {
        case "chat": pragma = "PRAGMA table_info(chat)"
        case "message": pragma = "PRAGMA table_info(message)"
        case "attachment": pragma = "PRAGMA table_info(attachment)"
        default: return false
        }
        var statement: OpaquePointer?
        let status = sqlite3_prepare_v3(
            database,
            pragma,
            -1,
            UInt32(SQLITE_PREPARE_NO_VTAB),
            &statement,
            nil
        )
        guard status == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            return false
        }
        defer { sqlite3_finalize(statement) }
        let target = columnName.lowercased()
        while sqlite3_step(statement) == SQLITE_ROW {
            if let existing = SQLiteTextColumn.string(from: statement, at: 1),
               existing.lowercased() == target {
                return true
            }
        }
        return false
    }

    private static func tableExists(_ database: OpaquePointer, named tableName: String) -> Bool {
        var statement: OpaquePointer?
        let sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?1 LIMIT 1"
        let status = sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil)
        guard status == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            return false
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, tableName, -1, transient) == SQLITE_OK else {
            return false
        }
        return sqlite3_step(statement) == SQLITE_ROW
    }

    private func unnamedGroupTitle(
        in database: OpaquePointer,
        channelID: String,
        locale: Locale
    ) -> String? {
        guard !channelID.isEmpty, !channelID.contains("\0") else { return nil }
        let sql = """
        SELECT DISTINCT h.id
        FROM chat c
        JOIN chat_handle_join chj ON chj.chat_id = c.ROWID
        JOIN handle h ON h.ROWID = chj.handle_id
        WHERE c.chat_identifier = ?1
          AND h.id IS NOT NULL
          AND h.id != ''
        LIMIT 8
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement
        else {
            sqlite3_finalize(statement)
            return nil
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, channelID, -1, transient) == SQLITE_OK else {
            return nil
        }
        var names: [String] = []
        var seen: Set<String> = []
        while sqlite3_step(statement) == SQLITE_ROW, names.count < 4 {
            guard let rawHandle = SQLiteTextColumn.string(from: statement, at: 0)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !rawHandle.isEmpty
            else { continue }
            let resolved = contactResolver.resolve(handle: rawHandle)?.displayName ?? rawHandle
            if seen.insert(resolved).inserted {
                names.append(resolved)
            }
        }
        guard !names.isEmpty else { return nil }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }

    private func groupHasKnownParticipant(in database: OpaquePointer, channelID: String) -> Bool {
        guard !channelID.isEmpty, !channelID.contains("\0") else { return false }
        let sql = """
        SELECT DISTINCT h.id
        FROM chat c
        JOIN chat_handle_join chj ON chj.chat_id = c.ROWID
        JOIN handle h ON h.ROWID = chj.handle_id
        WHERE c.chat_identifier = ?1
          AND h.id IS NOT NULL
          AND h.id != ''
        LIMIT 16
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement
        else {
            sqlite3_finalize(statement)
            return false
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, channelID, -1, transient) == SQLITE_OK else {
            return false
        }
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let rawHandle = SQLiteTextColumn.string(from: statement, at: 0)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !rawHandle.isEmpty
            else { continue }
            if contactResolver.resolve(handle: rawHandle) != nil {
                return true
            }
        }
        return false
    }

    private func chatHasOutgoingReply(in database: OpaquePointer, channelID: String) -> Bool {
        guard !channelID.isEmpty, !channelID.contains("\0") else { return false }
        let sql = """
        SELECT 1
        FROM chat c
        JOIN chat_message_join cmj ON cmj.chat_id = c.ROWID
        JOIN message m ON m.ROWID = cmj.message_id
        WHERE c.chat_identifier = ?1
          AND COALESCE(m.is_from_me, 0) != 0
        ORDER BY cmj.message_id DESC
        LIMIT 1
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement
        else {
            sqlite3_finalize(statement)
            return false
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, channelID, -1, transient) == SQLITE_OK else {
            return false
        }
        return sqlite3_step(statement) == SQLITE_ROW
    }

    private static func prepareAttachmentStatement(
        in database: OpaquePointer
    ) -> OpaquePointer? {
        let cols = AttachmentColumns(
            hasGUID: table(database, named: "attachment", hasColumn: "guid"),
            hasFilename: table(database, named: "attachment", hasColumn: "filename"),
            hasTransferName: table(database, named: "attachment", hasColumn: "transfer_name"),
            hasUTI: table(database, named: "attachment", hasColumn: "uti"),
            hasMimeType: table(database, named: "attachment", hasColumn: "mime_type"),
            hasTotalBytes: table(database, named: "attachment", hasColumn: "total_bytes"),
            hasIsSticker: table(database, named: "attachment", hasColumn: "is_sticker")
        )
        let sql = """
        SELECT
            a.ROWID,
            \(cols.hasGUID ? "COALESCE(NULLIF(a.guid, ''), CAST(a.ROWID AS TEXT))" : "CAST(a.ROWID AS TEXT)"),
            \(cols.hasFilename ? "COALESCE(NULLIF(a.filename, ''), '')" : "''"),
            \(cols.hasTransferName ? "COALESCE(NULLIF(a.transfer_name, ''), '')" : "''"),
            \(cols.hasUTI ? "COALESCE(NULLIF(a.uti, ''), '')" : "''"),
            \(cols.hasMimeType ? "COALESCE(NULLIF(a.mime_type, ''), '')" : "''"),
            \(cols.hasTotalBytes ? "COALESCE(a.total_bytes, 0)" : "0"),
            \(cols.hasIsSticker ? "COALESCE(a.is_sticker, 0)" : "0")
        FROM message_attachment_join maj
        JOIN attachment a ON a.ROWID = maj.attachment_id
        WHERE maj.message_id = ?1
        ORDER BY maj.ROWID ASC
        LIMIT 8
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement
        else {
            sqlite3_finalize(statement)
            return nil
        }
        return statement
    }

    private static func loadAttachments(
        forMessageRowID rowID: Int64,
        using statement: OpaquePointer?,
        messagesRoot: String
    ) -> [IMAttachment] {
        guard let statement else { return [] }
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
        guard sqlite3_bind_int64(statement, 1, rowID) == SQLITE_OK else { return [] }
        var attachments: [IMAttachment] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let attachmentID = SQLiteTextColumn.string(from: statement, at: 1) ?? "\(sqlite3_column_int64(statement, 0))"
            let rawFilename = SQLiteTextColumn.string(from: statement, at: 2) ?? ""
            let transferName = SQLiteTextColumn.string(from: statement, at: 3) ?? ""
            let uti = SQLiteTextColumn.string(from: statement, at: 4).flatMap { $0.isEmpty ? nil : $0 }
            let mimeType = SQLiteTextColumn.string(from: statement, at: 5).flatMap { $0.isEmpty ? nil : $0 }
            let totalBytesRaw = sqlite3_column_int64(statement, 6)
            let isSticker = sqlite3_column_int(statement, 7) != 0
            let displayName: String = if !transferName.isEmpty {
                transferName
            } else if !rawFilename.isEmpty {
                URL(fileURLWithPath: rawFilename).lastPathComponent
            } else {
                attachmentID
            }
            let safeURL = resolveSafeAttachmentURL(rawPath: rawFilename, messagesRoot: messagesRoot)
            attachments.append(IMAttachment(
                id: attachmentID,
                filename: displayName,
                mimeType: mimeType,
                uti: uti,
                totalBytes: totalBytesRaw > 0 ? totalBytesRaw : nil,
                localFileURL: safeURL,
                isSticker: isSticker
            ))
        }
        return attachments
    }

    static func resolveSafeAttachmentURL(rawPath: String, messagesRoot: String) -> URL? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else { return nil }
        let candidatePath: String
        let messagesPrefix = "~/Library/Messages/"
        if trimmed.hasPrefix(messagesPrefix) {
            candidatePath = messagesRoot + "/" + String(trimmed.dropFirst(messagesPrefix.count))
        } else if trimmed.hasPrefix("~/") {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            candidatePath = home + "/" + String(trimmed.dropFirst(2))
        } else if trimmed.hasPrefix("/") {
            candidatePath = trimmed
        } else {
            candidatePath = messagesRoot + "/" + trimmed
        }

        // Reject symlinks, directories, FIFOs, and empty files before resolving canonical paths.
        var info = stat()
        guard lstat(candidatePath, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size > 0
        else { return nil }

        let attachmentsRoot = messagesRoot + "/Attachments"
        var resolvedRoot = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(attachmentsRoot, &resolvedRoot) != nil else { return nil }
        let canonicalRoot = String(
            decoding: resolvedRoot.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )

        var resolvedFile = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(candidatePath, &resolvedFile) != nil else { return nil }
        let canonicalFile = String(
            decoding: resolvedFile.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        guard canonicalFile.hasPrefix(canonicalRoot + "/") else { return nil }
        return URL(fileURLWithPath: canonicalFile)
    }

    private static func attachmentPreviewText(for attachment: IMAttachment, locale: Locale) -> String {
        if attachment.isSticker {
            return AppLocalization.string("im.preview.sticker", locale: locale)
        }
        if attachment.isImage {
            return AppLocalization.string("im.preview.image", locale: locale)
        }
        if attachment.isVideo {
            return AppLocalization.string("im.preview.media", locale: locale)
        }
        if attachment.isAudio {
            return AppLocalization.string("im.preview.audio", locale: locale)
        }
        let base = AppLocalization.string("im.preview.file", locale: locale)
        let name = attachment.filename.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? base : "\(base) \(name)"
    }

    private func queryMessages(
        at path: String,
        messagesRoot: String,
        channelID: String?,
        limit: Int,
        immutable: Bool
    ) throws -> [IMNotificationMessage] {
        let database: OpaquePointer
        if immutable {
            guard let fallbackDB = Self.openImmutableReadOnlyDatabase(at: path) else {
                throw QueryFailure.unavailable
            }
            database = fallbackDB
        } else {
            let (normalDB, status) = Self.openReadOnlyDatabaseWithStatus(at: path)
            if let normalDB {
                database = normalDB
            } else {
                let baseCode = status & 0xFF
                throw (baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY)
                    ? QueryFailure.readOnlyWALBlocked
                    : QueryFailure.unavailable
            }
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 500)

        let includeChatGUID = Self.table(database, named: "chat", hasColumn: "guid")
        let includeExpressiveStyle = Self.table(database, named: "message", hasColumn: "expressive_send_style_id")
        let hasChatHandleJoin = Self.tableExists(database, named: "chat_handle_join")
        let hasAttachmentTables = Self.tableExists(database, named: "attachment")
            && Self.tableExists(database, named: "message_attachment_join")
        let attachmentStatement = hasAttachmentTables ? Self.prepareAttachmentStatement(in: database) : nil
        defer { sqlite3_finalize(attachmentStatement) }

        var groupTitleCache: [String: String?] = [:]
        var groupKnownCache: [String: Bool] = [:]
        var chatRepliedCache: [String: Bool] = [:]
        let currentLocale = locale()

        var results: [IMNotificationMessage] = []
        let modes: [ChannelQueryMode] = channelID == nil ? [.all] : [.channelJoined, .unjoinedHandle]
        for mode in modes {
            let remaining = limit - results.count
            guard remaining > 0 else { break }
            let sql = Self.selectSQL(
                mode: mode,
                includeChatGUID: includeChatGUID,
                includeExpressiveStyle: includeExpressiveStyle,
                includeAttachments: hasAttachmentTables
            )

            var statement: OpaquePointer?
            let prepareStatus = sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil)
            guard prepareStatus == SQLITE_OK, let statement else {
                sqlite3_finalize(statement)
                let baseCode = prepareStatus & 0xFF
                throw (baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY)
                    ? QueryFailure.readOnlyWALBlocked
                    : QueryFailure.unavailable
            }
            defer { sqlite3_finalize(statement) }
            if let channelID {
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                guard sqlite3_bind_text(statement, 1, channelID, -1, transient) == SQLITE_OK,
                      sqlite3_bind_int(statement, 2, Int32(remaining)) == SQLITE_OK
                else {
                    throw QueryFailure.unavailable
                }
            } else {
                guard sqlite3_bind_int(statement, 1, Int32(remaining)) == SQLITE_OK else {
                    throw QueryFailure.unavailable
                }
            }

            while sqlite3_step(statement) == SQLITE_ROW {
                let rowID = sqlite3_column_int64(statement, 0)
                guard let messageID = SQLiteTextColumn.string(from: statement, at: 1),
                      let rawSender = SQLiteTextColumn.string(from: statement, at: 2),
                      let rowChannelID = SQLiteTextColumn.string(from: statement, at: 3)
                else { continue }
                let chatStyle = sqlite3_column_int(statement, 4)
                let displayName = SQLiteTextColumn.string(from: statement, at: 5) ?? ""
                let rawText = SQLiteTextColumn.string(from: statement, at: 6)
                let resolvedText: String? = if let rawText, !rawText.isEmpty {
                    rawText
                } else {
                    Self.attributedBodyText(from: statement, at: 7)
                }
                let attachments = Self.loadAttachments(
                    forMessageRowID: rowID,
                    using: attachmentStatement,
                    messagesRoot: messagesRoot
                )
                let captionText: String?
                let text: String
                if !attachments.isEmpty {
                    let stripped = resolvedText?
                        .replacingOccurrences(of: Self.objectReplacementScalar, with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let nonEmptyCaption = (stripped?.isEmpty == false) ? stripped : nil
                    captionText = nonEmptyCaption
                    text = nonEmptyCaption ?? Self.attachmentPreviewText(for: attachments[0], locale: currentLocale)
                } else {
                    guard let cleaned = Self.cleanedPreviewText(resolvedText, locale: currentLocale) else { continue }
                    captionText = nil
                    text = cleaned
                }
                let rawDate = sqlite3_column_int64(statement, 8)
                let isFromMe = sqlite3_column_int(statement, 10) != 0
                let isRead = isFromMe || sqlite3_column_int(statement, 9) != 0
                let rawChatGUID = SQLiteTextColumn.string(from: statement, at: 11)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let chatGUID = rawChatGUID.isEmpty ? nil : rawChatGUID
                let expressiveEffect = IMMessageEffect.from(
                    expressiveSendStyleID: SQLiteTextColumn.string(from: statement, at: 12)
                )
                let isGroup = chatStyle == Self.groupChatStyle
                let resolvedChannel = rowChannelID.isEmpty ? (channelID ?? "") : rowChannelID
                let resolvedSenderContact = (!isFromMe && !rawSender.isEmpty)
                    ? contactResolver.resolve(handle: rawSender)
                    : nil
                let resolvedChannelContact = (!isGroup && !resolvedChannel.isEmpty)
                    ? contactResolver.resolve(handle: resolvedChannel)
                    : nil
                let knownGroupParticipant: Bool
                if isGroup, hasChatHandleJoin, !resolvedChannel.isEmpty {
                    if let cached = groupKnownCache[resolvedChannel] {
                        knownGroupParticipant = cached
                    } else {
                        let computed = groupHasKnownParticipant(in: database, channelID: resolvedChannel)
                        groupKnownCache[resolvedChannel] = computed
                        knownGroupParticipant = computed
                    }
                } else {
                    knownGroupParticipant = false
                }
                let hasReplied: Bool
                if isFromMe || resolvedSenderContact != nil || resolvedChannelContact != nil || knownGroupParticipant {
                    hasReplied = false
                } else if !resolvedChannel.isEmpty {
                    if let cached = chatRepliedCache[resolvedChannel] {
                        hasReplied = cached
                    } else {
                        let computed = chatHasOutgoingReply(in: database, channelID: resolvedChannel)
                        chatRepliedCache[resolvedChannel] = computed
                        hasReplied = computed
                    }
                } else {
                    hasReplied = false
                }
                let isKnownSender = isFromMe
                    || resolvedSenderContact != nil
                    || resolvedChannelContact != nil
                    || hasReplied
                    || knownGroupParticipant
                let sender: String
                if isFromMe {
                    sender = ""
                } else if let resolvedSenderContact {
                    sender = resolvedSenderContact.displayName
                } else if !rawSender.isEmpty {
                    sender = rawSender
                } else if isGroup && !displayName.isEmpty {
                    sender = displayName
                } else {
                    sender = ""
                }
                let senderID = (!isFromMe && !rawSender.isEmpty) ? rawSender : nil
                let conversationTitle: String?
                if !displayName.isEmpty {
                    conversationTitle = displayName
                } else if !isGroup, !resolvedChannel.isEmpty {
                    conversationTitle = resolvedChannelContact?.displayName
                } else if isGroup, hasChatHandleJoin, !resolvedChannel.isEmpty {
                    if let cached = groupTitleCache[resolvedChannel] {
                        conversationTitle = cached
                    } else {
                        let computed = unnamedGroupTitle(in: database, channelID: resolvedChannel, locale: currentLocale)
                        groupTitleCache[resolvedChannel] = computed
                        conversationTitle = computed
                    }
                } else {
                    conversationTitle = nil
                }
                let replyTarget: String? = if !isGroup, !resolvedChannel.isEmpty {
                    resolvedChannel
                } else if isGroup, let chatGUID {
                    chatGUID
                } else {
                    nil
                }
                results.append(IMNotificationMessage(
                    platform: .messages,
                    messageID: messageID,
                    sender: sender,
                    senderID: senderID,
                    channelID: resolvedChannel,
                    previewText: text,
                    timestamp: Self.decodeAppleEpoch(rawDate),
                    isRead: isRead,
                    canReply: replyTarget != nil,
                    replyTarget: replyTarget,
                    chatGUID: chatGUID,
                    isGroup: isGroup,
                    isFromMe: isFromMe,
                    conversationTitle: conversationTitle,
                    isKnownSender: isKnownSender,
                    expressiveEffect: expressiveEffect,
                    attachments: attachments,
                    captionText: captionText
                ))
            }
        }
        return results
    }

    static func cleanedPreviewText(_ raw: String?, locale: Locale) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let hadAttachment = raw.contains(objectReplacementScalar)
        let stripped = raw
            .replacingOccurrences(of: objectReplacementScalar, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !stripped.isEmpty {
            return stripped
        }
        return hadAttachment ? AppLocalization.string("im.preview.attachment", locale: locale) : nil
    }

    private static func openReadOnlyDatabaseWithStatus(
        at path: String,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> (OpaquePointer?, Int32) {
        var database: OpaquePointer?
        let baseFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        let status = opener(path, &database, baseFlags)
        if status == SQLITE_OK, let database {
            return (database, SQLITE_OK)
        }
        sqlite3_close(database)
        return (nil, status)
    }

    static func openReadOnlyDatabase(
        at path: String,
        allowImmutableFallback: Bool = true,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> OpaquePointer? {
        let (database, status) = openReadOnlyDatabaseWithStatus(at: path, opener: opener)
        if let database { return database }
        let baseCode = status & 0xFF
        guard allowImmutableFallback, baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY else {
            return nil
        }
        return openImmutableReadOnlyDatabase(at: path, opener: opener)
    }

    static func openImmutableReadOnlyDatabase(
        at path: String,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> OpaquePointer? {
        guard let uri = immutableReadOnlyURI(for: path) else { return nil }
        // macOS libsqlite3 rejects SQLITE_OPEN_NOFOLLOW when combined with SQLITE_OPEN_URI; re-check lstat instead.
        var info = stat()
        guard lstat(path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else { return nil }
        var database: OpaquePointer?
        let uriFlags = SQLITE_OPEN_URI | SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard opener(uri, &database, uriFlags) == SQLITE_OK, let database else {
            sqlite3_close(database)
            return nil
        }
        return database
    }

    static func immutableReadOnlyURI(for path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        var components = URLComponents()
        components.scheme = "file"
        components.host = ""
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "mode", value: "ro"),
            URLQueryItem(name: "immutable", value: "1"),
        ]
        return components.string
    }

    static func attributedBodyText(from statement: OpaquePointer, at column: Int32) -> String? {
        guard sqlite3_column_type(statement, column) == SQLITE_BLOB else { return nil }
        let byteCount = Int(sqlite3_column_bytes(statement, column))
        guard byteCount > 0, byteCount <= maxAttributedBodyBytes,
              let pointer = sqlite3_column_blob(statement, column)
        else { return nil }
        return decodeAttributedBody(Data(bytes: pointer, count: byteCount))
    }

    /// Parses the UTF-8 payload out of macOS Messages NSAttributedString typedstream blobs without NSUnarchiver.
    static func decodeAttributedBody(_ data: Data) -> String? {
        guard data.count <= maxAttributedBodyBytes else { return nil }
        let bytes = [UInt8](data)
        guard bytes.starts(with: typedStreamHeader),
              let markerRange = firstRange(of: nsStringClassMarker, in: bytes, from: typedStreamHeader.count)
        else { return nil }
        let scanStart = markerRange.upperBound
        // Allow up to 64 bytes for NSObject superclass metadata headers before the '+' UTF-8 length tag.
        let scanEnd = min(scanStart + 64, bytes.count)
        guard let plusIndex = bytes[scanStart..<scanEnd].firstIndex(of: 0x2B) else {
            return nil
        }
        var cursor = plusIndex + 1
        guard cursor < bytes.count else { return nil }

        let tag = bytes[cursor]
        cursor += 1
        let length: Int
        switch tag {
        case 0x00...0x7F:
            length = Int(tag)
        case 0x81:
            guard cursor + 2 <= bytes.count else { return nil }
            length = Int(bytes[cursor]) | (Int(bytes[cursor + 1]) << 8)
            cursor += 2
        case 0x82:
            guard cursor + 4 <= bytes.count else { return nil }
            let rawLength = UInt32(bytes[cursor])
                | (UInt32(bytes[cursor + 1]) << 8)
                | (UInt32(bytes[cursor + 2]) << 16)
                | (UInt32(bytes[cursor + 3]) << 24)
            guard rawLength <= UInt32(maxDecodedTextBytes) else { return nil }
            length = Int(rawLength)
            cursor += 4
        default:
            return nil
        }

        guard length > 0, length <= maxDecodedTextBytes, cursor + length <= bytes.count else {
            return nil
        }
        guard let decoded = String(bytes: bytes[cursor..<(cursor + length)], encoding: .utf8),
              !decoded.isEmpty
        else { return nil }
        return decoded
    }

    private static func firstRange(of needle: [UInt8], in haystack: [UInt8], from start: Int) -> Range<Int>? {
        guard !needle.isEmpty, start + needle.count <= haystack.count else { return nil }
        let limit = haystack.count - needle.count
        for index in start...limit where haystack[index..<(index + needle.count)].elementsEqual(needle) {
            return index..<(index + needle.count)
        }
        return nil
    }

    static func decodeAppleEpoch(_ rawDate: Int64) -> Date {
        let value = Double(rawDate)
        let seconds = abs(value) > 1_000_000_000_000 ? value / 1_000_000_000.0 : value
        return Date(timeIntervalSinceReferenceDate: seconds)
    }
}
