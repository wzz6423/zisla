import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit

@testable import Zisla

@Suite(.serialized)
@MainActor
struct GlassChoiceTests {
    @Test
    func islandPickerSizesCompactlyWithoutExcessWhitespace() {
        let shortPicker = NSHostingView(rootView: IslandOutlinedPicker(
            selection: .constant(0),
            options: [0, 1],
            title: { $0 == 0 ? "拟物" : "扁平" },
            selectionID: "compact-short"
        ).environment(\.locale, Locale(identifier: "zh-Hans")))
        let longPicker = NSHostingView(rootView: IslandOutlinedPicker(
            selection: .constant(0),
            options: [0, 1],
            title: { $0 == 0 ? "磨砂玻璃" : "Liquid Glass" },
            selectionID: "compact-long"
        ).environment(\.locale, Locale(identifier: "zh-Hans")))

        // Short two-character options should stay snug rather than stretching to the old 220pt width.
        #expect(shortPicker.fittingSize.width > 70)
        #expect(shortPicker.fittingSize.width < 130)
        // Longer labels naturally claim more width than short ones without hardcoded widths.
        #expect(longPicker.fittingSize.width > shortPicker.fittingSize.width + 25)
        #expect(longPicker.fittingSize.width < 190)

        let keyboardPicker = NSHostingView(rootView: DraggableGlassSegmentedPicker(
            selection: .constant(0),
            options: [0, 1],
            title: { $0 == 0 ? "今日" : "累计" },
            selectionID: "compact-keyboard"
        ))
        #expect(keyboardPicker.fittingSize.width > 70)
        #expect(keyboardPicker.fittingSize.width < 135)

        // Inside a settings row whose description has `.layoutPriority(1)`, the intrinsic picker
        // must keep its full natural width instead of collapsing.
        let rowHost = NSHostingView(rootView: HStack(spacing: 10) {
            Text("A long settings description that competes with the trailing selector for horizontal space")
                .layoutPriority(1)
            Spacer(minLength: 8)
            IslandOutlinedPicker(
                selection: .constant(0),
                options: [0, 1],
                title: { $0 == 0 ? "磨砂玻璃" : "Liquid Glass" },
                selectionID: "row-intrinsic"
            )
        }
        .frame(width: 380)
        .environment(\.locale, Locale(identifier: "zh-Hans")))
        rowHost.layoutSubtreeIfNeeded()
        #expect(rowHost.fittingSize.width <= 380.5)
    }

    @Test
    func draggingAcrossSegmentsOnlyConfirmsAcceptedChanges() {
        var current = 0
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let selection = Binding(get: { current }, set: { if $0 != 2 { current = $0 } })
        for option in [0, 1, 1, 2, 1, 0, 0] {
            DraggableGlassSelector<Int, Text>.commit(option, to: selection) { feedback.append(.alignment) }
        }
        #expect(current == 0)
        #expect(feedback == [.alignment, .alignment])
    }

