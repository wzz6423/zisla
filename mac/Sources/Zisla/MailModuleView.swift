import AppKit
import ZislaCore
import ZislaKit
import SwiftUI
import UniformTypeIdentifiers

struct MailModuleView: View {
    @ObservedObject var model: AppModel
    @Binding var selection: MailSelection
    /// Holds the island open while the composer is up so an unfinished draft survives the pointer
    /// leaving the island.
    var onTransientInteractionChanged: (Bool) -> Void = { _ in }

    @State private var isComposing = false
    @State private var replyTarget: MailMessage?
    @State private var composeRecipient = ""
    @State private var composeRequestID: UUID?

    private var mail: MailService { model.mail }

    private var selectedAccount: MailAccount? {
        guard let accountName = selection.accountName else { return nil }
        return mail.activeAccounts.first { $0.id == accountName }
    }

    private var visibleMessages: [MailMessage] {
        mail.loadedMessages(for: selection.accountName)
    }

    private var selectedMessage: MailMessage? {
        selection.selectedMessage(in: visibleMessages)
    }

    var body: some View {
        HStack(spacing: 0) {
            messageList
                .frame(width: 232)
            contentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            consumeMailComposeRequest()
        }
        .onChange(of: model.mailComposeRequest) { _, _ in
            consumeMailComposeRequest()
        }
        .onChange(of: isComposing) { _, composing in
            onTransientInteractionChanged(composing)
        }
        .onDisappear {
            onTransientInteractionChanged(false)
        }
    }

    // MARK: - Content Area (switches between detail and compose based on isComposing)

    @ViewBuilder
    private var contentArea: some View {
        if isComposing {
            MailComposerView(
                model: model,
                replyTarget: replyTarget,
                initialRecipients: composeRecipient,
                onCancel: {
                    finishComposing()
                },
                onSent: {
                    finishComposing()
                }
            )
            .id(composeRequestID)
            .padding(.leading, 10)
            .transition(.opacity.combined(with: .move(edge: .trailing)))
        } else {
            messageDetail
                .padding(.leading, 10)
                .transition(.opacity.combined(with: .move(edge: .leading)))
        }
    }

    // MARK: - Message List

    private var messageList: some View {
        let visibleMessages = visibleMessages
        let unreadCount = visibleMessages.lazy.filter { !$0.isRead }.count
        let selectedID = selectedMessage?.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(AppLocalization.text("邮件"))
                    .font(.system(size: 12, weight: .semibold))
                if unreadCount > 0 {
                    Text("\(unreadCount)")
                        .font(.islandMicro(weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
                accountMenu
                Spacer(minLength: 2)
                MailMarkAllReadButton(mail: mail, messages: visibleMessages) { messages in
                    await model.markAllMailRead(messages)
                }
                MechanicalCircularActionButton(
                    flatSymbol: "square.and.pencil",
                    iconAnimation: .penOnEnvelope,
                    accentColor: .accentColor,
                    help: AppLocalization.text("发邮件")
                ) {
                    beginNewMessage()
                }
                if mail.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 24, height: 24)
                        .accessibilityLabel(AppLocalization.text("刷新收件箱"))
                } else {
                    IconButton(symbol: "arrow.clockwise", help: AppLocalization.text("刷新收件箱"), size: .compact) {
                        Task { await model.refreshMail() }
                    }
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 4)

            if let error = mail.errorDescription, !visibleMessages.isEmpty {
                Text(error)
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                    .lineLimit(1)
                    .help(error)
                    .padding(.horizontal, 4)
            }

            MailPaginationContainer(mail: mail, accountName: selection.accountName) { loadMore in
                MailSelectionScrollView(mail: mail, selection: $selection, onRefresh: {
                    Task { await model.refreshMail() }
                }) {
                    if mail.isLoading && visibleMessages.isEmpty {
                        ProgressView()
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let error = mail.errorDescription, visibleMessages.isEmpty {
                        VStack(spacing: 10) {
                            Label(AppLocalization.text("无法读取邮件"), systemImage: "envelope.badge.shield.half.filled")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.zislaWarning)
                            Text(error)
                                .font(.islandMicro())
                                .foregroundStyle(.secondary)
                                .lineLimit(5)
                                .multilineTextAlignment(.center)
                            AppLocalizedText("请在设置的“权限”页面管理授权。")
                                .font(.islandMicro())
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button(AppLocalization.text("重新读取")) { Task { await model.refreshMail() } }
                                .buttonStyle(IslandBorderedButtonStyle())
                                .controlSize(.mini)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if visibleMessages.isEmpty {
                        if selectedAccount != nil && mail.canLoadMore {
                            ProgressView()
                                .controlSize(.small)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .task(id: mail.paginationGeneration) {
                                    await loadMore()
                                }
                        } else {
                            EmptyState(
                                symbol: selectedAccount == nil ? "tray" : "envelope.badge",
                                title: selectedAccount == nil ? AppLocalization.text("收件箱为空") : AppLocalization.text("此账户没有邮件")
                            )
                        }
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(visibleMessages) { message in
                                messageRow(message, isSelected: message.id == selectedID && !isComposing)
                            }
                            if mail.canLoadMore {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 24)
                                    .opacity(mail.isLoading ? 1 : 0)
                                    .task(id: mail.paginationGeneration) {
                                        await loadMore()
                                    }
                            }
                        }
                    }
                }
            }
        }
        .padding(.trailing, 8)
    }

