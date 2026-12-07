#!/bin/zsh
set -euo pipefail

if [[ "${ZISLA_NATIVE_EDGE_TESTS:-0}" != 1 ]]; then
  print -r -- 'SKIP: set ZISLA_NATIVE_EDGE_TESTS=1 to test synthetic native window composites.'
  exit 0
fi

ROOT="${0:A:h:h:h}"
SOURCE="${1:-$ROOT/Sources/ZislaKit/ThinScrollChrome.swift}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-native-edge-tests.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT
ARTIFACT_DIRECTORY="${2:-$TEST_ROOT}"
mkdir -p "$ARTIFACT_DIRECTORY"

# Only this process's synthetic window is captured; existing screen-capture permission is required.
cat "$SOURCE" > "$TEST_ROOT/Native.swift"
cat >> "$TEST_ROOT/Native.swift" <<'SWIFT'
import ScreenCaptureKit

struct NativeEdgeFailure: Error, CustomStringConvertible {
    let description: String
}

func require(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw NativeEdgeFailure(description: message()) }
}

final class FixtureChecker: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: CGRect) {
        NSBezierPath(rect: bounds).addClip()
        for y in stride(from: Int(floor(dirtyRect.minY / 4)) * 4, to: Int(ceil(dirtyRect.maxY)), by: 4) {
            for x in stride(from: Int(floor(dirtyRect.minX / 4)) * 4, to: Int(ceil(dirtyRect.maxX)), by: 4) {
                ((x / 4 + y / 4).isMultiple(of: 2) ? NSColor.white : .black).setFill()
                CGRect(x: x, y: y, width: 4, height: 4).fill()
            }
        }
        NSColor.white.setFill()
        CGRect(x: bounds.maxX - 16, y: bounds.minY, width: 16, height: bounds.height).fill()
    }
}

final class FixtureText: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: CGRect) {
        NSBezierPath(rect: bounds).addClip()
        NSColor.white.setFill()
        dirtyRect.fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black,
        ]
        for y in stride(from: 0, to: 600, by: 48) {
            ("随记正文 CPU 53.8°C" as NSString).draw(at: CGPoint(x: 8, y: y), withAttributes: attributes)
            for (index, width) in [CGFloat(0.5), 1, 2, 4].enumerated() {
                NSColor.black.setFill()
                for x in stride(from: CGFloat(8 + index * 40), to: CGFloat(40 + index * 40), by: width * 2) {
                    CGRect(x: x, y: CGFloat(y + 20), width: width, height: 8).fill()
                }
            }
            for (offset, width) in [(32, CGFloat(0.5)), (35, 1), (39, 2)] {
                NSColor.black.setFill()
                CGRect(x: 8, y: CGFloat(y + offset), width: 152, height: width).fill()
            }
        }
    }
}

final class FixtureSolid: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: CGRect) {
        NSColor.black.setFill()
        dirtyRect.fill()
    }
}

final class FixtureCards: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: CGRect) {
        NSColor.black.setFill()
        dirtyRect.fill()
        for frame in [CGRect(x: 0, y: -24, width: bounds.width, height: 304),
                      CGRect(x: 0, y: 300, width: bounds.width, height: 324)] {
            let card = NSBezierPath(roundedRect: frame, xRadius: 10, yRadius: 10)
            NSColor(white: 0.24, alpha: 1).setFill()
            card.fill()
        }
    }
}

struct HostedChecker: NSViewRepresentable {
    func makeNSView(context: Context) -> FixtureChecker { FixtureChecker(frame: .zero) }
    func updateNSView(_ nsView: FixtureChecker, context: Context) {}
}

final class FixtureMarker: NSView {
    var color = NSColor.red
    override func draw(_ dirtyRect: CGRect) {
        color.setFill()
        bounds.fill()
    }
}

final class FixtureScrollView: NSScrollView {
    var insetsViewport = false

    override func tile() {
        super.tile()
        if insetsViewport {
            let viewport = contentView.frame
            contentView.frame = CGRect(x: viewport.minX + 8, y: viewport.minY + 10,
                                       width: viewport.width - 16, height: viewport.height - 42)
        }
    }
}

@MainActor
final class NativeEdgeScene {
    let marker = FixtureMarker(frame: CGRect(x: 0, y: 0, width: 12, height: 12))
    let window: NSWindow
    let root: NSView
    var scrolls: [NSScrollView] = []
    var fixedControls: [NSView] = []

