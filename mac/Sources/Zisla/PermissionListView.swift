import SwiftUI
import ZislaCore
import ZislaKit

struct PermissionListView: View {
    let performAction: (OnboardingPermissionItem) -> Void
    @ObservedObject var coordinator: OnboardingPermissionCoordinator
    var settingsOpenFailure: OnboardingPermissionID?
    @Environment(\.locale) private var locale
    @State private var grantedOrder: [OnboardingPermissionID] = []
    @State private var observedGranted: Set<OnboardingPermissionID> = []
    @State private var hasReconciledGrantedOrder = false

    var visiblePermissions: [OnboardingPermissionItem] {
        Self.orderedPermissions(coordinator.permissions, grantedOrder: grantedOrder)
    }

    static func orderedPermissions(
        _ permissions: [OnboardingPermissionItem],
        grantedOrder: [OnboardingPermissionID]
    ) -> [OnboardingPermissionItem] {
        let pending = permissions.filter { $0.status != .granted }
        let granted = permissions.filter { $0.status == .granted }
        let byID = Dictionary(uniqueKeysWithValues: granted.map { ($0.id, $0) })
        let orderedGranted = grantedOrder.compactMap { byID[$0] }
        let missingGranted = granted.filter { !grantedOrder.contains($0.id) }
        return pending + orderedGranted + missingGranted
    }

    private func reconcileGrantedOrder() {
        let current = Set(coordinator.permissions.filter { $0.status == .granted }.map(\.id))
        grantedOrder.removeAll { !current.contains($0) }
        if !hasReconciledGrantedOrder {
            grantedOrder = coordinator.permissions.filter { current.contains($0.id) }.map(\.id)
            hasReconciledGrantedOrder = true
        } else {
            for id in coordinator.permissions.map(\.id)
                where current.contains(id) && !observedGranted.contains(id) && !grantedOrder.contains(id) {
                grantedOrder.append(id)
            }
        }
        observedGranted = current
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(visiblePermissions) { item in
                VStack(alignment: .leading, spacing: 10) {
                    if item.status == .granted {
                        HStack(alignment: .center, spacing: 16) {
                            permissionDescription(item)
                            Spacer(minLength: 8)
                            status(item)
                        }
                        .settingsScrollTopRecede()
                    } else {
                        permissionDescription(item)
                            .settingsScrollTopRecede()
                        HStack {
                            status(item)
                            Spacer()
                            action(item)
                        }
                    }
                    if settingsOpenFailure == item.id {
                        AppLocalizedText("无法打开系统设置，请手动打开。")
                            .font(.callout)
                            .foregroundStyle(Color.zislaWarning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 12))
                .settingsSearchAnchor(.row(AppLocalization.string(item.titleKey, locale: locale)))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("permission-card-\(item.id.rawValue)")
            }
        }
        .onAppear { reconcileGrantedOrder() }
        .onChange(of: coordinator.permissions) { _, _ in reconcileGrantedOrder() }
    }

    private func permissionDescription(_ item: OnboardingPermissionItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText(item.titleKey)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            AppLocalizedText(item.bodyKey)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func status(_ item: OnboardingPermissionItem) -> some View {
        HStack(spacing: 6) {
            if item.status == .requesting {
                ProgressView().controlSize(.small)
                    .accessibilityHidden(true)
            } else if item.status == .granted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.zislaSuccess)
                    .accessibilityHidden(true)
            }
            AppLocalizedText(item.status.localizationKey)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("permission-status-\(item.id.rawValue)")
    }

    @ViewBuilder
    private func action(_ item: OnboardingPermissionItem) -> some View {
        if item.status != .granted {
            Button(AppLocalization.string(item.actionKey, locale: locale)) {
                performAction(item)
            }
            .buttonStyle(SettingsTintedButtonStyle())
            .disabled(coordinator.requesting != nil)
            .accessibilityIdentifier("permission-\(item.id.rawValue)")
            .accessibilityLabel(Text(
                AppLocalization.string(item.actionKey, locale: locale) + " · " +
                    AppLocalization.string(item.titleKey, locale: locale)
            ))
        }
    }
}
