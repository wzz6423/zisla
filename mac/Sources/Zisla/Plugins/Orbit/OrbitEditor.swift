import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct OrbitEditor: View {
    let chat: AgentChatSession
    let plugin: AgentChatPlugin
    var presentDialog: ((AgentChatDialogRequest) -> Void)? = nil
    let dismiss: () -> Void
    @State private var presets: [OrbitPreset] = []
    @State private var selection: OrbitPreset?
    @State private var name = ""
    @State private var bot = OrbitBot()
    @State private var avatarData: Data?
    @State private var input = ""
    @State private var next = Date.now.addingTimeInterval(3600)
    @State private var daily = false
    @State private var loading = false
    @State private var errorKey: String?
    @State private var source: String?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasDuplicateName: Bool {
        !trimmedName.isEmpty && plugin.hasBot(named: trimmedName, excluding: chat)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(AppLocalization.text("取消")) {
                    plugin.cancelNewBot(chat)
                    dismiss()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                Spacer()
                Button(action: reload) {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .help(AppLocalization.text("刷新"))
                .accessibilityLabel(AppLocalization.text("刷新"))
                Button(AppLocalization.text("保存"), action: save)
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(loading || trimmedName.isEmpty || hasDuplicateName ||
                        input.count > CommandPaletteSession.maximumPromptLength ||
                        bot.instructions.utf8.count > 65536 || (bot.memory?.utf8.count ?? 0) > 65536)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach([true, false], id: \.self) { official in
                        AppLocalizedText(official ? "官方助手" : "第三方助手").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 6)], alignment: .leading) {
                            ForEach(presets.filter { $0.official == official }) { preset in
                                Button {
                                    loading = true
                                    errorKey = nil
                                    selection = preset
                                } label: {
                                    HStack(spacing: 5) {
                                        OrbitAvatar(kind: preset.avatar).frame(width: 24, height: 24)
                                        Text(verbatim: preset.name).lineLimit(1)
                                        if !preset.url.isFileURL { Image(systemName: "arrow.up.right") }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(5)
                                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain).help(preset.name + "\n" + preset.url.absoluteString)
                            }
                        }
                    }
                    if loading { ProgressView().controlSize(.small) }
                    if let errorKey { AppLocalizedText(errorKey).foregroundStyle(.orange) }
                    if let source { Text(verbatim: source).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    Divider()
                    HStack(spacing: 6) {
                        TextField(AppLocalization.text("名称"), text: $name)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background { ControlGlassBackground(cornerRadius: 8) }
                        Button(action: chooseAvatar) {
                            Group {
                                if let avatarData {
                                    OrbitAvatar(kind: bot.avatar, data: avatarData)
                                } else {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 13))
                                }
                            }
                            .frame(width: 23, height: 23)
                            .padding(2)
                            .background { ControlGlassBackground(isCapsule: true) }
                            .overlay { if avatarData != nil { Circle().stroke(Color.accentColor, lineWidth: 1.5) } }
                        }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("选择头像图片"))
                        .accessibilityLabel(AppLocalization.text("选择头像图片"))
                        .onDrop(of: [.fileURL], isTargeted: nil, perform: handleAvatarDrop)
                        ForEach(OrbitBot.Avatar.allCases, id: \.self) { kind in
                            Button {
                                bot.avatar = kind
                                avatarData = nil
                            } label: {
                                OrbitAvatar(kind: kind).frame(width: 23, height: 23).padding(2)
                                    .overlay { if avatarData == nil && bot.avatar == kind { Circle().stroke(Color.accentColor, lineWidth: 1.5) } }
                            }
                            .buttonStyle(.plain).accessibilityLabel(kind.rawValue)
                        }
                    }
                    if hasDuplicateName {
                        AppLocalizedText("Bot 名称已存在")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 8) {
                        AppLocalizedText("所属分组").font(.caption).foregroundStyle(.secondary)
                        Menu {
                            Button {
                                bot.group = nil
                            } label: {
                                Label(AppLocalization.text("未分组"), systemImage: bot.group == nil ? "checkmark" : "circle")
                            }
                            if !plugin.botGroups.isEmpty { Divider() }
                            ForEach(plugin.botGroups, id: \.self) { group in
                                Button {
                                    bot.group = group
                                } label: {
                                    Label(group, systemImage: bot.group == group ? "checkmark" : "folder")
                                }
                            }
                            Divider()
                            Button(AppLocalization.text("新建分组…")) {
                                presentDialog?(AgentChatDialogRequest(kind: .groupName(
                                    titleKey: "新建分组",
                                    initial: "",
                                    existingGroups: plugin.botGroups,
                                    excluding: nil
                                ) { created in
                                    bot.group = created
                                }))
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: bot.group ?? AppLocalization.text("未分组"))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background { ControlGlassBackground(cornerRadius: 8) }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    AppLocalizedText("助手指令").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $bot.instructions).scrollContentBackground(.hidden)
                        .frame(minHeight: 88).padding(8)
                        .background { ControlGlassBackground(cornerRadius: 8) }
                    AppLocalizedText("长期记忆").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: Binding(
                        get: { bot.memory ?? "" },
                        set: { bot.memory = $0.isEmpty ? nil : $0 }
                    ))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 72).padding(8)
                    .background { ControlGlassBackground(cornerRadius: 8) }
                    TextField(AppLocalization.text("定时任务"), text: $input, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...3)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background { ControlGlassBackground(cornerRadius: 8) }
                    if !input.isEmpty {
                        HStack {
                            DatePicker("", selection: $next).labelsHidden()
                            Toggle(AppLocalization.text("每天"), isOn: $daily)
                        }
                        if input.count > CommandPaletteSession.maximumPromptLength {
                            AppLocalizedFormatText("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength)
                        }
                    }
                }
                .padding(.trailing, 7)
            }
            .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
        }
        .padding(12)
        .onAppear {
            name = chat.name
            bot = chat.bot ?? OrbitBot()
            avatarData = bot.avatarData
            if let routine = bot.routine {
                input = routine.input
                next = routine.next
                daily = routine.daily
            }
            reload()
        }
        .task(id: selection?.id) {
            guard let preset = selection else { return }
            do {
                let text = try await preset.instructions()
                try Task.checkCancellation()
                bot.instructions = text
                bot.avatar = preset.avatar
                avatarData = nil
                name = preset.name
                source = preset.url.isFileURL ? preset.url.lastPathComponent : preset.url.absoluteString
            } catch {
                guard !Task.isCancelled else { return }
                errorKey = "无法加载助手预设"
            }
            loading = false
            selection = nil
        }
    }

    private func reload() {
        errorKey = nil
        do {
            presets = try OrbitPreset.bundled()
            let folder = OrbitPreset.userFolder
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("third-party.json").path) {
                let existing = Set(presets.map(\.url))
                presets += try OrbitPreset.load(folder: folder, official: false).filter { !existing.contains($0.url) }
            }
        } catch {
            errorKey = "无法加载助手预设"
        }
    }

    private func chooseAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .gif]
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadAvatar(from: url)
    }

    private func handleAvatarDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let url else { return }
            Task { @MainActor in
                loadAvatar(from: url)
            }
        }
        return true
    }

    private func loadAvatar(from url: URL) {
        do {
            avatarData = try OrbitBot.readAvatar(url)
            errorKey = nil
        } catch {
            errorKey = "图片无效"
        }
    }

    private func save() {
        let task = input.trimmingCharacters(in: .whitespacesAndNewlines)
        bot.routine = task.isEmpty ? nil : OrbitBot.Routine(input: task, next: next, daily: daily)
        bot.avatarData = avatarData
        if plugin.configure(chat, name: name, bot: bot) {
            dismiss()
        } else {
            errorKey = plugin.hasBot(named: name, excluding: chat) ? "Bot 名称已存在" : "无法保存 Bot"
        }
    }
}