    init(inset: Bool = false, hosted: Bool = false, text: Bool = false, solid: Bool = false, cards: Bool = false,
         scrollerStyle: NSScroller.Style = .legacy) async throws {
        let height: CGFloat = 200
        let size = CGSize(width: 400, height: height + 64)
        window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 40, y: 100), size: size),
                          styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.backgroundColor = cards ? .black : .white
        window.appearance = NSAppearance(named: .aqua)
        if hosted {
            let host = NSHostingView(rootView: VStack(spacing: 8) {
                HostedChecker().frame(height: 24)
                HStack(spacing: 16) {
                    ScrollView { HostedChecker().frame(height: 600) }
                        .thinScrollChrome(scrollerStyle: scrollerStyle, autohidesScrollers: false)
                    ScrollView { HostedChecker().frame(height: 600) }
                        .thinScrollChrome(scrollerStyle: scrollerStyle, autohidesScrollers: false, softensEdges: true)
                }
            }.padding(16).background(Color.white))
            host.sizingOptions = []
            root = host
        } else {
            root = NSView(frame: CGRect(origin: .zero, size: size))
            let fixed = FixtureChecker(frame: CGRect(x: 16, y: height + 24, width: 368, height: 24))
            fixedControls.append(fixed)
            root.addSubview(fixed)
            for index in 0..<2 {
                let scroll = FixtureScrollView(frame: CGRect(x: 16 + index * 192, y: 16, width: 176, height: Int(height)))
                scroll.drawsBackground = false
                scroll.wantsLayer = true
                let documentFrame = CGRect(x: 0, y: 0, width: 176, height: 600)
                scroll.documentView = text ? FixtureText(frame: documentFrame)
                    : solid ? FixtureSolid(frame: documentFrame)
                    : cards ? FixtureCards(frame: documentFrame) : FixtureChecker(frame: documentFrame)
                root.addSubview(scroll)
                ThinScrollChrome.apply(to: scroll, scrollerStyle: scrollerStyle, autohidesScrollers: false, softensEdges: index == 1)
                scroll.tile()
                if inset {
                    scroll.insetsViewport = true
                    scroll.tile()
                    let fixed = FixtureChecker(frame: CGRect(x: 24, y: scroll.contentView.frame.maxY + 3, width: 96, height: 8))
                    fixedControls.append(fixed)
                    scroll.addSubview(fixed)
                    ThinScrollChrome.apply(to: scroll, scrollerStyle: scrollerStyle, autohidesScrollers: false, softensEdges: index == 1)
                }
                scrolls.append(scroll)
            }
        }
        window.contentView = root
        window.orderFront(nil)
        for _ in 0..<20 {
            root.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        if hosted {
            func descendants(_ view: NSView) -> [NSView] { view.subviews.flatMap { [$0] + descendants($0) } }
            let views = descendants(root)
            scrolls = views.compactMap { $0 as? NSScrollView }.sorted {
                $0.convert($0.bounds, to: root).minX < $1.convert($1.bounds, to: root).minX
            }
            fixedControls = views.compactMap { $0 as? FixtureChecker }.filter { $0.enclosingScrollView == nil }
        }
        try require(scrolls.count == 2, "The synthetic scene must contain two independent native scroll views")
        root.addSubview(marker)
        window.displayIfNeeded()
    }

    func position(_ value: String) {
        marker.color = value == "middle" ? .red : value == "top" || value == "nearBottom" ? .green : .blue
        marker.needsDisplay = true
        for scroll in scrolls {
            let document = scroll.documentView!
            let first = document.bounds.minY
            let last = document.bounds.maxY - scroll.contentView.bounds.height
            let top = document.isFlipped ? first : last
            let bottom = document.isFlipped ? last : first
            let y: CGFloat = switch value {
            case "top": top
            case "bottom": bottom
            case "nearTop": top + (document.isFlipped ? 1 : -1)
            case "nearBottom": bottom + (document.isFlipped ? -1 : 1)
            default: first + 160
            }
            scroll.contentView.scroll(to: CGPoint(x: document.bounds.minX, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        window.displayIfNeeded()
        CATransaction.flush()
    }

    func capture(name: String, directory: URL) async throws -> NSBitmapImageRep {
        try await Task.sleep(for: .milliseconds(150))
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let owned = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
            throw NativeEdgeFailure(description: "WindowServer did not expose the test-owned synthetic window")
        }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(root.bounds.width * window.backingScaleFactor)
        configuration.height = Int(root.bounds.height * window.backingScaleFactor)
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: owned), configuration: configuration
        )
        let bitmap = NSBitmapImageRep(cgImage: image)
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name + ".png"))
        return bitmap
    }
}

