import MetaSelfCore
import SwiftUI

struct DotProfileHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    let profile: DotProfile
    let action: () -> Void

    var body: some View {
        Button {
            MetaSelfHaptics.lightImpact()
            action()
        } label: {
            VStack(spacing: -10) {
                DotAvatarView(profile: profile, size: 54, showStatus: true, animateIdle: true)
                    .zIndex(1)
                Text(profile.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 0.6)
                    }
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 8, y: 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .accessibilityValue(DotAppearanceCatalog.shapes.first { $0.id == profile.shape }?.label ?? "")
        .accessibilityIdentifier("dot-header-profile")
    }
}

enum DotAppearanceCatalog {
    static let shapes: [(id: String, label: String)] = [
        ("cloud", "云朵"),
        ("star", "星星"),
    ]

    static let colors: [(id: String, label: String, color: Color)] = [
        ("cloudWhite", "云白", Color(red: 0.90, green: 0.92, blue: 0.98)),
        ("violet", "星紫", MetaSelfStyle.violet),
        ("info", "晴蓝", Color(red: 0.0, green: 0.59, blue: 1.0)),
        ("mint", "冰青", MetaSelfStyle.mint),
        ("amber", "琥珀", MetaSelfStyle.amber),
        ("coral", "珊瑚", MetaSelfStyle.coral),
        ("dataPink", "霓粉", MetaSelfStyle.dataPink),
        ("ink", "钛墨", MetaSelfStyle.ink),
    ]

    static let eyes: [(id: String, label: String)] = [
        ("dot", "豆豆眼"),
        ("happy", "笑眼"),
        ("star", "星眼"),
        ("wink", "眨眼"),
        ("calm", "平静"),
    ]

    static let accessories: [(id: String, label: String)] = [
        ("none", "无"),
        ("glasses", "眼镜"),
        ("shades", "墨镜"),
        ("headphones", "耳机"),
        ("halo", "光环"),
    ]

    static func color(for id: String) -> Color {
        colors.first(where: { $0.id == id })?.color ?? Color(red: 0.0, green: 0.59, blue: 1.0)
    }

    static func accent(for id: String) -> Color {
        if id == "cloudWhite" { return Color(red: 0.0, green: 0.59, blue: 1.0) }
        return color(for: id)
    }
}

struct DotAvatarView: View {
    let shape: String
    let colorId: String
    let eyes: String
    let accessory: String
    var status: String? = nil
    var size: CGFloat = 44
    var animateIdle: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var floatUp = false
    @State private var blinking = false

    init(profile: DotProfile, size: CGFloat = 44, showStatus: Bool = false, animateIdle: Bool = false) {
        self.shape = profile.shape
        self.colorId = profile.color
        self.eyes = profile.eyes
        self.accessory = profile.accessory
        self.status = showStatus ? profile.status : nil
        self.size = size
        self.animateIdle = animateIdle
    }

    init(shape: String, colorId: String, eyes: String, accessory: String, status: String? = nil, size: CGFloat = 44, animateIdle: Bool = false) {
        self.shape = shape
        self.colorId = colorId
        self.eyes = eyes
        self.accessory = accessory
        self.status = status
        self.size = size
        self.animateIdle = animateIdle
    }

    private var isCloudWhite: Bool { colorId == "cloudWhite" || colorId == "violet" && false }

    private var faceColor: Color {
        if colorId == "cloudWhite" {
            return Color(red: 0.09, green: 0.10, blue: 0.13)
        }
        if colorId == "ink" {
            return colorScheme == .dark ? .black : .white
        }
        return .white
    }

    private var topGradientColor: Color {
        if colorId == "cloudWhite" {
            return Color(red: 0.98, green: 0.985, blue: 1.0)
        }
        return DotAppearanceCatalog.color(for: colorId).opacity(0.96)
    }

    private var bottomGradientColor: Color {
        if colorId == "cloudWhite" {
            return Color(red: 0.80, green: 0.83, blue: 0.93)
        }
        return DotAppearanceCatalog.color(for: colorId).opacity(0.76)
    }

