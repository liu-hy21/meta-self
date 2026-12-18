import SwiftUI
import UIKit

@MainActor
enum MetaSelfHaptics {
    private static let lightGenerator: UIImpactFeedbackGenerator = {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        return gen
    }()

    private static var lastLightFiredAt: TimeInterval = 0

    static func lightImpact(debounce: TimeInterval = 0.14) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastLightFiredAt >= debounce else { return }
        lastLightFiredAt = now
        lightGenerator.prepare()
        lightGenerator.impactOccurred()
        lightGenerator.prepare()
    }
}

struct MetaSelfHomePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.90 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.968 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.74),
                value: configuration.isPressed
            )
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    MetaSelfHaptics.lightImpact()
                }
            }
            .simultaneousGesture(
                TapGesture().onEnded {
                    MetaSelfHaptics.lightImpact()
                }
            )
    }
}