@MainActor
struct PixelRows {
    struct Stats: CustomStringConvertible {
        let contrast: CGFloat
        let ink: CGFloat
        var detail: CGFloat { contrast / max(0.01, ink * 2) }
        var description: String { String(format: "contrast=%.3f ink=%.3f detail=%.3f", contrast, ink, detail) }
    }

    let bitmap: NSBitmapImageRep
    let root: NSView
    var scale: CGFloat { CGFloat(bitmap.pixelsWide) / root.bounds.width }

    func color(x: CGFloat, y: CGFloat) -> NSColor {
        let column = min(bitmap.pixelsWide - 1, max(0, Int(x * scale)))
        let imageY = root.isFlipped ? y * scale : CGFloat(bitmap.pixelsHigh) - y * scale
        let row = min(bitmap.pixelsHigh - 1, max(0, Int(imageY)))
        return bitmap.colorAt(x: column, y: row)!.usingColorSpace(.deviceRGB)!
    }

    func red(x: CGFloat, y: CGFloat) -> CGFloat { color(x: x, y: y).redComponent }

    func row(in rect: CGRect, y: CGFloat) -> Stats {
        // A single row can land exactly on the checkerboard's antialiased horizontal boundary.
        return stride(from: y - 1, through: y + 1, by: 1 / scale).map { row in
            let values = stride(from: rect.midX - 32, to: rect.midX + 32, by: 1 / scale).map { red(x: $0, y: row) }
            return Stats(contrast: values.max()! - values.min()!, ink: 1 - values.reduce(0, +) / CGFloat(values.count))
        }.max { $0.contrast < $1.contrast }!
    }

    func checkCenter(_ scene: NativeEdgeScene, name: String, entireViewport: Bool = false) throws {
        let rects = scene.scrolls.map { $0.contentView.convert($0.contentView.bounds, to: root) }
        let halfHeight = entireViewport ? rects[0].height / 2 - 1 : min(32, rects[0].height / 2 - 49)
        try require(halfHeight > 0, "\(name) fixture must have a center beyond both edge effects")
        var differences: [CGFloat] = []
        for y in stride(from: -halfHeight, to: halfHeight, by: 1 / scale) {
            for x in stride(from: CGFloat(8), to: rects[0].width - 8, by: 1 / scale) {
                let values = rects.map { red(x: $0.minX + x, y: $0.midY + y) }
                differences.append(abs(values[0] - values[1]))
            }
        }
        let mean = differences.reduce(0, +) / CGFloat(differences.count)
        let maximum = differences.max()!
        print("\(name): \(entireViewport ? "viewport" : "center")PixelMAE=\(mean) maximumDifference=\(maximum) samples=\(differences.count)")
        try require(maximum == 0, "\(name) must preserve every original Retina pixel outside its active edges")
    }

    func checkFade(_ scene: NativeEdgeScene, name: String) throws {
        try checkCenter(scene, name: name)
        let rect = scene.scrolls[1].contentView.convert(scene.scrolls[1].contentView.bounds, to: root)
        for top in [true, false] {
            func ink(_ distance: CGFloat) -> CGFloat {
                row(in: rect, y: top != root.isFlipped ? rect.maxY - distance : rect.minY + distance).ink
            }
            let near = ink(2), middle = ink(24), inner = ink(40)
            print("\(name) \(top ? "top" : "bottom"): solidInk=\(near),\(middle),\(inner)")
            try require(near < 0.08 && middle > 0.3 && middle < 0.65 && inner > 0.65 && inner < 0.9,
                        "\(name) uniform content must fade through the full 48pt edge independently of its blur")
        }
    }

    func checkText(_ scene: NativeEdgeScene, name: String) throws {
        try checkCenter(scene, name: name)
        let scroll = scene.scrolls[1]
        let document = scroll.documentView!
        let viewport = scroll.contentView.convert(scroll.contentView.bounds, to: root)
        let visible = scroll.documentVisibleRect
        let textY = ceil((visible.midY - 24) / 48) * 48
        for (index, width) in [CGFloat(0.5), 1, 2, 4].enumerated() {
            if width * scale < 1 { continue }
            let point = document.convert(CGPoint(x: 8 + index * 40, y: Int(textY) + 24), to: root)
            var black: [CGFloat] = []
            var white: [CGFloat] = []
            for pixel in 0..<Int(32 * scale) {
                let value = red(x: point.x + CGFloat(pixel) / scale, y: point.y)
                if (pixel / Int(width * scale)).isMultiple(of: 2) { black.append(value) } else { white.append(value) }
            }
            let modulation = white.reduce(0, +) / CGFloat(white.count) - black.reduce(0, +) / CGFloat(black.count)
            print("\(name): \(width)pt line modulation=\(modulation) centerY=\(point.y) viewport=\(viewport)")
            try require(modulation > 0.99, "\(name) \(width)pt lines must retain their original Retina modulation")
        }
    }