    // MARK: - Account Menu

    private var accountMenu: some View {
        Menu {
            Button {
                selectAccount(nil)
            } label: {
                if selection.accountName == nil {
                    Label(AppLocalization.text("全部已启用账户"), systemImage: "checkmark")
                } else {
                    Text(AppLocalization.text("全部已启用账户"))
                }
            }
            ForEach(mail.activeAccounts) { account in
                Button {
                    selectAccount(account.id)
                } label: {
                    if selection.accountName == account.id {
                        Label(account.displayName, systemImage: "checkmark")
                    } else {
                        Text(account.displayName)
                    }
                }
            }
        } label: {
            IconButtonLabel(
                symbol: "line.3.horizontal.decrease.circle",
                isActive: selection.accountName != nil,
                size: .compact
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(selectedAccount?.displayName ?? AppLocalization.text("全部已启用账户"))
    }

    // MARK: - Message Row

    private func messageRow(_ message: MailMessage, isSelected: Bool) -> some View {
        Button {
            if isComposing {
                withAnimation(.easeInOut(duration: 0.18)) {
                    finishComposing()
                }
            }
            selection.messageID = message.id
            if !message.isRead && !message.isFromLocalIndex {
                mail.markReadLocally(message)
                Task { await model.markMailRead(message) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(message.isRead ? Color.clear : Color.accentColor)
                        .frame(width: 5, height: 5)
                    Text(message.sender.isEmpty ? AppLocalization.text("未知发件人") : message.sender)
                        .font(.system(size: 10.5, weight: message.isRead ? .medium : .semibold))
                        .fitsSingleLine()
                    Spacer(minLength: 0)
                }
                Text(message.title)
                    .font(.islandMicro(weight: message.isRead ? .regular : .semibold))
                    .foregroundStyle(message.isRead ? .secondary : .primary)
                    .fitsSingleLine()
                Text(message.preview)
                    .font(.islandMicro())
                    .foregroundStyle(.tertiary)
                    .fitsSingleLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.16) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Message Detail

    @ViewBuilder
    private var messageDetail: some View {
        if let message = selectedMessage {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(message.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(2)
                        Text(message.sender.isEmpty ? AppLocalization.text("未知发件人") : message.sender)
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                            .fitsSingleLine()
                        Text("\(MailAccount.displayAccountName(message.accountName)) · \(message.receivedAt, format: .dateTime.month().day().hour().minute())")
                            .font(.islandMicro())
                            .foregroundStyle(.tertiary)
                            .fitsSingleLine()
                    }
                    Spacer(minLength: 6)
                    actionRail(for: message)
                }
                .frame(minHeight: 42)
                .padding(.bottom, 6)

                Group {
                    if let html = message.htmlBody {
                        MailHTMLView(html: html)
                            .id(message.id)
                    } else {
                        ScrollView(.vertical) {
                            Text(Self.messageBodyText(message))
                                .font(.system(size: 11))
                                .foregroundStyle(Color.primary.opacity(0.9))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .padding(10)
                        }
                        .scrollIndicators(.visible)
                        .thinScrollChrome(softensEdges: true)
                    }
                }
                .islandGlassSurface(
                    .input,
                    cornerRadius: IslandSurfaceGeometry.moduleInnerCornerRadius,
                    bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
                )
            }
        } else {
            EmptyState(symbol: "envelope.open", title: AppLocalization.text("选择一封邮件"))
        }
    }

    // MARK: - Action Rail

    private func actionRail(for message: MailMessage) -> some View {
        HStack(spacing: 6) {
            Button {
                beginReply(to: message)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrowshape.turn.up.left")
                        .skeuomorphicSymbolMotion("arrowshape.turn.up.left")
                    Text(AppLocalization.text("回复"))
                }
                .font(.islandMicro(weight: .semibold))
                .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandBorderedButtonStyle())
            .controlSize(.mini)
            .help(AppLocalization.text("打开回复编辑器"))

            Menu {
                Button {
                    Task { await model.markMailJunk(message) }
                } label: {
                    Label(AppLocalization.text("标记为垃圾邮件"), systemImage: "exclamationmark.triangle")
                }
                Divider()
                Button(role: .destructive) {
                    confirmDelete(message)
                } label: {
                    Label(AppLocalization.text("移到废纸篓"), systemImage: "trash")
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "ellipsis.circle")
                        .skeuomorphicSymbolMotion("ellipsis.circle")
                    Text(AppLocalization.text("其他操作"))
                }
                .font(.islandMicro(weight: .semibold))
                .skeuomorphicHoverGroup()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .controlSize(.mini)
            .help(AppLocalization.text("标记为垃圾邮件或移到废纸篓"))
        }
    }

    // MARK: - Helpers

    static func messageBodyText(_ message: MailMessage) -> String {
        message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? message.preview : message.body
    }

    private func selectAccount(_ accountName: String?) {
        selection.selectAccount(accountName, mail: mail)
    }

    private func consumeMailComposeRequest() {
        guard let request = model.takeMailComposeRequest() else { return }
        replyTarget = nil
        composeRecipient = request.recipient
        composeRequestID = request.id
        withAnimation(.easeInOut(duration: 0.2)) { isComposing = true }
    }

    private func beginNewMessage() {
        replyTarget = nil
        composeRecipient = ""
        composeRequestID = UUID()
        withAnimation(.easeInOut(duration: 0.2)) { isComposing = true }
    }

    private func beginReply(to message: MailMessage) {
        replyTarget = message
        composeRecipient = ""
        composeRequestID = UUID()
        withAnimation(.easeInOut(duration: 0.2)) { isComposing = true }
    }

    private func finishComposing() {
        isComposing = false
        replyTarget = nil
        composeRecipient = ""
        composeRequestID = nil
    }

    private func confirmDelete(_ message: MailMessage) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppLocalization.text("将邮件移到废纸篓？")
        alert.informativeText = AppLocalization.text("这封邮件可在 Mail.app 的废纸篓中恢复。")
        alert.addButton(withTitle: AppLocalization.text("移到废纸篓"))
        alert.addButton(withTitle: AppLocalization.text("取消"))
        WindowPlacement.prepareModal(alert.window, on: WindowPlacement.screenUnderMouse())
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task { await model.deleteMail(message) }
    }
}

