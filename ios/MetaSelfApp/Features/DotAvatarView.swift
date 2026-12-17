import MetaSelfCore
import SwiftUI

enum DotAppearanceCatalog {
    static let shapes: [(id: String, label: String)] = [
        ("cloud", "云朵"),
        ("pebble", "圆石"),
        ("blob", "气泡"),
        ("star", "星形"),
        ("clover", "四叶"),
    ]

    static let colors: [(id: String, label: String, color: Color)] = [
        ("violet", "星紫", MetaSelfStyle.violet),
        ("ink", "钛墨", MetaSelfStyle.ink),
        ("amber", "琥珀", MetaSelfStyle.amber),
        ("mint", "冰青", MetaSelfStyle.mint),
        ("coral", "珊瑚", MetaSelfStyle.coral),
        ("dataPink", "霓粉", MetaSelfStyle.dataPink),
        ("info", "湛蓝", MetaSelfStyle.info),
    ]

    static let eyes: [(id: String, label: String)] = [
        ("happy", "笑眼"),
        ("dot", "圆点"),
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
        colors.first(where: { $0.id == id })?.color ?? MetaSelfStyle.violet
    }
}

struct DotAvatarView: View {
    let shape: String
    let colorId: String
    let eyes: String
    let accessory: String
    var status: String? = nil
    var size: CGFloat = 44

    @Environment(\.colorScheme) private var colorScheme
    @State private var pulse = false

    init(profile: DotProfile, size: CGFloat = 44, showStatus: Bool = false) {
        self.shape = profile.shape
        self.colorId = profile.color
        self.eyes = profile.eyes
        self.accessory = profile.accessory
        self.status = showStatus ? profile.status : nil
        self.size = size
    }

    init(shape: String, colorId: String, eyes: String, accessory: String, status: String? = nil, size: CGFloat = 44) {
        self.shape = shape
        self.colorId = colorId
        self.eyes = eyes
        self.accessory = accessory
        self.status = status
        self.size = size
    }

    private var tint: Color { DotAppearanceCatalog.color(for: colorId) }
    private var faceColor: Color {
        if colorId == "ink" {
            return colorScheme == .dark ? .black : .white
        }
        return .white
    }

