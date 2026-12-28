import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

private extension VoiceInputModifier {
    var settingsDisplayName: String {
        switch self {
        case .leftControl: "L⌃"
        case .rightControl: "R⌃"
        case .leftOption: "L⌥"
        case .rightOption: "R⌥"
        case .leftCommand: "L⌘"
        case .rightCommand: "R⌘"
        case .leftShift: "L⇧"
        case .rightShift: "R⇧"
        }
    }
}

extension VoiceInputHotkeyPreset {
    var settingsDisplayName: String {
        if isModifierOnly, let modifier = modifierSides?.first {
            return modifier.settingsDisplayName
        }
        if voiceOptionKeys != nil { return "R⌥ + \(keyDisplayName)" }
        return displayName
    }
}

struct HotkeyRecorder: View {
    static let controlHeight: CGFloat = 26

    @Binding var hotkey: VoiceInputHotkeyPreset?
    var allowsVoiceChord = false

    var body: some View {
        HotkeyRecorderRepresentable(hotkey: $hotkey, allowsVoiceChord: allowsVoiceChord)
            .background { ControlGlassBackground(isCapsule: true) }
    }
}

private struct HotkeyRecorderRepresentable: NSViewRepresentable {
    @Binding var hotkey: VoiceInputHotkeyPreset?
    let allowsVoiceChord: Bool
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> HotkeyRecorderButton {
        let button = HotkeyRecorderButton(hotkey: hotkey, locale: locale)
        button.allowsVoiceChord = allowsVoiceChord
        let coordinator = context.coordinator
        button.onRecord = { [weak button] recorded in
            coordinator.record(recorded)
            button?.hotkey = coordinator.currentHotkey
        }
        return button
    }

    func updateNSView(_ nsView: HotkeyRecorderButton, context: Context) {
        context.coordinator.update(self)
        nsView.hotkey = hotkey
        nsView.allowsVoiceChord = allowsVoiceChord
        nsView.locale = locale
    }

    static func dismantleNSView(_ nsView: HotkeyRecorderButton, coordinator: Coordinator) {
        nsView.stopRecording()
    }

    /// A representable without a reported size takes the whole settings row. The field is measured
    /// against every title it can settle on rather than the current one, because a recording in
    /// progress swaps the title inside the NSView, where SwiftUI never gets to re-measure it.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: HotkeyRecorderButton,
        context: Context
    ) -> CGSize? {
        CGSize(width: nsView.settledWidth, height: HotkeyRecorder.controlHeight)
    }

    @MainActor
    final class Coordinator {
        private var parent: HotkeyRecorderRepresentable

        init(_ parent: HotkeyRecorderRepresentable) {
            self.parent = parent
        }

        func update(_ parent: HotkeyRecorderRepresentable) {
            self.parent = parent
        }

        var currentHotkey: VoiceInputHotkeyPreset? {
            parent.hotkey
        }

        func record(_ hotkey: VoiceInputHotkeyPreset) {
            parent.hotkey = hotkey
        }
    }
}

@MainActor
final class HotkeyRecorderButton: NSButton {
    var hotkey: VoiceInputHotkeyPreset? {
        didSet {
            if !isRecording {
                updateTitle()
            }
        }
    }
    var locale: Locale {
        didSet {
            updateTitle()
        }
    }
    var onRecord: ((VoiceInputHotkeyPreset) -> Void)?
    var allowsVoiceChord = false
    private var pendingVoiceKey: VoiceInputHotkeyPreset?

    private(set) var isRecording = false {
        didSet {
            if !isRecording {
                pendingVoiceKey = nil
                recordingModifierSides.removeAll()
                sawMultipleModifiers = false
            }
            updateTitle()
        }
    }
    private var recordingModifierSides: Set<VoiceInputModifier> = []
    private var sawMultipleModifiers = false
    private var recordingOwner: UUID?
    private var windowObservers: [NSObjectProtocol] = []