struct MailSelection {
    var messageID: String?
    var accountName: String?

    func selectedMessage(in messages: [MailMessage]) -> MailMessage? {
        messages.first { $0.id == messageID } ?? messages.first
    }

    @MainActor
    mutating func selectAccount(_ accountName: String?, mail: MailService) {
        self.accountName = accountName
        messageID = mail.loadedMessages(for: accountName).first?.id
    }

    @MainActor
    mutating func reconcile(mail: MailService) {
        if let accountName, !mail.activeAccounts.contains(where: { $0.id == accountName }) {
            selectAccount(nil, mail: mail)
            return
        }
        guard messageID == nil || (!mail.isLoading && mail.errorDescription == nil && !mail.canLoadMore) else { return }
        messageID = selectedMessage(in: mail.loadedMessages(for: accountName))?.id
    }
}

struct MailSelectionScrollView<Content: View>: View {
    @ObservedObject var mail: MailService
    @Binding var selection: MailSelection
    let onRefresh: @MainActor () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            MailRefreshScrollView(isEnabled: !mail.isLoading, onRefresh: onRefresh, content: content)
                .onChange(of: mail.paginationGeneration, initial: true) { _, _ in selection.reconcile(mail: mail) }
                .onChange(of: mail.activeAccounts) { _, _ in selection.reconcile(mail: mail) }
                .task { [messageID = selection.messageID] in
                    if let messageID { proxy.scrollTo(messageID) }
                }
        }
    }
}

