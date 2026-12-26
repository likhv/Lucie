import SwiftUI

/// The Pomodoro state of the input bar: a duration (hours:minutes) adjustable
/// with −/+ or presets, and a Start button that hands the duration back.
/// Rendered inside the composer's glass.
struct PomodoroWidget: View {
    var onClose: () -> Void
    /// Called with the chosen duration in minutes when Start is tapped.
    var onStart: (Int) -> Void = { _ in }

    /// Chosen duration in minutes.
    @State private var minutes = 30

    private static let step = 5
    private static let range = 5...(12 * 60)
    private static let presets: [(label: LocalizedStringKey, minutes: Int)] = [
        ("10m", 10), ("20m", 20), ("30m", 30), ("1h", 60),
    ]

    var body: some View {
        WidgetLayout(
            title: Text("Pomodoro"),
            closeLabel: "Close Pomodoro",
            action: WidgetAction("Start") { onStart(minutes) },
            onClose: onClose
        ) {
            VStack(spacing: 0) {
                durationPicker
                presetRow
            }
            .padding(.bottom, 16)
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }

    // MARK: Setup

    private var durationPicker: some View {
        HStack {
            stepButton(.minus, label: "Decrease") { minutes = max(minutes - Self.step, Self.range.lowerBound) }
            Spacer(minLength: 0)
            Text(String(format: "%02d:%02d", minutes / 60, minutes % 60))
                .font(.system(size: 76, weight: .regular).monospacedDigit())
                .foregroundStyle(.primary)
                .contentTransition(.numericText(value: Double(minutes)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityLabel(Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide)))
            Spacer(minLength: 0)
            stepButton(.plus, label: "Increase") { minutes = min(minutes + Self.step, Self.range.upperBound) }
        }
        .padding(.horizontal, 12)
    }

    private func stepButton(_ icon: Lucide, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Label { Text(label) } icon: { LucideImage(icon, size: 28) }
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }

    private var presetRow: some View {
        HStack(spacing: 4) {
            ForEach(Self.presets, id: \.minutes) { preset in
                Button {
                    withAnimation(.snappy) { minutes = preset.minutes }
                } label: {
                    Text(preset.label)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(.widgetSurface, in: .rect(cornerRadius: 12, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    PomodoroWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: Composer.widgetCornerRadius))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
