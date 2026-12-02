import SwiftUI
import ZislaCore
import ZislaKit

struct ShelfDropPresetBar: View {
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
        .frame(height: 30)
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
        .help(AppLocalization.text("拖入文件以运行“%@”", preset.name) + "\n" + preset.destination.displayPath)
        .accessibilityIdentifier("shelf.dropPreset.\(preset.id)")
    }

    @ViewBuilder
    private var target: some View {
        if canApplyToSelection {
            Button(action: action) { label }
                .buttonStyle(.plain)
                .disabled(busy)
        } else {
            label.opacity(busy ? 0.5 : 1)
        }
    }

    private var label: some View {
        Label {
            Text(verbatim: preset.name).lineLimit(1)
        } icon: {
            Image(systemName: preset.action.symbol)
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 8)
        .frame(minWidth: 85, maxWidth: 150, minHeight: 25)
        .background(targeted && !busy ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.09),
                    in: RoundedRectangle(cornerRadius: 6))
        .contentShape(RoundedRectangle(cornerRadius: 6))
    }
}
