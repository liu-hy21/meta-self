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

/// 全项目唯一的动效规范，保证「同一类变化，同一种手感」：
/// - `standard`：所有状态变化（Tab 滑块、模式切换、加载完成显现、卡片增减）共用，与 TactileSlidingTabs 一致。
/// - 按压反馈由 `MetaSelfHomePressStyle` 统一提供，不在业务页重复实现。
/// 开启「减弱动态效果」时降级为极短淡入淡出，不做位移与缩放。
enum MetaSelfMotion {
    static let standard: Animation = .spring(response: 0.26, dampingFraction: 0.84)
    static let reduced: Animation = .easeOut(duration: 0.12)
}

private struct MetaSelfAnimationModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? MetaSelfMotion.reduced : MetaSelfMotion.standard, value: value)
    }
}

extension View {
    /// 当 `value` 变化时使用统一动效（等价于 Tab 滑块的弹簧）。
    func metaselfAnimation<Value: Equatable>(value: Value) -> some View {
        modifier(MetaSelfAnimationModifier(value: value))
    }

    /// 「加载中 → 内容」统一为淡入淡出，避免内容突然蹦出或先闪一下转圈。
    func metaselfReveal() -> some View {
        transition(.opacity)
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
    }
}
