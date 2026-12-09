import SwiftUI
import ZislaCore
import ZislaKit

struct ShelfDropPresetBar: View {
    nonisolated static let height: CGFloat = 30
    nonisolated static let chipHeight: CGFloat = 21
    nonisolated static let chipCornerRadius: CGFloat = IslandSurfaceGeometry.moduleInnerCornerRadius

    let presets: [ShelfDropPreset]
    @ObservedObject var contextActions: ShelfContextActions
    var applyToSelection: ((ShelfDropPreset.ID) -> Void)?
    let onDrop: (ShelfDropPreset.ID, [FileShelfDropItem]) -> Bool

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(presets) { preset in
                    ShelfDropPresetTarget(preset: preset, busy: contextActions.isProcessing, action: {
                        applyToSelection?(preset.id)
                    }, canApplyToSelection: applyToSelection != nil, onDrop: { onDrop(preset.id, $0) })
                }
            }
            .padding(.horizontal, 8)
        }
        .scrollIndicators(.never)
        .frame(height: Self.height)
    }
}

private struct ShelfDropPresetTarget: View {
    let preset: ShelfDropPreset
    let busy: Bool
    let action: () -> Void
    let canApplyToSelection: Bool
    let onDrop: ([FileShelfDropItem]) -> Bool
    @State private var targeted = false

    var body: some View {
        Group {
            if busy {
                target
            } else {
                ShelfDropTarget(isTargeted: $targeted, draggedTypes: TransferPasteboard.shelfFileDropTypes, onDrop: { pasteboard, _ in
                    onDrop(TransferPasteboard.readShelfDropItems(from: pasteboard, includeMissingFiles: true))
                }, content: target)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .help(AppLocalization.text("拖入文件以运行“%@”", preset.name) + "\n"
            + (preset.destination?.displayPath ?? AppLocalization.text(preset.action.title)))
        .accessibilityIdentifier("shelf.dropPreset.\(preset.id)")
    }

    @ViewBuilder
    private var target: some View {
        if canApplyToSelection {
            Button(action: action) { label }
                .buttonStyle(IslandPlainButtonStyle())
                .disabled(busy)
        } else {
            label.opacity(busy ? 0.5 : 1)
        }
    }

    private var label: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfDropPresetBar.chipCornerRadius, style: .continuous)
        return Label {
            Text(verbatim: preset.name).lineLimit(1)
        } icon: {
            Image(systemName: preset.action.symbol)
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 8)
        .frame(height: ShelfDropPresetBar.chipHeight)
        .background {
            if canApplyToSelection {
                IslandButtonSurface(shape: shape, fill: targeted && !busy ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.09))
            } else {
                shape.fill(targeted && !busy ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.09))
            }
        }
        .contentShape(shape)
    }
}
