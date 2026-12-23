import SwiftUI

/// The Pomodoro state of the input bar: a duration (hours:minutes) adjustable
/// with −/+ or presets, and a Start button that runs a countdown.
/// Rendered inside the composer's glass.
struct PomodoroWidget: View {
    var onClose: () -> Void

    /// Chosen duration in minutes.
    @State private var minutes = 30
    /// When the running countdown ends; nil while not running.
    @State private var endDate: Date?
    @State private var tapCount = 0

    private static let step = 5
    private static let range = 5...(12 * 60)
    private static let presets: [(label: LocalizedStringKey, minutes: Int)] = [
        ("10m", 10), ("20m", 20), ("30m", 30), ("1h", 60),
    ]

    var body: some View {
        VStack(spacing: 16) {
            WidgetHeader(title: Text("Pomodoro"), closeLabel: "Close Pomodoro", onClose: onClose)

            // The setup stays in the layout (just hidden) while running, so the
            // card keeps its size when switching to the countdown.
            ZStack {
                VStack(spacing: 16) {
                    durationPicker
                    presetRow
                }
                .opacity(endDate == nil ? 1 : 0)
                .allowsHitTesting(endDate == nil)
                .accessibilityHidden(endDate != nil)

                if let endDate {
                    countdown(until: endDate)
                }
            }

            WidgetPrimaryButton(endDate == nil ? "Start" : "Stop") {
                tapCount += 1
                withAnimation(.smooth(duration: 0.3)) {
                    endDate = endDate == nil ? .now.addingTimeInterval(Double(minutes) * 60) : nil
                }
            }
        }
        .padding(10)
        .sensoryFeedback(.selection, trigger: minutes)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
    }

    // MARK: Setup

    private var durationPicker: some View {
        HStack {
            stepButton(.minus, label: "Decrease") { minutes = max(minutes - Self.step, Self.range.lowerBound) }
            Spacer(minLength: 0)
            Text(String(format: "%02d:%02d", minutes / 60, minutes % 60))
                .font(.system(size: 76, weight: .regular).monospacedDigit())
                .foregroundStyle(.secondary)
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
        HStack(spacing: 8) {
            ForEach(Self.presets, id: \.minutes) { preset in
                Button {
                    withAnimation(.snappy) { minutes = preset.minutes }
                } label: {
                    Text(preset.label)
                        .font(.body.weight(.medium))
                        .foregroundStyle(minutes == preset.minutes ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(.widgetSurface, in: .rect(cornerRadius: 12, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Running

    private func countdown(until endDate: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(endDate.timeIntervalSince(context.date).rounded(.up)))
            Text(Self.format(seconds: remaining))
                .font(.system(size: 76, weight: .regular).monospacedDigit())
                .contentTransition(.numericText(countsDown: true))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .animation(.snappy, value: remaining)
                .onChange(of: remaining == 0) { _, finished in
                    if finished { withAnimation(.smooth) { self.endDate = nil } }
                }
        }
        .transition(.opacity)
    }

    /// "MM:SS" under an hour, "H:MM:SS" above.
    private static func format(seconds: Int) -> String {
        let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

#Preview {
    PomodoroWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