    func checkCards(_ scene: NativeEdgeScene, name: String, position: String) throws {
        let rects = scene.scrolls.map { $0.contentView.convert($0.contentView.bounds, to: root) }
        let columns = scene.scrolls.map { scroll in
            let scroller = scroll.verticalScroller!
            let thinX = floor(scroller.rect(for: .knob).midX - ThinScrollChrome.width / 2)
            let thin = scroller.convert(CGRect(x: thinX, y: 0, width: ThinScrollChrome.width, height: 1), to: root)
            return [scroll.contentView.convert(scroll.contentView.bounds, to: root).midX,
                    thin.minX - 2, thin.maxX + 2]
        }
        for top in [true, false] {
            let active = position == "middle" || (top ? position == "bottom" : position == "top")
            for column in 0..<columns[0].count {
                let values = [CGFloat(2), 24, 40].map { distance -> CGFloat in
                    @MainActor func brightness(_ index: Int) -> CGFloat {
                        red(x: columns[index][column],
                            y: top != root.isFlipped ? rects[index].maxY - distance : rects[index].minY + distance)
                    }
                    return brightness(1) / brightness(0)
                }
                print("\(name) \(top ? "top" : "bottom") column=\(column): cardOpacity=\(values)")
                if active {
                    try require(values[0] < 0.12 && values[1] > 0.3 && values[1] < 0.7
                                && values[2] > 0.65 && values[2] < 0.95,
                                "\(name) must dissolve gray card backgrounds on both sides of the 3pt knob")
                } else {
                    try require(abs(values[0] - 1) < 0.03,
                                "\(name) reached card endpoint must retain its original background")
                }
            }
        }
        try checkCenter(scene, name: name)
    }

    func check(_ scene: NativeEdgeScene, name: String, position: String) throws {
        let markerRect = scene.marker.convert(scene.marker.bounds, to: root)
        let marker = color(x: markerRect.midX, y: markerRect.midY)
        let components = [marker.redComponent, marker.greenComponent, marker.blueComponent]
        let expected = position == "middle" ? 0 : position == "top" || position == "nearBottom" ? 1 : 2
        print("\(name): window=\(scene.window.windowNumber) marker=\(components)")
        try require(components[expected] > 0.8 && components.enumerated().allSatisfy {
            $0.offset == expected || components[expected] - $0.element > 0.4
        }, "\(name) must capture the new frame's identifiable fixed marker")
        let original = scene.scrolls[0]
        let softened = scene.scrolls[1]
        let originalRect = original.contentView.convert(original.contentView.bounds, to: root)
        let rect = softened.contentView.convert(softened.contentView.bounds, to: root)
        try checkCenter(scene, name: name)
        let center = row(in: rect, y: rect.midY)
        try require(center.contrast > 0.9, "\(name) center lost detail: \(center)")
        for top in [true, false] {
            let active = position == "middle" || position.hasPrefix("near") || (top ? position == "bottom" : position == "top")
            let depth = min(48, rect.height / 2)
            func stats(_ distance: CGFloat, in viewport: CGRect) -> Stats {
                row(in: viewport, y: top != root.isFlipped ? viewport.maxY - distance : viewport.minY + distance)
            }
            let near = stats(2, in: rect)
            let middle = stats(depth / 2, in: rect)
            let inner = stats(depth * 0.8, in: rect)
            let baseline = stats(2, in: originalRect)
            let label = "\(name) \(top ? "top" : "bottom")"
            print("\(label): near[\(near)] middle[\(middle)] inner[\(inner)] baseline[\(baseline)]")
            try require(baseline.contrast > 0.9, "\(label) baseline must contain sharp synthetic pixels")
            if active {
                try require(near.ink + 0.02 < middle.ink && middle.ink + 0.02 < inner.ink,
                            "\(label) must fade progressively through the viewport edge")
                try require(inner.ink < baseline.ink - 0.03, "\(label) transition must extend past the old 24pt strip")
                try require(middle.detail < baseline.detail - 0.25 && middle.detail + 0.1 < inner.detail,
                            "\(label) must blur progressively after factoring out the fade")
            } else {
                try require(abs(near.contrast - baseline.contrast) < 0.03,
                            "\(label) reached endpoint must retain its original detail and opacity")
            }
        }
        for view in scene.fixedControls {
            let control = view.convert(view.bounds, to: root)
            let stats = row(in: control, y: control.midY)
            try require(stats.contrast > 0.9, "\(name) fixed control was blurred or faded: \(stats)")
        }
        var widths: [CGFloat] = []
        var centers: [CGFloat] = []
        for scroll in scene.scrolls {
            let scroller = scroll.verticalScroller!
            let track = scroller.convert(scroller.bounds, to: root)
            let knob = scroller.convert(scroller.rect(for: .knob), to: root)
            let painted = stride(from: track.minX, to: track.maxX, by: 1 / scale).filter {
                1 - red(x: $0, y: knob.midY) > 0.2
            }
            widths.append(CGFloat(painted.count) / scale)
            centers.append(red(x: knob.midX, y: knob.midY))
        }
        print("\(name): backingScale=\(scale) center[\(center)] scrollerWidths=\(widths) scrollerCenters=\(centers)")
        try require(widths.allSatisfy { abs($0 - 3) <= 0.5 }, "\(name) the native knob must retain its visible 3pt width")
        try require(abs(centers[0] - centers[1]) < 0.03, "\(name) the native knob must remain fully visible outside the fade")

    }
}

