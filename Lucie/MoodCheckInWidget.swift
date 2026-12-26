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
            MoodBlossom3DView(valence: valence)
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

// MARK: - Blossom

/// A glowing shape that's spiky and cool-toned when unpleasant, a plain circle
/// at neutral, and a soft warm flower when pleasant. Slowly rotates.
/// Also shown on the Brain screen's mood card.
struct MoodBlossom: View {
    let valence: Double
    /// Strength of the soft glow behind the shape.
    var glowOpacity: Double = 0.6

    var body: some View {
        let color = Self.color(for: valence)
        TimelineView(.animation) { context in
            let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) * 6)
            ZStack {
                // Soft glow behind the shape.
                BlossomShape(valence: valence)
                    .fill(color.opacity(glowOpacity))
                    .blur(radius: 24)
                BlossomShape(valence: valence)
                    .fill(
                        RadialGradient(
                            colors: [color.mix(with: .white, by: 0.3), color],
                            center: .center,
                            startRadius: 0,
                            endRadius: 85
                        )
                    )
            }
            .rotationEffect(angle)
        }
    }

    /// Pastels keyed to the app's light-blue accent (`userBubble`, #A9D3FF),
    /// which is the neutral middle: lavender → periwinkle → accent blue →
    /// aqua → butter → peach. All share the accent's lightness, so the scale
    /// sits with the Check-in button instead of fighting it.
    static func color(for valence: Double) -> Color {
        let stops: [Color] = [
            Color(red: 0.75, green: 0.64, blue: 1.00), // #BFA3FF lavender
            Color(red: 0.69, green: 0.71, blue: 1.00), // #B0B5FF periwinkle
            Color(red: 0.67, green: 0.77, blue: 1.00), // #ABC4FF
            Color(.userBubble),                         // #A9D3FF accent (neutral)
            Color(red: 0.64, green: 0.89, blue: 0.94), // #A3E3F0 aqua
            Color(red: 1.00, green: 0.89, blue: 0.64), // #FFE3A3 butter
            Color(red: 1.00, green: 0.76, blue: 0.64), // #FFC2A3 peach
        ]
        let position = min(max(valence, 0), 1) * Double(stops.count - 1)
        let lower = min(Int(position), stops.count - 2)
        return stops[lower].mix(with: stops[lower + 1], by: position - Double(lower))
    }
}

/// A closed polar curve r(θ) = R · (1 + a · wave(nθ)). Away from neutral the
/// amplitude grows: sharp star points on the unpleasant side, fewer round petals
/// on the pleasant side. At neutral the amplitude is zero, so the switch in
/// petal count never shows.
private struct BlossomShape: Shape {
    var valence: Double

    var animatableData: Double {
        get { valence }
        set { valence = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let distance = abs(valence - 0.5) * 2 // 0 at neutral, 1 at either end
        let isPleasant = valence >= 0.5
        let petals = isPleasant ? 6.0 : 10.0
        let amplitude = distance * (isPleasant ? 0.16 : 0.22)
        let radius = min(rect.width, rect.height) / 2 / (1 + amplitude)

        var path = Path()
        let steps = 360
        for step in 0...steps {
            let theta = Double(step) / Double(steps) * 2 * .pi
            let r: Double
            if isPleasant {
                // Smooth cosine petals.
                r = radius * (1 + amplitude * cos(petals * theta))
            } else {
                // A star with straight sides: each sample lies on the line between
                // an outer tip and the neighboring inner notch. Blended with the
                // circle by `distance`, so it eases out of the neutral circle.
                let segment = .pi / petals
                let index = (theta / segment).rounded(.down)
                let a0 = index * segment, a1 = a0 + segment
                let isTipFirst = Int(index) % 2 == 0
                let outer = radius * (1 + amplitude), inner = radius * (1 - amplitude)
                let r0 = isTipFirst ? outer : inner, r1 = isTipFirst ? inner : outer
                // Polar form of the line through (a0, r0) and (a1, r1).
                let line = r0 * r1 * sin(segment) / (r0 * sin(theta - a0) + r1 * sin(a1 - theta))
                r = radius * (1 - distance) + line * distance
            }
            let point = CGPoint(x: center.x + r * cos(theta), y: center.y + r * sin(theta))
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

#Preview {
    MoodCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: Composer.widgetCornerRadius))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
