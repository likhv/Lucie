import SwiftUI

/// The weight check-in state of the input bar: a wheel of weights in 0.5 steps
/// and a "Check-in" button. Rendered inside the composer's glass.
struct WeightCheckInWidget: View {
    var onClose: () -> Void
    var onCheckIn: (Double) -> Void = { _ in }

    /// The value centered in the wheel. Optional because that's what
    /// `scrollPosition(id:)` binds to; it's only nil mid-layout.
    @State private var selection: Double?
    /// Bumped when Check-in is tapped to play a firmer haptic.
    @State private var checkInCount = 0

    private let initialWeight: Double

    init(initialWeight: Double = 65.5, onClose: @escaping () -> Void, onCheckIn: @escaping (Double) -> Void = { _ in }) {
        self.initialWeight = initialWeight
        self.onClose = onClose
        self.onCheckIn = onCheckIn
    }

    /// Heaviest first, so scrolling down lowers the value (66.0 sits above 65.5).
    private static let values: [Double] = Array(stride(from: 250.0, through: 20.0, by: -0.5))
    private static let rowHeight: CGFloat = 56
    private static let visibleRows: CGFloat = 3

    var body: some View {
        VStack(spacing: 12) {
            header
            wheel
            checkInButton
        }
        .padding(10)
        .sensoryFeedback(.selection, trigger: selection)
        .sensoryFeedback(.impact(weight: .medium), trigger: checkInCount)
    }

    // MARK: Header

    private var header: some View {
        Text("Weight")
            .font(.headline)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .overlay(alignment: .trailing) {
                WidgetCircleButton(.x, title: "Close Weight Check-in", action: onClose)
            }
    }

    // MARK: Wheel

    private var wheel: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Self.values, id: \.self) { value in
                    let isSelected = value == selection
                    Text(value, format: .number.precision(.fractionLength(1)))
                        .font(.system(.title, design: .rounded, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                        .scaleEffect(isSelected ? 1 : 0.9)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.rowHeight)
                        .animation(.snappy(duration: 0.2), value: isSelected)
                }
            }
            .scrollTargetLayout()
        }
        // The dark capsule stays put; values scroll through it.
        .background {
            Capsule()
                .fill(.black.opacity(0.8))
                .frame(height: Self.rowHeight)
        }
        // One empty row above and below, so the ends can reach the center.
        .contentMargins(.vertical, Self.rowHeight, for: .scrollContent)
        .scrollPosition(id: $selection, anchor: .center)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .frame(height: Self.rowHeight * Self.visibleRows)
        .onAppear { selection = initialWeight }
        .accessibilityElement()
        .accessibilityLabel("Weight")
        .accessibilityValue(Text(selection ?? initialWeight, format: .number.precision(.fractionLength(1))))
        .accessibilityAdjustableAction { direction in
            let current = selection ?? initialWeight
            switch direction {
            case .increment: selection = min(current + 0.5, Self.values.first ?? current)
            case .decrement: selection = max(current - 0.5, Self.values.last ?? current)
            @unknown default: break
            }
        }
    }

    // MARK: Check-in

    private var checkInButton: some View {
        Button {
            checkInCount += 1
            onCheckIn(selection ?? initialWeight)
        } label: {
            Text("Check-in")
                .font(.headline)
                .foregroundStyle(Color(.userBubbleText))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color(.userBubble), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    WeightCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