    @Test(arguments: [false, true])
    func checkboxKeepsItsRoleValueAndDisabledState(iconOnly: Bool) async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        let state = Selection()
        let host = NSHostingView(rootView: Controls(selection: state, iconOnly: iconOnly))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 260, height: 120),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }

        await settle(host)
        let enabled = try #require(control("Enabled", in: host))
        let disabled = try #require(control("Disabled", in: host))
        #expect(value(enabled, "accessibilityRole") as? String == "AXCheckBox")
        #expect(value(enabled, "accessibilityValue") as? Int == 0)
        #expect(value(disabled, "isAccessibilityEnabled") as? Bool == false)

        let action = NSSelectorFromString("accessibilityPerformPress")
        try #require(enabled.responds(to: action))
        press(enabled, action: action)
        await settle(host)
        #expect(state.enabled)
        #expect(value(try #require(control("Enabled", in: host)), "accessibilityValue") as? Int == 1)
        press(disabled, action: action)
        await settle(host)
        #expect(!state.disabled)
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func pickerButtonsKeepSelectionAndIgnoreDisabledActions(direction: LayoutDirection) async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        let state = Selection()
        let host = NSHostingView(rootView: PickerControls(selection: state, direction: direction))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 260, height: 120),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)

        let action = NSSelectorFromString("accessibilityPerformPress")
        let second = try #require(control("Second", in: host))
        press(second, action: action)
        await settle(host)
        #expect(state.option == 1)
        #expect(value(try #require(control("Disabled second", in: host)), "isAccessibilityEnabled") as? Bool == false)
        press(try #require(control("Disabled second", in: host)), action: action)
        await settle(host)
        #expect(state.disabledOption == 0)
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test(arguments: [false, true])
    func powerSwitchOnlyConfirmsSuccessfulChanges(reduceMotion: Bool) async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        var attempts = 0
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = NSHostingView(rootView: MechanicalPowerSwitch(title: "Power", isOn: false, isEnabled: true) {
            attempts += 1
            return attempts == 2
        }
        .environment(\.islandHaptic) { feedback.append($0) }
        .environment(\._accessibilityReduceMotion, reduceMotion))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 240, height: 60),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)
        let button = try #require(control("Power", in: host))
        let action = NSSelectorFromString("accessibilityPerformPress")
        press(button, action: action)
        await settle(host)
        #expect(attempts == 1 && feedback.isEmpty)
        press(button, action: action)
        await settle(host)
        #expect(attempts == 2 && feedback == [.levelChange])
        #expect(!panel.isVisible)
    }

    @Test(arguments: [IslandVisualStyle.transparent, .frosted])
    func islandPickerFollowsVisualStyleBetweenLiquidGlassAndFrosted(style: IslandVisualStyle) async {
        let host = NSHostingView(rootView: IslandOutlinedPicker(
            selection: .constant(0),
            options: [0, 1],
            title: { $0 == 0 ? "磨砂玻璃" : "Liquid Glass" },
            selectionID: "visual-style-regression"
        )
        .environment(\.islandVisualStyle, style)
        .environment(\._accessibilityReduceTransparency, false))
        let panel = NSPanel(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 260, height: 80),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }

        await settle(host)
        host.displayIfNeeded()
        if #available(macOS 26.0, *) {
            func hasLayerClass(_ substring: String, in view: NSView) -> Bool {
                var stack = view.layer.map { [$0] } ?? []
                while let layer = stack.popLast() {
                    if NSStringFromClass(type(of: layer)).contains(substring) { return true }
                    if let sublayers = layer.sublayers { stack.append(contentsOf: sublayers) }
                }
                return view.subviews.contains { hasLayerClass(substring, in: $0) }
            }
            let hasNativeGlass = hasLayerClass("CASDFLayer", in: host)
            #expect(hasNativeGlass == (style == .transparent),
                    "Frosted mode must not keep native Liquid Glass layers on selectors")
        }
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test
    func glassTextFieldKeepsNativeEditingAndDisabledState() async throws {
        let state = Selection()
        let host = NSHostingView(rootView: FieldControls(selection: state))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 260, height: 120),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)

        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let editable = try #require(fields(host).first { $0.placeholderString == "Editable" })
        let disabled = try #require(fields(host).first { $0.placeholderString == "Disabled" })
        #expect(editable.isEditable && editable.isEnabled)
        #expect(!disabled.isEnabled)
        editable.stringValue = "Retained text"
        editable.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: editable))
        await settle(host)
        #expect(state.text == "Retained text")
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    private func press(_ object: NSObject, action: Selector) {
        object.performSelector(onMainThread: action, with: nil, waitUntilDone: true)
    }

    private func settle(_ host: NSView) async {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }

    private func control(_ label: String, in object: NSObject) -> NSObject? {
        if value(object, "accessibilityLabel") as? String == label { return object }
        return (value(object, "accessibilityChildren") as? [NSObject] ?? [])
            .lazy.compactMap { control(label, in: $0) }.first
    }

    private func value(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    private final class Selection: ObservableObject {
        @Published var enabled = false
        @Published var disabled = false
        @Published var option = 0
        @Published var disabledOption = 0
        @Published var text = ""
    }

    private struct Controls: View {
        @ObservedObject var selection: Selection
        let iconOnly: Bool

        var body: some View {
            VStack {
                Toggle("Enabled", isOn: $selection.enabled)
                    .toggleStyle(GlassCheckboxStyle(iconOnly: iconOnly))
                Toggle("Disabled", isOn: $selection.disabled)
                    .toggleStyle(GlassCheckboxStyle(iconOnly: iconOnly))
                    .disabled(true)
            }
        }
    }

    private struct PickerControls: View {
        @ObservedObject var selection: Selection
        let direction: LayoutDirection

        var body: some View {
            VStack {
                IslandOutlinedPicker(
                    selection: $selection.option, options: [0, 1],
                    title: { $0 == 0 ? "First" : "Second" }, selectionID: "enabled-picker"
                )
                IslandOutlinedPicker(
                    selection: $selection.disabledOption, options: [0, 1],
                    title: { $0 == 0 ? "Disabled first" : "Disabled second" }, selectionID: "disabled-picker"
                )
                .disabled(true)
            }
            .environment(\.layoutDirection, direction)
            .environment(\._accessibilityReduceMotion, true)
        }
    }

    private struct FieldControls: View {
        @ObservedObject var selection: Selection

        var body: some View {
            VStack {
                TextField("Editable", text: $selection.text)
                TextField("Disabled", text: .constant(""))
                    .disabled(true)
            }
            .textFieldStyle(SettingsGlassTextFieldStyle())
        }
    }
}