struct MailMarkAllReadButton: View {
    @ObservedObject var mail: MailService
    let messages: [MailMessage]
    let action: @MainActor ([MailMessage]) async -> Void

    @Environment(\.locale) private var locale
    @State private var isSubmitting = false

    private var isDisabled: Bool {
        let unread = messages.lazy.filter { !$0.isRead }
        return isSubmitting || mail.isMutating || unread.isEmpty || unread.contains(where: \.isFromLocalIndex)
    }

    var body: some View {
        let label = AppLocalization.string("将列表中的邮件标记为已读", locale: locale)
        MechanicalCircularActionButton(
            flatSymbol: "checkmark.circle",
            iconAnimation: .envelopeStack,
            accentColor: .zislaSuccess,
            help: label,
            isDisabled: isDisabled
        ) {
            isSubmitting = true
            Task {
                await action(messages)
                isSubmitting = false
            }
        }
        .opacity(isDisabled ? 0.4 : 1)
        .accessibilityLabel(label)
    }
}

struct MailPaginationContainer<Content: View>: View {
    @ObservedObject var mail: MailService
    let accountName: String?
    @ViewBuilder var content: (@escaping @MainActor () async -> Void) -> Content

    @State private var request: Request?

    private struct Request: Equatable {
        let generation: Int
        let accountName: String?
    }

    var body: some View {
        VStack(spacing: 0) {
            content {
                guard !mail.isLoading else { return }
                request = Request(generation: mail.paginationGeneration, accountName: accountName)
            }
        }
        // Loading placeholders and recycled lazy rows must not cancel a page already in flight.
        // Capture the task's request before SwiftUI can replace the state with a newer one.
        .task(id: request) { [request] in
            guard request != nil else { return }
            await mail.loadMore()
        }
    }
}

// MARK: - Inline Composer (composing inside the island, not a popover)

private struct MailComposerView: View {
    @ObservedObject var model: AppModel
    let replyTarget: MailMessage?
    let onCancel: () -> Void
    let onSent: () -> Void

    @State private var selectedSenderAddress: String?
    @State private var recipients: String
    @State private var subject = ""
    @State private var messageBody = ""
    @State private var isSending = false
    @State private var attachmentURLs: [URL] = []

    init(
        model: AppModel,
        replyTarget: MailMessage?,
        initialRecipients: String,
        onCancel: @escaping () -> Void,
        onSent: @escaping () -> Void
    ) {
        self.model = model
        self.replyTarget = replyTarget
        self.onCancel = onCancel
        self.onSent = onSent
        _recipients = State(initialValue: initialRecipients)
    }

    private var isReply: Bool { replyTarget != nil }
    private var availableAccounts: [MailAccount] { model.mail.activeAccounts }

    /// A sender identity = account name + one specific email address under that account.
    private struct SenderIdentity: Identifiable {
        let accountName: String
        let address: String
        var id: String { "\(accountName)\u{1F}\(address)" }
    }

    /// Flattens all email addresses across all accounts; accounts with no addresses fall back to the account name.
    private var senderIdentities: [SenderIdentity] {
        availableAccounts.flatMap { account -> [SenderIdentity] in
            guard !account.emailAddresses.isEmpty else {
                return [SenderIdentity(accountName: account.id, address: account.id)]
            }
            return account.emailAddresses.map {
                SenderIdentity(accountName: account.id, address: $0)
            }
        }
    }

