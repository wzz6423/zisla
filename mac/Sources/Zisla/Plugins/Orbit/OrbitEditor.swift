import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct OrbitEditor: View {
    let chat: AgentChatSession
    let plugin: AgentChatPlugin
    let dismiss: () -> Void
    @State private var presets: [OrbitPreset] = []
    @State private var selection: OrbitPreset?
    @State private var name = ""
    @State private var bot = OrbitBot()
    @State private var input = ""
    @State private var next = Date.now.addingTimeInterval(3600)
    @State private var daily = false
    @State private var loading = false
    @State private var error = false
    @State private var source: String?

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(AppLocalization.text("取消"), action: dismiss)
                Spacer()
                Button(AppLocalization.text("打开文件夹"), systemImage: "folder", action: openFolder)
                Button(AppLocalization.text("刷新"), systemImage: "arrow.clockwise", action: reload)
                    .labelStyle(.iconOnly)
                Button(AppLocalization.text("保存"), action: save)
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(loading || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        input.count > CommandPaletteSession.maximumPromptLength || bot.instructions.utf8.count > 65536)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach([true, false], id: \.self) { official in
                        AppLocalizedText(official ? "官方助手" : "第三方助手").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 6)], alignment: .leading) {
                            ForEach(presets.filter { $0.official == official }) { preset in
                                Button {
                                    loading = true
                                    error = false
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
                    if error { AppLocalizedText("无法加载助手预设").foregroundStyle(.orange) }
                    if let source { Text(verbatim: source).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    Divider()
                    HStack {
                        TextField(AppLocalization.text("名称"), text: $name)
                        ForEach(OrbitBot.Avatar.allCases, id: \.self) { kind in
                            Button { bot.avatar = kind } label: {
                                OrbitAvatar(kind: kind).frame(width: 23, height: 23).padding(2)
                                    .overlay { if bot.avatar == kind { Circle().stroke(Color.accentColor) } }
                            }
                            .buttonStyle(.plain).accessibilityLabel(kind.rawValue)
                        }
                    }
                    AppLocalizedText("助手指令").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $bot.instructions).scrollContentBackground(.hidden)
                        .frame(minHeight: 92).padding(6)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    TextField(AppLocalization.text("定时任务"), text: $input, axis: .vertical).lineLimit(1...3)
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
                name = preset.name
                source = preset.url.isFileURL ? preset.url.lastPathComponent : preset.url.absoluteString
            } catch {
                guard !Task.isCancelled else { return }
                self.error = true
            }
            loading = false
            selection = nil
        }
    }

    private func reload() {
        error = false
        do {
            presets = try OrbitPreset.bundled()
            let folder = OrbitPreset.userFolder
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("third-party.json").path) {
                let existing = Set(presets.map(\.url))
                presets += try OrbitPreset.load(folder: folder, official: false).filter { !existing.contains($0.url) }
            }
        } catch { self.error = true }
    }

    private func openFolder() {
        do {
            let folder = OrbitPreset.userFolder
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let index = folder.appendingPathComponent("third-party.json")
            if !FileManager.default.fileExists(atPath: index.path) {
                try Data("[]\n".utf8).write(to: index, options: .withoutOverwriting)
            }
            NSWorkspace.shared.open(folder)
        } catch { self.error = true }
    }

    private func save() {
        let task = input.trimmingCharacters(in: .whitespacesAndNewlines)
        bot.routine = task.isEmpty ? nil : OrbitBot.Routine(input: task, next: next, daily: daily)
        plugin.configure(chat, name: name, bot: bot)
        dismiss()
    }
}
