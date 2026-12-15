import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
@Suite(.serialized)
struct IslandPlainButtonStyleTests {
    @Test(arguments: [false, true], [false, true])
    func borderedControlsPreserveTheirNativeFlatRendering(prominent: Bool, enabled: Bool) throws {
        let original = prominent
            ? try render(button.buttonStyle(.borderedProminent).disabled(!enabled))
            : try render(button.buttonStyle(.bordered).disabled(!enabled))
        let flat = try render(button.buttonStyle(IslandBorderedButtonStyle(prominent: prominent)).disabled(!enabled))
        let raised = try render(button.buttonStyle(IslandBorderedButtonStyle(prominent: prominent))
            .environment(\.islandControlStyle, .skeuomorphic).disabled(!enabled))
        #expect(original == flat, "Flat controls must preserve the native bordered and prominent variants")
        #expect(raised == original, "Bordered island actions must preserve native button styling without extra skeuomorphic capsules")
    }

    @Test(arguments: [false, true], [false, true])
    func flatRenderingExactlyMatchesPlain(enabled: Bool, addsSurface: Bool) throws {
        let original = try render(button.buttonStyle(.plain).disabled(!enabled))
        let styled = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: addsSurface))
            .environment(\.islandControlStyle, .flat).disabled(!enabled))
        #expect(original == styled, "Flat buttons must retain plain rendering, including disabled feedback")
    }

    @Test
    func bareSurfaceStaysBorderlessAtRestAndHonorsDisabledState() throws {
        let flat = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true)))
        let passthrough = try render(button.buttonStyle(IslandPlainButtonStyle())
            .environment(\.islandControlStyle, .skeuomorphic))
        let resting = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .environment(\.islandControlStyle, .skeuomorphic))
        let disabled = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .environment(\.islandControlStyle, .skeuomorphic).disabled(true))
        #expect(flat == passthrough, "Existing surfaces must not receive a second surface")
        #expect(resting == flat, "Bare inline actions must remain clean and borderless at rest")
        #expect(disabled != resting, "Disabled controls must retain their native feedback")
    }

    @Test(arguments: [
        (IslandControlStyle.flat, true, false), (.flat, true, true), (.flat, false, false), (.flat, false, true),
        (.skeuomorphic, true, false),
        (.skeuomorphic, false, false), (.skeuomorphic, true, true),
    ], [false, true])
    func realPressReachesTheLabelWithoutChangingItsIdentity(
        scenario: (style: IslandControlStyle, addsSurface: Bool, reduceMotion: Bool), enabled: Bool
    ) async throws {
        let (style, addsSurface, reduceMotion) = scenario
        _ = NSApplication.shared
        let observation = PressObservation()
        let host = NSHostingView(rootView: Button { observation.actions += 1 } label: {
            PressProbe(observation: observation)
                .frame(width: 80, height: 30)
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: addsSurface))
        .environment(\.islandControlStyle, style)
        .environment(\.colorScheme, .dark)
        .environment(\._accessibilityReduceMotion, reduceMotion)
        .disabled(!enabled)
        .padding(20)
        .background(.black))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 120, height: 70),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.close() }
        await settle(host)
        let identity = try #require(observation.identity)

        func labelWidth() throws -> CGFloat {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            var visiblePixels = 0
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
                if color.redComponent > 0.35 { visiblePixels += 1 }
            }
            return CGFloat(visiblePixels) / scale
        }

        func sampleWidths(for duration: TimeInterval) throws -> [CGFloat] {
            let deadline = Date().addingTimeInterval(duration)
            var widths: [CGFloat] = []
            while Date() < deadline {
                widths.append(try labelWidth())
                RunLoop.main.run(mode: .default, before: min(deadline, Date().addingTimeInterval(1.0 / 120)))
            }
            widths.append(try labelWidth())
            return widths
        }

        func highlights() throws -> [Bool] {
            // Both samples are clear of the centered label; the outer sample detects scale.
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try [CGFloat(24), 21].map { x in
                let pixel = Int(x * CGFloat(bitmap.pixelsWide) / host.bounds.width)
                let color = try #require(bitmap.colorAt(x: pixel, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
                return color.redComponent > 0.1
            }
        }

        if style == .flat { #expect(try highlights() == [false, false]) }
        let restingWidth = try labelWidth()
        try send(.leftMouseDown, to: window)
        let pressedWidths = style == .flat ? try sampleWidths(for: 0.28) : []
        await settle(host)
        #expect(observation.pressed == enabled, "ButtonStyle must forward the real pressed state into its label")
        #expect(observation.identity == identity, "Press feedback must not replace stateful labels")
        if style == .flat {
            let expected = [enabled, enabled && reduceMotion]
            let deadline = ContinuousClock.now + .seconds(1)
            var pixels = try highlights()
            while pixels != expected, ContinuousClock.now < deadline {
                await settle(host)
                pixels = try highlights()
            }
            #expect(pixels[0] == enabled, "A press must light the area around the label even with Reduce Motion")
            #expect(pixels[1] == (enabled && reduceMotion), "Only animated presses should inset the lit edge")
            let pressedWidth = try #require(pressedWidths.last)
            if enabled, !reduceMotion {
                #expect(pressedWidth < restingWidth - 2, "A flat press must visibly scale its label inward")
                #expect(pressedWidths.contains { $0 < restingWidth - 0.8 && $0 > pressedWidth + 0.8 },
                        "The flat press must render an intermediate scale frame")
            } else {
                #expect(pressedWidths.allSatisfy { abs($0 - restingWidth) <= 1 },
                        "Disabled and reduced-motion presses must not scale the label")
            }
        }
        try send(.leftMouseUp, to: window)
        let releasedWidths = style == .flat ? try sampleWidths(for: 0.36) : []
        await settle(host)
        #expect(!observation.pressed)
        #expect(observation.actions == (enabled ? 1 : 0), "Disabled buttons must never run their action")
        #expect(observation.identity == identity)
        if style == .flat {
            let deadline = ContinuousClock.now + .seconds(1)
            var pixels = try highlights()
            while pixels != [false, false], ContinuousClock.now < deadline {
                await settle(host)
                pixels = try highlights()
            }
            #expect(pixels == [false, false], "Releasing a button must remove the pressed surface")
            let releasedWidth = try #require(releasedWidths.last)
            #expect(abs(releasedWidth - restingWidth) <= 1, "Releasing must restore the resting label scale")
            if enabled, !reduceMotion {
                let pressedWidth = try #require(pressedWidths.last)
                #expect(releasedWidths.contains { $0 > pressedWidth + 0.8 && $0 < restingWidth - 0.8 },
                        "The release must render an intermediate recovery frame")
            } else {
                #expect(releasedWidths.allSatisfy { abs($0 - restingWidth) <= 1 },
                        "Disabled and reduced-motion releases must not scale the label")
            }
        }
    }

    private var button: some View {
        Button {} label: {
            Image(systemName: "speaker.wave.2.fill")
                .frame(width: 32, height: 32)
        }
    }

    private func render(_ content: some View) throws -> Data {
        let renderer = ImageRenderer(content: content.padding(8).background(.black)
            .environment(\.colorScheme, .dark))
        // Nonlinear rendering can round the same native button differently across successive snapshots.
        renderer.colorMode = .linear
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(NSBitmapImageRep(cgImage: image)
            .representation(using: .png, properties: [:]))
    }

    private func send(_ type: NSEvent.EventType, to window: NSWindow) throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: 60, y: 35),
                                                         modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                         windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                                                         clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)))
    }

    private func settle(_ view: NSView) async {
        for _ in 0..<3 {
            view.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }
}

@MainActor
private final class PressObservation {
    var pressed = false
    var identity: UUID?
    var actions = 0
}

private struct PressProbe: View {
    let observation: PressObservation
    @Environment(\.islandControlPressed) private var pressed
    @State private var identity = UUID()

    var body: some View {
        Color.white.frame(width: 64, height: 4)
            .onAppear { observation.identity = identity; observation.pressed = pressed }
            .onChange(of: pressed) { _, value in
                observation.identity = identity
                observation.pressed = value
            }
    }
}
