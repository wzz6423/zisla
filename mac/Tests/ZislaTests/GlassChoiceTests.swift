import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@Suite(.serialized)
@MainActor
struct GlassChoiceTests {
    @Test(arguments: AppLanguage.allCases)
    func mediaProgressSliderAccessibilityIsLocalized(language: AppLanguage) throws {
        let tableURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: tableURL) as? [String: String])
        let tableValue = try #require(table["媒体播放进度"])
        let translation = AppLocalization.string("媒体播放进度", language: language)
        #expect(translation == tableValue)
        #expect(!translation.isEmpty)
        if language != .simplifiedChinese { #expect(translation != "媒体播放进度") }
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

        let nativeControls = descendants(of: host).compactMap { $0 as? NSSegmentedControl }
        let enabled = try #require(nativeControls.first { $0.accessibilityIdentifier() == "enabled-picker" })
        let disabled = try #require(nativeControls.first { $0.accessibilityIdentifier() == "disabled-picker" })
        #expect(enabled.label(forSegment: 1) == "Second")
        #expect(enabled.userInterfaceLayoutDirection == (direction == .rightToLeft ? .rightToLeft : .leftToRight))
        enabled.selectedSegment = 1
        enabled.sendAction(enabled.action, to: enabled.target)
        await settle(host)
        #expect(state.option == 1)
        #expect(!disabled.isEnabled)
        disabled.selectedSegment = 1
        disabled.sendAction(disabled.action, to: disabled.target)
        await settle(host)
        #expect(state.disabledOption == 0)
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test
    func clipboardFilterKeepsSelectionAndFilterHelp() async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        var selection = ClipboardFilter.all
        let host = NSHostingView(rootView: ClipboardFilterSegmentedControl(
            selection: Binding(get: { selection }, set: { selection = $0 })
        ).frame(width: 300))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 300, height: 28),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)
        let native = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        for (index, filter) in ClipboardFilter.allCases.enumerated() {
            #expect(native.toolTip(forSegment: index) == AppLocalization.text("只看%@", AppLocalization.text(filter.title)))
            #expect(native.image(forSegment: index) != nil)
            native.selectedSegment = index
            native.sendAction(native.action, to: native.target)
            await settle(host)
            #expect(selection == filter)
        }
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test
    func islandPickerUsesNativeSegmentedControl() async throws {
        let host = NSHostingView(rootView: IslandOutlinedPicker(
            selection: .constant(0), options: [0, 1], title: { String($0) },
            selectionID: "native-glass-picker", width: 240
        ))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 240, height: 34),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        defer { panel.contentView = nil; panel.close() }
        await settle(host)
        let control = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        #expect(control.segmentCount == 2)
        #expect(control.trackingMode == .selectOne)
        #expect(control.accessibilityIdentifier() == "native-glass-picker")
        if #available(macOS 26, *) { #expect(control.borderShape == .capsule) }
        #if compiler(>=6.4)
            if #available(macOS 27, *) { #expect(control.role == .valueSelection) }
        #endif
        #expect(!panel.isKeyWindow)
    }

    @Test
    func updatingNativePickerClearsRemovedSegmentImages() async throws {
        let host = NSHostingView(rootView: IslandOutlinedPicker(
            selection: .constant(0), options: [0, 1], title: { String($0) },
            selectionID: "symbol-picker", symbol: { $0 == 0 ? "star.fill" : "circle" }
        ))
        await settle(host)
        let native = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        #expect(native.image(forSegment: 0) != nil)

        host.rootView = IslandOutlinedPicker(
            selection: .constant(0), options: [0, 1], title: { String($0) },
            selectionID: "symbol-picker", symbol: nil
        )
        await settle(host)
        #expect(native.image(forSegment: 0) == nil)
        #expect(native.image(forSegment: 1) == nil)
    }

    @Test
    func emptyNativePickerHasNoSelectionAndIgnoresActions() async throws {
        var selected = 2
        let host = NSHostingView(rootView: IslandOutlinedPicker(
            selection: Binding(get: { selected }, set: { selected = $0 }), options: [],
            title: { String($0) }, selectionID: "empty-native-picker"
        ))
        await settle(host)
        let native = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        #expect(native.segmentCount == 0)
        #expect(native.selectedSegment == -1)
        native.sendAction(native.action, to: native.target)
        #expect(selected == 2)
    }

    @Test
    func selectingTheCurrentSegmentDoesNotWriteTheBinding() async throws {
        var selections = [Int]()
        let host = NSHostingView(rootView: IslandOutlinedPicker(
            selection: Binding(get: { selections.last ?? 0 }, set: { selections.append($0) }),
            options: [0, 1], title: { String($0) }, selectionID: "native-picker"
        ))
        await settle(host)
        let native = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        native.sendAction(native.action, to: native.target)
        #expect(selections.isEmpty)

        native.selectedSegment = 1
        native.sendAction(native.action, to: native.target)
        #expect(selections == [1])
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], [false, true])
    func nativePickerSelectionAndInvalidActionsKeepLayout(direction: LayoutDirection, disabled: Bool) async throws {
        let state = Selection()
        state.option = 1
        let host = NSHostingView(rootView: AnyView(IslandOutlinedPicker(
            selection: Binding(get: { state.option }, set: { state.option = $0 }), options: [0, 1, 2],
            title: { String($0) }, selectionID: "drag-picker", width: 240
        )
        .environment(\.layoutDirection, direction)
        .disabled(disabled)
        .transaction { $0.disablesAnimations = true }
        .padding(20)))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 280, height: 74),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        defer { panel.contentView = nil; panel.close() }
        await settle(host)
        let restingSize = host.fittingSize
        let native = try #require(descendants(of: host).compactMap { $0 as? NSSegmentedControl }.first)
        for index in [2, -1, 0] {
            native.selectedSegment = index
            let previous = state.option
            native.sendAction(native.action, to: native.target)
            await settle(host)
            #expect(host.fittingSize == restingSize, "Native glass selection must not reflow neighboring controls")
            #expect(state.option == (disabled || index < 0 ? previous : index))
        }
        #expect(panel.alphaValue == 0 && !panel.isKeyWindow)
    }

    @Test(arguments: [false, true], [false, true])
    func mixerUsesNativeSliderWithStableLayout(disabled: Bool, reduceMotion: Bool) async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        var level = 0.5
        let host = NSHostingView(rootView: MechanicalFaderSlider(
            title: "Volume", value: level, isEnabled: !disabled, accentColor: .cyan, onChange: { level = $0 }
        )
        .frame(width: 240)
        .environment(\._accessibilityReduceMotion, reduceMotion)
        .transaction { $0.disablesAnimations = true }
        .padding(20))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 280, height: 62),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        defer { panel.contentView = nil; panel.close() }
        await settle(host)
        let restingSize = host.fittingSize
        let slider = try #require(control("Volume", in: host))
        #expect(value(slider, "accessibilityRole") as? String == "AXSlider")
        #expect(value(slider, "isAccessibilityEnabled") as? Bool == !disabled)
        let increment = NSSelectorFromString("accessibilityPerformIncrement")
        try #require(slider.responds(to: increment))
        press(slider, action: increment)
        await settle(host)
        #expect(host.fittingSize == restingSize)
        #expect(disabled ? level == 0.5 : level > 0.5)
        #expect(panel.alphaValue == 0 && !panel.isKeyWindow)
    }

    @Test(arguments: [0.5, 0, .infinity])
    func mediaSliderAccessibilitySeeksWithinTheTrackDuration(duration: Double) async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        let state = MediaScrubState()
        let track = MediaScrubTrack(NowPlayingSnapshot(
            title: "Preview", artist: "", album: nil, artworkData: nil,
            duration: duration, elapsedTime: 0.499, isPlaying: false
        ))
        state.trackDidChange(to: track)
        var seeks = [Double]()
        let host = NSHostingView(rootView: MediaScrubSlider(
            state: state, elapsed: 0.499, duration: duration, track: track, seek: { seeks.append($0) }
        ).frame(width: 240))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 240, height: 34),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)

        let slider = try #require(control(AppLocalization.text("媒体播放进度"), in: host))
        #expect(value(slider, "accessibilityRole") as? String == "AXSlider")
        let isSeekable = duration == 0.5
        #expect(value(slider, "isAccessibilityEnabled") as? Bool == isSeekable)
        let increment = NSSelectorFromString("accessibilityPerformIncrement")
        try #require(slider.responds(to: increment))
        press(slider, action: increment)
        await settle(host)
        if isSeekable {
            #expect(seeks == [duration])
        } else {
            #expect(seeks.isEmpty)
        }
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test
    func mediaSliderClearsScrubStateOnDisappearAndClampsInvalidElapsed() async throws {
        let release = EnhancedAccessibilityTestScope.acquire()
        defer { release() }
        let state = MediaScrubState()
        let track = MediaScrubTrack(NowPlayingSnapshot(
            title: "Preview", artist: "", album: nil, artworkData: nil,
            duration: 100, elapsedTime: nil, isPlaying: false
        ))
        state.trackDidChange(to: track)
        var seeks = [Double]()
        let host = NSHostingView(rootView: AnyView(MediaScrubSlider(
            state: state, elapsed: .nan, duration: 100, track: track, seek: { seeks.append($0) }
        ).frame(width: 240)))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 240, height: 34),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)

        let slider = try #require(control(AppLocalization.text("媒体播放进度"), in: host))
        #expect(value(slider, "accessibilityValue") as? Double == 0)

        state.begin(for: track)
        state.update(time: 42, for: track)
        #expect(state.time == 42)
        host.rootView = AnyView(EmptyView())
        await settle(host)
        #expect(state.time == nil)
        #expect(seeks.isEmpty)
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

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants)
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
