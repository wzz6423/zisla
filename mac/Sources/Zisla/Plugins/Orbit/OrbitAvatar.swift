import SwiftUI

struct OrbitAvatar: View {
    let kind: OrbitBot.Avatar
    var working = false
    var sleeping = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var tint: Color {
        switch kind {
        case .star: .orange
        case .clover: .mint
        case .cloud: .cyan
        case .cat: .indigo
        case .flower: .pink
        case .drop: .blue
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Canvas { context, _ in
                    context.scaleBy(x: side / 100, y: side / 100)
                    let path = Self.outline(kind)
                    context.fill(path, with: .color(tint))
                    let shade = Gradient(colors: [.white.opacity(0.65), .clear, .black.opacity(0.38)])
                    context.fill(path, with: .radialGradient(shade, center: CGPoint(x: 34, y: 24), startRadius: 0, endRadius: 71))
                    context.stroke(path, with: .color(.white.opacity(0.23)), lineWidth: 1.8)
                }
                .frame(width: side, height: side)
                HStack(spacing: side * 0.16) {
                    ForEach(0..<2, id: \.self) { _ in
                        Capsule().fill(.black.opacity(0.84))
                            .frame(width: side * 0.092, height: side * (sleeping ? 0.032 : 0.159))
                            .overlay(alignment: .topLeading) {
                                if !sleeping {
                                    Circle().fill(.white).frame(width: side * 0.035)
                                        .offset(x: side * 0.015, y: side * 0.02)
                                }
                            }
                    }
                }
                .offset(x: hovering && !reduceMotion ? side * 0.05 : 0, y: side * (sleeping ? 0.1 : 0.042))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .phaseAnimator(working && !reduceMotion ? [false, true] : [false]) { content, raised in
                content.rotationEffect(.degrees(raised ? 7 : 0)).offset(y: raised ? -side * 0.1 : 0)
            } animation: { _ in .easeInOut(duration: 0.34) }
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.14), value: hovering)
        }
        .accessibilityHidden(true)
    }

    private static func outline(_ kind: OrbitBot.Avatar) -> Path {
        var path = Path()
        if kind == .cat || kind == .drop || kind == .cloud {
            path.move(to: CGPoint(x: 9, y: 56))
            switch kind {
            case .cat:
                path.addCurve(to: CGPoint(x: 39, y: 24), control1: CGPoint(x: 13, y: 1), control2: CGPoint(x: 14, y: 3))
                path.addQuadCurve(to: CGPoint(x: 61, y: 24), control: CGPoint(x: 50, y: 21))
                path.addCurve(to: CGPoint(x: 91, y: 56), control1: CGPoint(x: 86, y: 3), control2: CGPoint(x: 87, y: 1))
            case .drop:
                path.addCurve(to: CGPoint(x: 91, y: 56), control1: CGPoint(x: 12, y: 28), control2: CGPoint(x: 74, y: -34))
            default:
                path.addCurve(to: CGPoint(x: 40, y: 23), control1: CGPoint(x: 2, y: 35), control2: CGPoint(x: 21, y: 17))
                path.addCurve(to: CGPoint(x: 81, y: 40), control1: CGPoint(x: 53, y: 1), control2: CGPoint(x: 80, y: 9))
                path.addQuadCurve(to: CGPoint(x: 91, y: 56), control: CGPoint(x: 95, y: 41))
            }
            path.addCurve(to: CGPoint(x: 9, y: 56), control1: CGPoint(x: 95, y: 106), control2: CGPoint(x: 5, y: 106))
        } else {
            let petals = kind == .clover ? 4.0 : kind == .star ? 5.0 : 7.0
            for i in 0..<160 {
                let angle = Double(i) * .pi / 80
                let radius = 39 + (kind == .star ? 8 : 6) * cos(petals * angle)
                let point = CGPoint(x: 50 + radius * sin(angle), y: 50 - radius * cos(angle))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        path.closeSubpath()
        return path
    }
}
