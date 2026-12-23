import SwiftUI

extension View {
    /// Plays a light haptic tap whenever this button (or any tappable view) is tapped.
    /// Uses a simultaneous gesture, so the view's own action still runs as usual.
    func hapticTap(_ feedback: SensoryFeedback = .impact(weight: .light)) -> some View {
        modifier(HapticTapModifier(feedback: feedback))
    }

    /// A barely-there haptic for each character typed or deleted in `text`.
    /// Skips bulk changes (paste, clearing after send) so it only ticks while typing.
    func typingHaptic(for text: String) -> some View {
        sensoryFeedback(.impact(flexibility: .soft, intensity: 0.25), trigger: text) { old, new in
            abs(new.count - old.count) == 1
        }
    }
}

private struct HapticTapModifier: ViewModifier {
    let feedback: SensoryFeedback
    @State private var tapCount = 0

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(TapGesture().onEnded { tapCount += 1 })
            .sensoryFeedback(feedback, trigger: tapCount)
    }
}