    init(hotkey: VoiceInputHotkeyPreset?, locale: Locale) {
        self.hotkey = hotkey
        self.locale = locale
        super.init(frame: .zero)
        isBordered = false
        focusRingType = .none
        alignment = .center
        font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        lineBreakMode = .byTruncatingTail
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard !isRecording else { return }
        guard window?.makeFirstResponder(self) == true else { return }
        recordingModifierSides.removeAll()
        sawMultipleModifiers = false
        recordingOwner = GlobalHotkeyManager.beginRecording()
        if let window {
            for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
                windowObservers.append(NotificationCenter.default.addObserver(
                    forName: name, object: window, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.stopRecording() }
                })
            }
        }
        isRecording = true
    }

    func stopRecording() {
        isRecording = false
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        windowObservers.removeAll()
        if let owner = recordingOwner {
            recordingOwner = nil
            GlobalHotkeyManager.endRecording(owner)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { stopRecording() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }
        guard let modifier = VoiceInputModifier(keyCode: UInt32(event.keyCode)) else { return }

        let previousModifierSides = recordingModifierSides
        let modifiers = carbonModifiers(from: event.modifierFlags)
        if modifiers & modifier.carbonModifier == 0 {
            recordingModifierSides.remove(modifier)
        } else if let opposite = opposite(of: modifier),
                  recordingModifierSides.contains(modifier),
                  recordingModifierSides.contains(opposite) {
            recordingModifierSides.remove(modifier)
        } else {
            recordingModifierSides.insert(modifier)
        }
        if recordingModifierSides.count > 1 {
            sawMultipleModifiers = true
        }
        if previousModifierSides == [modifier],
           recordingModifierSides.isEmpty,
           !sawMultipleModifiers {
            if let pendingVoiceKey { record(pendingVoiceKey); return }
            record(
                VoiceInputHotkeyPreset(
                    keyCode: modifier.keyCode,
                    carbonModifiers: modifier.carbonModifier,
                    keyDisplayName: modifier.settingsDisplayName,
                    modifierSides: [modifier]
                )
            )
            return
        }
        updateTitle()
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        let modifiers = carbonModifiers(from: event.modifierFlags)
        if event.keyCode == 53, modifiers == 0 {
            stopRecording()
            return
        }
        if allowsVoiceChord, recordingModifierSides == [.rightOption] {
            let code = UInt32(event.keyCode)
            if code == VoiceInputHotkeyPreset.rightOptionL.keyCode || code == VoiceInputHotkeyPreset.rightOptionM.keyCode {
                if let pendingVoiceKey {
                    if code != pendingVoiceKey.keyCode { record(.rightOptionLM) }
                } else {
                    pendingVoiceKey = code == VoiceInputHotkeyPreset.rightOptionL.keyCode ? .rightOptionL : .rightOptionM
                    title = (pendingVoiceKey?.settingsDisplayName ?? "") + " + ..."
                }
                return
            }
        }
        record(VoiceInputHotkeyPreset(
            keyCode: UInt32(event.keyCode),
            carbonModifiers: modifiers,
            keyDisplayName: keyDisplayName(for: event),
            modifierSides: recordingModifierSides.isEmpty ? nil : recordingModifierSides
        ))
    }

    override func keyUp(with event: NSEvent) {
        guard isRecording, let pendingVoiceKey, pendingVoiceKey.keyCode == UInt32(event.keyCode) else {
            super.keyUp(with: event)
            return
        }
        record(pendingVoiceKey)
    }

    private func record(_ recordedHotkey: VoiceInputHotkeyPreset) {
        stopRecording()
        onRecord?(recordedHotkey)
        window?.makeFirstResponder(nil)
    }

    override func cancelOperation(_ sender: Any?) {
        if isRecording {
            stopRecording()
        } else {
            super.cancelOperation(sender)
        }
    }

    override func resignFirstResponder() -> Bool {
        let didResign = super.resignFirstResponder()
        if didResign, isRecording {
            stopRecording()
        }
        return didResign
    }

    /// Fits the recorded shortcut and both prompts, so a longer localization widens the field
    /// instead of truncating inside it. The floor keeps every language that fits — Chinese included
    /// — on the field's original width.
    var settledWidth: CGFloat {
        let bezelWidth = max(24, fittingSize.width - textWidth(title))
        let widest = [hotkey?.settingsDisplayName, loc("点击录制"), loc("按下组合键...")]
            .compactMap { $0 }
            .map(textWidth)
            .max() ?? 0
        return max(142, ceil(widest + bezelWidth))
    }

    private func textWidth(_ text: String) -> CGFloat {
        let font = font ?? .monospacedSystemFont(ofSize: 10, weight: .medium)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    private func updateTitle() {
        guard isRecording else {
            title = hotkey?.settingsDisplayName ?? loc("点击录制")
            return
        }
        let modifierNames = VoiceInputModifier.allCases
            .filter(recordingModifierSides.contains)
            .map(\.settingsDisplayName)
        title = modifierNames.isEmpty
            ? loc("按下组合键...")
            : "\(modifierNames.joined(separator: " + ")) + ..."
    }

    private func loc(_ key: String) -> String {
        AppLocalization.string(key, locale: locale)
    }

    private func opposite(of modifier: VoiceInputModifier) -> VoiceInputModifier? {
        switch modifier {
        case .leftControl: .rightControl
        case .rightControl: .leftControl
        case .leftOption: .rightOption
        case .rightOption: .leftOption
        case .leftCommand: .rightCommand
        case .rightCommand: .leftCommand
        case .leftShift: .rightShift
        case .rightShift: .leftShift
        }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= 0x0100 }
        if flags.contains(.shift) { modifiers |= 0x0200 }
        if flags.contains(.option) { modifiers |= 0x0800 }
        if flags.contains(.control) { modifiers |= 0x1000 }
        return modifiers
    }

    private func keyDisplayName(for event: NSEvent) -> String {
        switch event.keyCode {
        case 36: "↩"
        case 48: "⇥"
        case 49: "␣"
        case 51: "⌫"
        case 53: "⎋"
        case 115: "↖"
        case 116: "⇞"
        case 117: "⌦"
        case 119: "↘"
        case 121: "⇟"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        default:
            event.charactersIgnoringModifiers?.uppercased() ?? "\(event.keyCode)"
        }
    }
}
