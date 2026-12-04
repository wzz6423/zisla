import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct ApplicationLockSettingsView: View {
    @ObservedObject var store: ApplicationLockStore
    @ObservedObject var authentication: DeviceAuthenticationLock
    let controller: ApplicationLockController
    let onEnrollFace: () -> Void
    @ObservedObject var enrollment: DeviceAuthenticationLock
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                AppLocalizedText("应用锁").font(.headline)
                Spacer()
                Menu(AppLocalization.string("添加应用", locale: locale)) {
                    ForEach(runningApplications) { application in
                        Button(application.name) {
                            addApplications([application.url])
                        }
                    }
                    if !runningApplications.isEmpty { Divider() }
                    Button(AppLocalization.string("选择应用", locale: locale), action: addApplication)
                }
                .disabled(!store.canEdit)
            }
            AppLocalizedText("切换到受保护应用时先验证身份。Zisla 退出后，应用锁停止。")
                .font(.caption)
                .foregroundStyle(.secondary)
            AppLocalizedText("系统验证支持 Mac 登录密码、Touch ID 或 Apple Watch，以 macOS 提供的方式为准。")
                .font(.caption)
                .foregroundStyle(.secondary)
            if store.applications.isEmpty {
                AppLocalizedText("尚未添加应用")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.applications) { application in
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: application.url.path))
                        .resizable().frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(application.name)
                        Text(application.url.path).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    Picker(AppLocalization.string("验证方式", locale: locale), selection: Binding(
                        get: { application.method },
                        set: { controller.change(application, method: $0) }
                    )) {
                        ForEach(ApplicationLockMethod.allCases) { method in
                            AppLocalizedText(method.title).tag(method)
                                .disabled(method == .touchID && !authentication.isTouchIDAvailable
                                    || method == .face && !enrollment.isFaceEnrolled)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    Button(AppLocalization.string("取消加锁", locale: locale)) { controller.remove(application) }
                }
                Divider()
            }
            HStack {
                AppLocalizedText("人脸识别")
                Spacer()
                Button(AppLocalization.string("登记本机人脸", locale: locale), action: onEnrollFace)
                if enrollment.isFaceEnrolled {
                    Button(AppLocalization.string("删除本机人脸", locale: locale), action: enrollment.deleteFace)
                }
            }
            .disabled(authentication.isBusy || enrollment.isBusy)
            if let error = store.error {
                AppLocalizedText(error).foregroundStyle(.secondary)
            }
            if case let .failed(message) = authentication.status {
                AppLocalizedText(message).foregroundStyle(.secondary)
            }
            if case let .failed(message) = enrollment.status {
                AppLocalizedText(message).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.3), in: .rect(cornerRadius: 12))
    }

    private var runningApplications: [LockedApplication] {
        NSWorkspace.shared.runningApplications.compactMap { application in
            guard application.activationPolicy == .regular, let url = application.bundleURL,
                  let identifier = application.bundleIdentifier,
                  ApplicationLockStore.isAllowed(bundleIdentifier: identifier, url: url,
                                                 ownBundleIdentifier: Bundle.main.bundleIdentifier ?? "dev.wzz.zisla") else { return nil }
            return LockedApplication(bundleIdentifier: identifier, url: url,
                                     name: application.localizedName ?? url.deletingPathExtension().lastPathComponent, method: .system)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func addApplications(_ urls: [URL]) {
        for url in urls { store.add(url) }
        controller.checkFrontmost()
    }

    private func addApplication() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = AppLocalization.string("添加应用", locale: locale)
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK else { return }
        addApplications(panel.urls)
    }
}
