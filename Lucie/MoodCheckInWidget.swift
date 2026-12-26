import SwiftUI

/// How the user feels, on the seven-step scale from Very Unpleasant to Very Pleasant.
enum Mood: Int, CaseIterable, Identifiable {
    case veryUnpleasant, unpleasant, slightlyUnpleasant, neutral, slightlyPleasant, pleasant, veryPleasant

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .veryUnpleasant: "Very Unpleasant"
        case .unpleasant: "Unpleasant"
        case .slightlyUnpleasant: "Slightly Unpleasant"
        case .neutral: "Neutral"
        case .slightlyPleasant: "Slightly Pleasant"
        case .pleasant: "Pleasant"
        case .veryPleasant: "Very Pleasant"
        }
    }

    /// The mood for a slider position in 0...1.
    init(valence: Double) {
        let index = Int((valence * Double(Self.allCases.count)).rounded(.down))
        self = Self(rawValue: min(max(index, 0), Self.allCases.count - 1)) ?? .neutral
    }
}

/// The mood check-in state of the input bar: a blossom that changes shape and
/// color as a slider moves from unpleasant to pleasant, and a "Check-in" button.
/// Rendered inside the composer's glass.
struct MoodCheckInWidget: View {
    var onClose: () -> Void
    var onCheckIn: (Mood) -> Void = { _ in }

    /// Slider position: 0 is very unpleasant, 1 very pleasant.
    @State private var valence = 0.5

    private var mood: Mood { Mood(valence: valence) }

    var body: some View {
        WidgetLayout(
            title: Text("How are you feeling?"),
            closeLabel: "Close Mood Check-in",
            action: WidgetAction("Check-in") { onCheckIn(mood) },
            onClose: onClose
        ) {
            MoodBlossom(valence: valence)
                .frame(width: 170, height: 170)
                .accessibilityHidden(true)
                .padding(.top, 24)

            // Each mood is its own view, so the old title blurs out while the
            // new one blurs in (instead of the text reflowing in place).
            ZStack {
                Text(mood.title)
                    .font(.title2.weight(.semibold))
                    .id(mood)
                    .transition(.blurReplace)
            }
            .frame(maxWidth: .infinity)
            .animation(.smooth(duration: 0.3), value: mood)

            MoodSlider(value: $valence)
                .accessibilityLabel("Mood")
                .accessibilityValue(Text(mood.title))
//                .padding(.bottom, 24)
        }
        // A tick each time the slider crosses into another mood.
        .sensoryFeedback(.selection, trigger: mood)
    }
}

// MARK: - Slider

/// A thick gray capsule track with a white round thumb inset inside it.
/// Drag anywhere on the track (or tap) to move the thumb.
private struct MoodSlider: View {
    @Binding var value: Double

    private static let height: CGFloat = 40
    private static let inset: CGFloat = 3
    private static var thumbSize: CGFloat { height - inset * 2 }

    var body: some View {
        GeometryReader { proxy in
            // The thumb's center travels between these two x positions.
            let minX = Self.inset + Self.thumbSize / 2
            let travel = max(proxy.size.width - minX * 2, 1)

            ZStack(alignment: .leading) {
                // Same fill as the header's close button.
                Capsule()
                    .fill(.black.opacity(0.8))
                Circle()
                    .fill(.white)
                    .frame(width: Self.thumbSize, height: Self.thumbSize)
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    .offset(x: minX - Self.thumbSize / 2 + travel * value)
            }
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        value = min(max((drag.location.x - minX) / travel, 0), 1)
                    }
            )
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityAdjustableAction { direction in
            // One mood per step.
            let step = 1 / Double(Mood.allCases.count)
            switch direction {
            case .increment: value = min(value + step, 1)
            case .decrement: value = max(value - step, 0)
            @unknown default: break
            }
        }
    }
}

#Preview {
    MoodCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: Composer.widgetCornerRadius))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
