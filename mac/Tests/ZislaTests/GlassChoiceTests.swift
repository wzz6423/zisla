import AppKit
import SwiftUI
import Testing

@testable import Zisla

@Suite(.serialized)
@MainActor
struct GlassChoiceTests {
    @Test
    func islandPickerMapsDragLocationsInBothDirections() {
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 0, totalWidth: 240, optionCount: 3) == 0)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 119, totalWidth: 240, optionCount: 3) == 1)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 240, totalWidth: 240, optionCount: 3) == 2)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: -20, totalWidth: 240, optionCount: 3) == 0)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 260, totalWidth: 240, optionCount: 3) == 2)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(
            forLocationX: 0,
            totalWidth: 240,
            optionCount: 3,
            layoutDirection: .rightToLeft
        ) == 2)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(
            forLocationX: 240,
            totalWidth: 240,
            optionCount: 3,
            layoutDirection: .rightToLeft
        ) == 0)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 10, totalWidth: 0, optionCount: 3) == nil)
        #expect(IslandOutlinedPicker<Int>.segmentIndex(forLocationX: 10, totalWidth: 240, optionCount: 0) == nil)
        #expect(IslandOutlinedPicker<Int>.dragOffset(
            forLocationX: 0, totalWidth: 234, segmentWidth: 76, layoutDirection: .leftToRight
        ) == 0)
        #expect(IslandOutlinedPicker<Int>.dragOffset(
            forLocationX: 234, totalWidth: 234, segmentWidth: 76, layoutDirection: .leftToRight
        ) == 158)
        #expect(IslandOutlinedPicker<Int>.dragOffset(
            forLocationX: 0, totalWidth: 234, segmentWidth: 76, layoutDirection: .rightToLeft
        ) == 158)
        #expect(IslandOutlinedPicker<Int>.dragOffset(
            forLocationX: 234, totalWidth: 234, segmentWidth: 76, layoutDirection: .rightToLeft
        ) == 0)
    }

    @Test
    func draggingAcrossSegmentsOnlyConfirmsAcceptedChanges() {
        var current = 0
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let selection = Binding(get: { current }, set: { if $0 != 2 { current = $0 } })
        for option in [0, 1, 1, 2, 1, 0, 0] {
            IslandOutlinedPicker<Int>.selectDraggedOption(option, selection: selection) { feedback.append($0) }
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
                    title: { $0 == 0 ? "First" : "Second" }, selectionID: "enabled-picker", width: 240
                )
                IslandOutlinedPicker(
                    selection: $selection.disabledOption, options: [0, 1],
                    title: { $0 == 0 ? "Disabled first" : "Disabled second" }, selectionID: "disabled-picker", width: 240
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