    var body: some View {
        ZStack {
            Canvas { ctx, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let bodyPath = bodyShapePath(in: CGRect(x: 0, y: 0, width: w, height: h))

                // Soft 3D marshmallow/clay shading
                ctx.fill(
                    bodyPath,
                    with: .radialGradient(
                        Gradient(colors: [topGradientColor, bottomGradientColor]),
                        center: CGPoint(x: w * 0.36, y: h * 0.28),
                        startRadius: w * 0.05,
                        endRadius: w * 0.56
                    )
                )

                // Soft inner top-left specular highlight
                let highlightRect = CGRect(x: w * 0.26, y: h * 0.22, width: w * 0.28, height: h * 0.18)
                ctx.fill(
                    Path(ellipseIn: highlightRect),
                    with: .color(.white.opacity(colorId == "cloudWhite" ? 0.65 : 0.22))
                )

                // Subtle rim
                ctx.stroke(
                    bodyPath,
                    with: .color(colorId == "cloudWhite"
                                 ? Color(red: 0.72, green: 0.76, blue: 0.88).opacity(0.55)
                                 : .white.opacity(colorScheme == .dark ? 0.22 : 0.35)),
                    lineWidth: max(0.9, w * 0.022)
                )

                if accessory == "halo" {
                    let haloRect = CGRect(x: w * 0.28, y: h * 0.04, width: w * 0.44, height: h * 0.11)
                    ctx.stroke(Path(ellipseIn: haloRect), with: .color(MetaSelfStyle.amber), lineWidth: max(1.4, w * 0.045))
                }

                if accessory == "headphones" {
                    var band = Path()
                    band.addArc(center: CGPoint(x: w * 0.5, y: h * 0.48), radius: w * 0.41, startAngle: .degrees(190), endAngle: .degrees(350), clockwise: false)
                    ctx.stroke(band, with: .color(MetaSelfStyle.ink.opacity(0.88)), style: StrokeStyle(lineWidth: max(1.8, w * 0.065), lineCap: .round))
                    ctx.fill(Path(roundedRect: CGRect(x: w * 0.06, y: h * 0.38, width: w * 0.13, height: h * 0.24), cornerRadius: w * 0.05), with: .color(MetaSelfStyle.ink.opacity(0.92)))
                    ctx.fill(Path(roundedRect: CGRect(x: w * 0.81, y: h * 0.38, width: w * 0.13, height: h * 0.24), cornerRadius: w * 0.05), with: .color(MetaSelfStyle.ink.opacity(0.92)))
                }

                drawEyes(ctx: &ctx, w: w, h: h)

                if accessory == "glasses" {
                    let lw = max(1.2, w * 0.036)
                    let left = CGRect(x: w * 0.27, y: h * 0.36, width: w * 0.19, height: h * 0.17)
                    let right = CGRect(x: w * 0.54, y: h * 0.34, width: w * 0.19, height: h * 0.17)
                    ctx.stroke(Path(ellipseIn: left), with: .color(faceColor), lineWidth: lw)
                    ctx.stroke(Path(ellipseIn: right), with: .color(faceColor), lineWidth: lw)
                    var bridge = Path()
                    bridge.move(to: CGPoint(x: left.maxX, y: left.midY))
                    bridge.addLine(to: CGPoint(x: right.minX, y: right.midY))
                    ctx.stroke(bridge, with: .color(faceColor), lineWidth: lw)
                } else if accessory == "shades" {
                    let left = CGRect(x: w * 0.27, y: h * 0.37, width: w * 0.20, height: h * 0.14)
                    let right = CGRect(x: w * 0.53, y: h * 0.35, width: w * 0.20, height: h * 0.14)
                    ctx.fill(Path(roundedRect: left, cornerRadius: w * 0.045), with: .color(.black.opacity(0.88)))
                    ctx.fill(Path(roundedRect: right, cornerRadius: w * 0.045), with: .color(.black.opacity(0.88)))
                    var bridge = Path()
                    bridge.move(to: CGPoint(x: left.maxX - 1, y: left.minY + w * 0.035))
                    bridge.addLine(to: CGPoint(x: right.minX + 1, y: right.minY + w * 0.035))
                    ctx.stroke(bridge, with: .color(.black.opacity(0.88)), lineWidth: max(1.5, w * 0.045))
                }
            }
            .frame(width: size, height: size)
            .shadow(
                color: colorId == "cloudWhite"
                    ? Color(red: 0.45, green: 0.52, blue: 0.72).opacity(colorScheme == .dark ? 0.35 : 0.28)
                    : DotAppearanceCatalog.color(for: colorId).opacity(0.28),
                radius: size * 0.14,
                x: 0,
                y: size * 0.07
            )
            .offset(y: animateIdle && floatUp ? -size * 0.04 : 0)

            if let status, status != "idle" {
                Circle()
                    .fill(status == "working" ? MetaSelfStyle.amber : MetaSelfStyle.hardwareRed)
                    .frame(width: max(8, size * 0.22), height: max(8, size * 0.22))
                    .overlay(Circle().stroke(MetaSelfStyle.background, lineWidth: max(1.5, size * 0.05)))
                    .offset(x: size * 0.34, y: size * 0.32)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard animateIdle else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                floatUp = true
            }
        }
        .task(id: animateIdle) {
            guard animateIdle else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.8...5.2)))
                withAnimation(.easeInOut(duration: 0.08)) { blinking = true }
                try? await Task.sleep(for: .milliseconds(110))
                withAnimation(.easeInOut(duration: 0.08)) { blinking = false }
            }
        }
    }

    private func bodyShapePath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        switch shape {
        case "pebble":
            return Path(ellipseIn: rect.insetBy(dx: w * 0.14, dy: h * 0.17))
        case "blob":
            var p = Path()
            p.move(to: CGPoint(x: w * 0.50, y: h * 0.14))
            p.addCurve(to: CGPoint(x: w * 0.86, y: h * 0.54), control1: CGPoint(x: w * 0.78, y: h * 0.14), control2: CGPoint(x: w * 0.88, y: h * 0.34))
            p.addCurve(to: CGPoint(x: w * 0.48, y: h * 0.87), control1: CGPoint(x: w * 0.84, y: h * 0.76), control2: CGPoint(x: w * 0.68, y: h * 0.87))
            p.addCurve(to: CGPoint(x: w * 0.15, y: h * 0.50), control1: CGPoint(x: w * 0.25, y: h * 0.87), control2: CGPoint(x: w * 0.13, y: h * 0.70))
            p.addCurve(to: CGPoint(x: w * 0.50, y: h * 0.14), control1: CGPoint(x: w * 0.17, y: h * 0.28), control2: CGPoint(x: w * 0.30, y: h * 0.14))
            p.closeSubpath()
            return p
        case "star":
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 5, inner: w * 0.29, outer: w * 0.38)
        case "clover":
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 4, inner: w * 0.26, outer: w * 0.38)
        default: // "cloud" — iconic 6/7-lobe soft marshmallow puffball
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 6, inner: w * 0.31, outer: w * 0.38)
        }
    }

    private func scallopedPath(center: CGPoint, lobes: Int, inner: CGFloat, outer: CGFloat) -> Path {
        var path = Path()
        let steps = lobes * 14
        for i in 0...steps {
            let theta = (CGFloat(i) / CGFloat(steps)) * .pi * 2 - .pi / 2
            let wave = (cos(theta * CGFloat(lobes)) + 1) * 0.5
            let r = inner + (outer - inner) * pow(wave, 0.85)
            let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private func drawEyes(ctx: inout GraphicsContext, w: CGFloat, h: CGFloat) {
        guard accessory != "shades" else { return }
        let lw = max(1.6, w * 0.062)
        let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)

        if blinking {
            var left = Path()
            left.move(to: CGPoint(x: w * 0.38, y: h * 0.49))
            left.addLine(to: CGPoint(x: w * 0.46, y: h * 0.49))
            var right = Path()
            right.move(to: CGPoint(x: w * 0.54, y: h * 0.49))
            right.addLine(to: CGPoint(x: w * 0.62, y: h * 0.49))
            ctx.stroke(left, with: .color(faceColor), style: style)
            ctx.stroke(right, with: .color(faceColor), style: style)
            return
        }

        switch eyes {
        case "happy":
            var left = Path()
            left.move(to: CGPoint(x: w * 0.35, y: h * 0.50))
            left.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.48), control: CGPoint(x: w * 0.405, y: h * 0.41))
            var right = Path()
            right.move(to: CGPoint(x: w * 0.54, y: h * 0.48))
            right.addQuadCurve(to: CGPoint(x: w * 0.65, y: h * 0.46), control: CGPoint(x: w * 0.595, y: h * 0.39))
            ctx.stroke(left, with: .color(faceColor), style: style)
            ctx.stroke(right, with: .color(faceColor), style: style)
        case "calm":
            var left = Path()
            left.move(to: CGPoint(x: w * 0.36, y: h * 0.49))
            left.addLine(to: CGPoint(x: w * 0.46, y: h * 0.48))
            var right = Path()
            right.move(to: CGPoint(x: w * 0.54, y: h * 0.48))
            right.addLine(to: CGPoint(x: w * 0.64, y: h * 0.47))
            ctx.stroke(left, with: .color(faceColor), style: style)
            ctx.stroke(right, with: .color(faceColor), style: style)
        case "wink":
            var left = Path()
            left.move(to: CGPoint(x: w * 0.36, y: h * 0.50))
            left.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.48), control: CGPoint(x: w * 0.41, y: h * 0.42))
            ctx.stroke(left, with: .color(faceColor), style: style)
            let rw = w * 0.036, rh = h * 0.056
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.58 - rw, y: h * 0.48 - rh, width: rw * 2, height: rh * 2)), with: .color(faceColor))
        case "star":
            ctx.fill(scallopedPath(center: CGPoint(x: w * 0.42, y: h * 0.48), lobes: 4, inner: w * 0.022, outer: w * 0.062), with: .color(faceColor))
            ctx.fill(scallopedPath(center: CGPoint(x: w * 0.58, y: h * 0.48), lobes: 4, inner: w * 0.022, outer: w * 0.062), with: .color(faceColor))
        default: // "dot" — crisp vertical-oval black eyes matching ChatGPT Dots iOS!
            let rw = w * 0.034
            let rh = h * 0.056
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.42 - rw, y: h * 0.49 - rh, width: rw * 2, height: rh * 2)), with: .color(faceColor))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.58 - rw, y: h * 0.49 - rh, width: rw * 2, height: rh * 2)), with: .color(faceColor))
        }
    }
}