@main
struct NativeEdgeTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                alarm(30)
                try require(CGPreflightScreenCaptureAccess(), "This opt-in test requires existing screen-capture permission; it never requests permission")
                let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
                let cardScene = try await NativeEdgeScene(cards: true, scrollerStyle: .overlay)
                defer { cardScene.window.close() }
                for (index, position) in ["middle", "top", "middle", "bottom"].enumerated() {
                    cardScene.position(position)
                    let name = "native-cards-\(index)-" + position
                    let bitmap = try await cardScene.capture(name: name, directory: directory)
                    try PixelRows(bitmap: bitmap, root: cardScene.root).checkCards(cardScene, name: name, position: position)
                }
                for mode in ["native", "inset", "hosted", "overlay"] {
                    let scene = try await NativeEdgeScene(inset: mode == "inset", hosted: mode == "hosted",
                                                          scrollerStyle: mode == "overlay" ? .overlay : .legacy)
                    defer { scene.window.close() }
                    let positions = mode == "inset" ? ["middle"] : mode == "overlay"
                        ? ["middle", "top", "nearTop", "middle", "bottom", "nearBottom"] : ["middle", "top", "middle", "bottom"]
                    for (index, position) in positions.enumerated() {
                        scene.position(position)
                        let name = mode + "-\(index)-" + position
                        let bitmap = try await scene.capture(name: name, directory: directory)
                        try PixelRows(bitmap: bitmap, root: scene.root).check(scene, name: name, position: position)
                    }
                }
                let textScene = try await NativeEdgeScene(text: true)
                defer { textScene.window.close() }
                textScene.position("middle")
                let textBitmap = try await textScene.capture(name: "native-text-middle", directory: directory)
                try PixelRows(bitmap: textBitmap, root: textScene.root).checkText(textScene, name: "native-text-middle")
                let solidScene = try await NativeEdgeScene(solid: true)
                defer { solidScene.window.close() }
                solidScene.position("middle")
                let solidBitmap = try await solidScene.capture(name: "native-solid-middle", directory: directory)
                try PixelRows(bitmap: solidBitmap, root: solidScene.root).checkFade(solidScene, name: "native-solid-middle")
                for scroll in solidScene.scrolls {
                    scroll.documentView!.setFrameSize(scroll.contentView.bounds.size)
                    scroll.tile()
                }
                solidScene.position("top")
                let fittingBitmap = try await solidScene.capture(name: "native-solid-fitting", directory: directory)
                try PixelRows(bitmap: fittingBitmap, root: solidScene.root).checkCenter(solidScene, name: "native-solid-fitting", entireViewport: true)
                print("PASS: 22 synthetic native window composites preserve gray card fades, Retina text, fine lines, blur, fade, endpoint transitions, fitting content, fixed controls, and scrollers")
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("FAIL: \(error)\n".utf8))
                exit(1)
            }
        }
        NSApp.run()
    }
}
SWIFT

xcrun swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$TEST_ROOT/ModuleCache" "$TEST_ROOT/Native.swift" -o "$TEST_ROOT/Native"
"$TEST_ROOT/Native" "$ARTIFACT_DIRECTORY"
