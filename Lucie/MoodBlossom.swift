import SwiftUI
import simd

/// The mood blossom: soft petals for pleasant moods, a straight-sided star
/// for unpleasant ones, a plain circle at neutral. It looks like an inflated
/// pillow with a slowly flowing gradient, but it's drawn entirely in 2D by
/// one Metal shader (`moodBlossom` in `MoodBlossomShader.metal`), so it's
/// cheap and appears instantly.
/// Used by the mood check-in widget and the Brain screen's mood card.
struct MoodBlossom: View {
    /// 0 = very unpleasant, 0.5 = neutral, 1 = very pleasant.
    let valence: Double

    var body: some View {
        let palette = MoodGlowPalette.colors(for: valence)
        let valence = Float(valence)

        TimelineView(.animation) { context in
            let time = Float(context.date.timeIntervalSince(Self.start))
            Rectangle()
                .visualEffect { content, proxy in
                    content.colorEffect(ShaderLibrary.moodBlossom(
                        .float2(proxy.size),
                        .float(time),
                        .float(valence),
                        .float3(palette.top.x, palette.top.y, palette.top.z),
                        .float3(palette.mid.x, palette.mid.y, palette.mid.z),
                        .float3(palette.bottom.x, palette.bottom.y, palette.bottom.z)
                    ))
                }
                // The shader clock advances every frame on its own; never let
                // an animation from a parent view interpolate it (that would
                // make the spin lag and stall).
                .transaction { $0.animation = nil }
        }
    }

    /// Shared animation clock origin; keeps `time` small for float precision.
    private static let start = Date()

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

// MARK: - Glow palette

/// Three-tone gradients for the blossom (cool top, pale band, warm bottom),
/// following the same mood progression as `MoodBlossom.color(for:)`.
enum MoodGlowPalette {
    typealias Stop = (top: SIMD3<Float>, mid: SIMD3<Float>, bottom: SIMD3<Float>)

    /// Built from the app's pastel mood scale (`MoodBlossom.color(for:)`):
    /// `top` is a slightly richer take on the pastel, `mid` a lighter but
    /// still clearly tinted version of it (never near-white), and `bottom`
    /// a gentle neighboring hue for soft variety.
    private static let stops: [Stop] = [
        ([0.70, 0.58, 0.98], [0.85, 0.76, 1.00], [0.90, 0.74, 0.98]), // #BFA3FF lavender
        ([0.62, 0.64, 0.98], [0.80, 0.81, 1.00], [0.80, 0.70, 1.00]), // #B0B5FF periwinkle
        ([0.60, 0.71, 0.98], [0.78, 0.86, 1.00], [0.74, 0.72, 1.00]), // #ABC4FF
        ([0.58, 0.76, 0.98], [0.76, 0.88, 1.00], [0.76, 0.78, 1.00]), // #A9D3FF accent (neutral)
        ([0.55, 0.83, 0.91], [0.76, 0.95, 0.96], [0.72, 0.85, 1.00]), // #A3E3F0 aqua
        ([1.00, 0.82, 0.55], [1.00, 0.93, 0.74], [1.00, 0.78, 0.66]), // #FFE3A3 butter
        ([1.00, 0.70, 0.57], [1.00, 0.85, 0.76], [1.00, 0.78, 0.80]), // #FFC2A3 peach
    ]

    static func colors(for valence: Double) -> Stop {
        let position = Float(min(max(valence, 0), 1)) * Float(stops.count - 1)
        let lower = min(Int(position), stops.count - 2)
        let t = SIMD3<Float>(repeating: position - Float(lower))
        let a = stops[lower], b = stops[lower + 1]
        return (simd_mix(a.top, b.top, t), simd_mix(a.mid, b.mid, t), simd_mix(a.bottom, b.bottom, t))
    }
}

// MARK: - Preview

private struct MoodBlossomPreview: View {
    @State private var valence = 0.8

    var body: some View {
        VStack(spacing: 24) {
            MoodBlossom(valence: valence)
                .frame(width: 300, height: 300)

            VStack(spacing: 8) {
                Slider(value: $valence, in: 0...1)
                HStack {
                    Text("Unpleasant")
                    Spacer()
                    Text(valence, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit()
                    Spacer()
                    Text("Pleasant")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.07))
    }
}

#Preview("Interactive") {
    MoodBlossomPreview()
        .preferredColorScheme(.dark)
}

#Preview("Valences") {
    VStack(spacing: 24) {
        ForEach([0.0, 0.5, 1.0], id: \.self) { valence in
            MoodBlossom(valence: valence)
                .frame(width: 200, height: 200)
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(white: 0.07))
    .preferredColorScheme(.dark)
}

#Preview("Mood Widget") {
    // Shown the way the composer presents it: in its glass, at the bottom.
    MoodCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: 40))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}

#Preview("Brain") {
    NavigationStack {
        BrainView()
    }
    .preferredColorScheme(.dark)
}