    private var selectedIdentity: SenderIdentity? {
        guard let selectedSenderAddress else { return senderIdentities.first }
        return senderIdentities.first { $0.address == selectedSenderAddress } ?? senderIdentities.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // header bar + close button
            composerHeader

            // form area
            if isReply {
                VStack(alignment: .leading, spacing: 10) {
                    replyInfo
                    bodyEditor
                        .frame(maxHeight: .infinity)

                    if !attachmentURLs.isEmpty {
                        attachmentList
                    }
                }
                .padding(.top, 12)
                .frame(maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    senderPicker
                    recipientField
                    subjectField
                    bodyEditor
                        .frame(maxHeight: .infinity)

                    if !attachmentURLs.isEmpty {
                        attachmentList
                    }
                }
                .padding(.vertical, 12)
                .frame(maxHeight: .infinity)
            }

            // bottom toolbar: attachment buttons + send/cancel
            toolbar
        }
        .onAppear { selectFirstSenderIfNeeded() }
        .onChange(of: availableAccounts) { _, _ in selectFirstSenderIfNeeded() }
    }

    // MARK: Header

    private var composerHeader: some View {
        HStack {
            Label(isReply ? AppLocalization.text("回复邮件") : AppLocalization.text("新邮件"), systemImage: isReply ? "arrowshape.turn.up.left" : "square.and.pencil")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Spacer()
            Button(action: onCancel) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .skeuomorphicSymbolMotion("xmark.circle.fill")
                    .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .help(AppLocalization.text("关闭"))
        }
        .frame(height: 32)
        .padding(.horizontal, 4)
    }

    // MARK: Reply Info

    @ViewBuilder
    private var replyInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(AppLocalization.text("原始邮件"), systemImage: "envelope.open")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            Text(replyTarget?.title ?? "")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
            Text(AppLocalization.text("通过 %@ 回复给 %@", MailAccount.displayAccountName(replyTarget?.accountName ?? ""), replyTarget?.sender ?? ""))
                .font(.islandMicro())
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.fillControl)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    // MARK: Form Fields

    @ViewBuilder
    private var senderPicker: some View {
        if senderIdentities.count > 1 {
            HStack(spacing: 6) {
                Text(AppLocalization.text("发件人"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .frame(width: 52, alignment: .leading)
                Menu {
                    // group by account, show all addresses under each account inline
                    ForEach(availableAccounts) { account in
                        let identities = senderIdentities.filter { $0.accountName == account.id }
                        Section(MailAccount.displayAccountName(account.id)) {
                            ForEach(identities) { identity in
                                Button {
                                    selectedSenderAddress = identity.address
                                } label: {
                                    if selectedIdentity?.id == identity.id {
                                        Label(MailAccount.displayAccountName(identity.address), systemImage: "checkmark")
                                    } else {
                                        Text(MailAccount.displayAccountName(identity.address))
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(selectedIdentity.map { MailAccount.displayAccountName($0.address) } ?? AppLocalization.text("系统默认账户"))
                            .fitsSingleLine()
                        if let identity = selectedIdentity, identity.accountName != identity.address {
                            Text("· \(MailAccount.displayAccountName(identity.accountName))")
                                .font(.islandMicro())
                                .foregroundStyle(.tertiary)
                                .fitsSingleLine()
                        }
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8))
                            .foregroundStyle(.tertiary)
                    }
                }
                .menuStyle(.borderlessButton)
                Spacer()
            }
        } else if let identity = senderIdentities.first {
            HStack(spacing: 6) {
                Text(AppLocalization.text("发件人"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .frame(width: 52, alignment: .leading)
                Text(MailAccount.displayAccountName(identity.address))
                    .font(.system(size: 11, weight: .medium))
                if identity.accountName != identity.address {
                    Text("· \(MailAccount.displayAccountName(identity.accountName))")
                        .font(.islandMicro())
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }
        }
    }

    private var recipientField: some View {
        HStack(spacing: 6) {
            Text(AppLocalization.text("收件人"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .fitsSingleLine()
                .frame(width: 52, alignment: .leading)
            TextField(AppLocalization.text("多个地址用逗号分隔"), text: $recipients)
                .font(.system(size: 11))
                .textFieldStyle(.plain)
        }
    }

    private var subjectField: some View {
        HStack(spacing: 6) {
            Text(AppLocalization.text("主题"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .fitsSingleLine()
                .frame(width: 52, alignment: .leading)
            TextField(AppLocalization.text("邮件主题"), text: $subject)
                .font(.system(size: 11))
                .textFieldStyle(.plain)
        }
    }

    // MARK: Body Editor

    private var bodyEditor: some View {
        TextEditor(text: $messageBody)
            .thinScrollChrome(softensEdges: true)
            .font(.system(size: 12))
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(minHeight: 180)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.fillControl)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.strokeCard, lineWidth: 1)
            }
    }

    // MARK: Attachments

    private var attachmentList: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 6)], spacing: 6) {
            ForEach(attachmentURLs.indices, id: \.self) { index in
                AttachmentChip(url: attachmentURLs[index]) {
                    attachmentURLs.remove(at: index)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 0) {
            // left side: attachment tool buttons
            HStack(spacing: 4) {
                // add file
                Button {
                    chooseAttachments(title: "添加附件", allowedContentTypes: [.item])
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "paperclip")
                            .skeuomorphicSymbolMotion("paperclip")
                        Text(AppLocalization.text("添加文件"))
                    }
                    .font(.system(size: 10.5))
                    .skeuomorphicHoverGroup()
                }
                .buttonStyle(IslandBorderedButtonStyle())
                .controlSize(.small)
                .help(AppLocalization.text("添加附件"))

                // add image
                Button {
                    chooseAttachments(title: "添加图片", allowedContentTypes: [.image])
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo")
                            .skeuomorphicSymbolMotion("photo")
                        Text(AppLocalization.text("添加图片"))
                    }
                    .font(.system(size: 10.5))
                    .skeuomorphicHoverGroup()
                }
                .buttonStyle(IslandBorderedButtonStyle())
                .controlSize(.small)
                .help(AppLocalization.text("插入图片"))

                Divider()
                    .frame(height: 16)

                if !attachmentURLs.isEmpty {
                    Text(AppLocalization.text("%ld 个附件", attachmentURLs.count))
                        .font(.islandMicro())
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            // right side: cancel / send
            HStack(spacing: 8) {
                Button(AppLocalization.text("取消")) { onCancel() }
                    .buttonStyle(IslandBorderedButtonStyle())
                    .controlSize(.small)

                Button {
                    send()
                } label: {
                    if isSending {
                        ProgressView().controlSize(.small)
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "paperplane.fill")
                                .skeuomorphicSymbolMotion("paperplane.fill")
                            Text(AppLocalization.text("发送"))
                        }
                        .skeuomorphicHoverGroup()
                    }
                }
                .buttonStyle(IslandBorderedButtonStyle(prominent: true))
                .controlSize(.small)
                .disabled(isSending || messageBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    // MARK: Logic

    private func chooseAttachments(title: String, allowedContentTypes: [UTType]) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = AppLocalization.text("添加")
        panel.allowedContentTypes = allowedContentTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK else { return }
        attachmentURLs.append(contentsOf: panel.urls)
    }

    private func selectFirstSenderIfNeeded() {
        guard !isReply else { return }
        guard !senderIdentities.contains(where: { $0.address == selectedSenderAddress }) else { return }
        selectedSenderAddress = senderIdentities.first?.address
    }

    private func send() {
        isSending = true
        Task {
            let sent: Bool
            if let replyTarget {
                sent = await model.replyToMail(replyTarget, body: messageBody, attachmentURLs: attachmentURLs)
            } else {
                sent = await model.sendMail(
                    fromAddress: selectedIdentity?.address,
                    to: recipients,
                    subject: subject,
                    body: messageBody,
                    attachmentURLs: attachmentURLs
                )
            }
            isSending = false
            if sent { onSent() }
        }
    }
}

// MARK: - Attachment Chip

private struct AttachmentChip: View {
    let url: URL
    let onRemove: () -> Void

    @State private var isImage = false

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if isImage, let nsImage = NSImage(contentsOf: url) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: iconForExtension(url.pathExtension))
                            .font(.system(size: 20))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white)
                        .background(Color.black.opacity(0.5), in: Circle())
                }
                .buttonStyle(IslandPlainButtonStyle())
                .offset(x: 4, y: -4)
            }
            Text(url.lastPathComponent)
                .font(.system(size: 8))
                .fitsSingleLine()
                .foregroundStyle(.secondary)
        }
        .onAppear {
            isImage = ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif"].contains(url.pathExtension.lowercased())
        }
    }

    private func iconForExtension(_ ext: String) -> String {
        switch ext.lowercased() {
        case "pdf": return "doc.richtext"
        case "zip", "gz", "tar": return "archivebox"
        case "doc", "docx": return "doc.text"
        case "xls", "xlsx", "csv": return "tablecells"
        case "ppt", "pptx": return "presentation"
        default: return "document"
        }
    }
}