    var body: some View {
        ZStack {
            // Subtle ambient glow
            Circle()
                .fill(tint.opacity(status == "working" ? (pulse ? 0.34 : 0.14) : 0.16))
                .frame(width: size * 1.15, height: size * 1.15)
                .blur(radius: size * 0.16)

            Canvas { ctx, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let bodyPath = bodyShapePath(in: CGRect(x: 0, y: 0, width: w, height: h))

                // Soft gradient fill
                let gradient = Gradient(colors: [
                    tint.opacity(0.95),
                    tint.opacity(0.76),
                ])
                ctx.fill(
                    bodyPath,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: w * 0.25, y: h * 0.15),
                        endPoint: CGPoint(x: w * 0.8, y: h * 0.9)
                    )
                )

                // Crisp subtle specular rim
                ctx.stroke(bodyPath, with: .color(.white.opacity(colorScheme == .dark ? 0.24 : 0.38)), lineWidth: max(1, w * 0.028))

                // Accessories behind/above
                if accessory == "halo" {
                    let haloRect = CGRect(x: w * 0.28, y: h * 0.04, width: w * 0.44, height: h * 0.11)
                    ctx.stroke(Path(ellipseIn: haloRect), with: .color(MetaSelfStyle.amber), lineWidth: max(1.4, w * 0.045))
                }

                if accessory == "headphones" {
                    var band = Path()
                    band.addArc(center: CGPoint(x: w * 0.5, y: h * 0.48), radius: w * 0.41, startAngle: .degrees(190), endAngle: .degrees(350), clockwise: false)
                    ctx.stroke(band, with: .color(MetaSelfStyle.ink.opacity(0.88)), style: StrokeStyle(lineWidth: max(1.8, w * 0.065), lineCap: .round))
                    let leftCup = CGRect(x: w * 0.06, y: h * 0.38, width: w * 0.13, height: h * 0.24)
                    let rightCup = CGRect(x: w * 0.81, y: h * 0.38, width: w * 0.13, height: h * 0.24)
                    ctx.fill(Path(roundedRect: leftCup, cornerRadius: w * 0.05), with: .color(MetaSelfStyle.ink.opacity(0.92)))
                    ctx.fill(Path(roundedRect: rightCup, cornerRadius: w * 0.05), with: .color(MetaSelfStyle.ink.opacity(0.92)))
                }

                // Eyes
                drawEyes(ctx: &ctx, w: w, h: h)

                // Front eyewear accessories
                if accessory == "glasses" {
                    let lw = max(1.2, w * 0.038)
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

            if let status {
                Circle()
                    .fill(statusColor(status))
                    .frame(width: max(8, size * 0.24), height: max(8, size * 0.24))
                    .overlay(
                        Circle()
                            .stroke(MetaSelfStyle.background, lineWidth: max(1.5, size * 0.05))
                    )
                    .offset(x: size * 0.35, y: size * 0.35)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            if status == "working" {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
        .onChange(of: status) { _, next in
            if next == "working" {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            } else {
                pulse = false
            }
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "working": MetaSelfStyle.amber
        case "waiting_approval": MetaSelfStyle.hardwareRed
        default: MetaSelfStyle.mint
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
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 5, inner: w * 0.28, outer: w * 0.38)
        case "clover":
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 4, inner: w * 0.25, outer: w * 0.38)
        default: // "cloud" — matches ChatGPT Dots iconic 7-lobe puffball
            return scallopedPath(center: CGPoint(x: w * 0.5, y: h * 0.52), lobes: 7, inner: w * 0.30, outer: w * 0.37)
        }
    }

    private func scallopedPath(center: CGPoint, lobes: Int, inner: CGFloat, outer: CGFloat) -> Path {
        var path = Path()
        let steps = lobes * 12
        for i in 0...steps {
            let theta = (CGFloat(i) / CGFloat(steps)) * .pi * 2 - .pi / 2
            let wave = (cos(theta * CGFloat(lobes)) + 1) * 0.5
            let r = inner + (outer - inner) * wave
            let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private func drawEyes(ctx: inout GraphicsContext, w: CGFloat, h: CGFloat) {
        guard accessory != "shades" else { return }
        let lw = max(1.6, w * 0.068)
        let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)

        switch eyes {
        case "dot":
            let r = w * 0.048
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.36 - r, y: h * 0.46 - r, width: r * 2, height: r * 2)), with: .color(faceColor))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.60 - r, y: h * 0.43 - r, width: r * 2, height: r * 2)), with: .color(faceColor))
        case "calm":
            var left = Path()
            left.move(to: CGPoint(x: w * 0.33, y: h * 0.46))
            left.addLine(to: CGPoint(x: w * 0.45, y: h * 0.44))
            var right = Path()
            right.move(to: CGPoint(x: w * 0.55, y: h * 0.43))
            right.addLine(to: CGPoint(x: w * 0.67, y: h * 0.41))
            ctx.stroke(left, with: .color(faceColor), style: style)
            ctx.stroke(right, with: .color(faceColor), style: style)
        case "wink":
            var left = Path()
            left.move(to: CGPoint(x: w * 0.33, y: h * 0.47))
            left.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.45), control: CGPoint(x: w * 0.39, y: h * 0.39))
            ctx.stroke(left, with: .color(faceColor), style: style)
            let r = w * 0.045
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.61 - r, y: h * 0.43 - r, width: r * 2, height: r * 2)), with: .color(faceColor))
        case "star":
            let lStar = scallopedPath(center: CGPoint(x: w * 0.39, y: h * 0.45), lobes: 4, inner: w * 0.025, outer: w * 0.068)
            let rStar = scallopedPath(center: CGPoint(x: w * 0.61, y: h * 0.42), lobes: 4, inner: w * 0.025, outer: w * 0.068)
            ctx.fill(lStar, with: .color(faceColor))
            ctx.fill(rStar, with: .color(faceColor))
        default: // "happy" — slightly tilted ^ ^ matching reference icon
            var left = Path()
            left.move(to: CGPoint(x: w * 0.33, y: h * 0.47))
            left.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.45), control: CGPoint(x: w * 0.39, y: h * 0.38))
            var right = Path()
            right.move(to: CGPoint(x: w * 0.54, y: h * 0.44))
            right.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.42), control: CGPoint(x: w * 0.60, y: h * 0.35))
            ctx.stroke(left, with: .color(faceColor), style: style)
            ctx.stroke(right, with: .color(faceColor), style: style)
        }
    }
}
