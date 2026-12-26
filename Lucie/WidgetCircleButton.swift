import SwiftUI

/// The dark round icon button used in widget headers (close, more…).
struct WidgetCircleButton: View {
    let icon: Lucide
    let title: LocalizedStringKey
    /// Circle fill. Defaults to the semi-transparent black used on the
    /// composer's glass; pass another fill for other surfaces.
    var fill: Color
    var action: () -> Void

    init(_ icon: Lucide, title: LocalizedStringKey, fill: Color = .black.opacity(0.8), action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.fill = fill
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { LucideImage(icon, size: 20) }
                .labelStyle(.iconOnly)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(fill, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
    }
}

/// Widget header: a centered title with the close button pinned to the trailing edge.
struct WidgetHeader: View {
    let title: Text
    let closeLabel: LocalizedStringKey
    var onClose: () -> Void

    var body: some View {
        HStack {
            title
                .font(.headline)
                .lineLimit(1)
            // Keep clear of the close button on both sides so the title stays centered.
                .padding(.horizontal, 12)
//                .frame(maxWidth: .infinity)
                .frame(height: 40)
            Spacer()
            WidgetCircleButton(.x, title: closeLabel, action: onClose)
        }
//            .overlay(alignment: .trailing) {
//                WidgetCircleButton(.x, title: closeLabel, action: onClose)
//            }
    }
}

/// The full-width light-blue action at the bottom of a widget (Check-in, Start, Submit).
struct WidgetPrimaryButton: View {
    let title: LocalizedStringKey
    var action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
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

/// The call to action at the bottom of a widget.
struct WidgetAction {
    let title: LocalizedStringKey
    var isEnabled = true
    let perform: () -> Void

    init(_ title: LocalizedStringKey, isEnabled: Bool = true, perform: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.perform = perform
    }
}

/// The standard layout every bar widget is built on: header (title + close
/// button), the widget's own content in the middle, and the CTA below.
/// It owns the padding, spacing and CTA haptic, so widgets only provide their
/// central part.
struct WidgetLayout<Content: View>: View {
    let title: Text
    let closeLabel: LocalizedStringKey
    let action: WidgetAction
    var onClose: () -> Void
    @ViewBuilder var content: Content

    /// Bumped on every CTA tap to play a firmer haptic.
    @State private var actionCount = 0
    /// Drives the staggered entrance of header, content and CTA.
    @State private var isRevealed = false

    var body: some View {
        VStack(spacing: 20) {
            WidgetHeader(title: title, closeLabel: closeLabel, onClose: onClose)
                .widgetReveal(isRevealed, step: 0)

            content
                .widgetReveal(isRevealed, step: 1)

            WidgetPrimaryButton(action.title) {
                actionCount += 1
                action.perform()
            }
            .opacity(action.isEnabled ? 1 : 0.4)
            .disabled(!action.isEnabled)
            .widgetReveal(isRevealed, step: 2)
        }
        .padding(.widget)
        .sensoryFeedback(.impact(weight: .medium), trigger: actionCount)
        // Start hidden, then reveal from `.task`, which runs after the hidden
        // state has rendered (flipping it in `onAppear` would skip the animation).
        .onAppear { isRevealed = false }
        .task { isRevealed = true }
    }
}

extension View {
    /// Fades, lifts and un-blurs a widget section into place, `step` sections
    /// after the first, once the bar's resize spring is mostly done.
    func widgetReveal(_ isRevealed: Bool, step: Int) -> some View {
        self
            .opacity(isRevealed ? 1 : 0)
            .offset(y: isRevealed ? 0 : 14)
            .blur(radius: isRevealed ? 0 : 6)
            .animation(
                .bouncy(duration: 0.45, extraBounce: 0.1).delay(0.12 + Double(step) * 0.07),
                value: isRevealed
            )
    }
}

extension EdgeInsets {
    /// Inner padding between a widget's content and the composer's glass edge.
    static let widget = EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
}

extension ShapeStyle where Self == Color {
    /// Subtle recessed fill used inside widgets (wheel selection, preset chips).
    static var widgetSurface: Color { .black.opacity(0.2) }
}
// MARK: - Previews

private extension View {
    /// Shows a widget the way the composer does: in its glass, at the bottom.
    func widgetPreview() -> some View {
        self
            .glassEffect(.regular, in: .rect(cornerRadius: 40))
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .preferredColorScheme(.dark)
    }
}

#Preview("Layout") {
    WidgetLayout(
        title: Text("Widget"),
        closeLabel: "Close",
        action: WidgetAction("Action") {},
        onClose: {}
    ) {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(.widgetSurface)
            .frame(height: 160)
            .overlay { Text("Content").foregroundStyle(.secondary) }
    }
    .widgetPreview()
}

#Preview("To-do") { TodoWidget(onClose: {}).widgetPreview() }
#Preview("Pomodoro") { PomodoroWidget(onClose: {}).widgetPreview() }
#Preview("Weight") { WeightCheckInWidget(onClose: {}).widgetPreview() }
#Preview("Mood") { MoodCheckInWidget(onClose: {}).widgetPreview() }
#Preview("Meal") { MealCheckInWidget(onClose: {}).widgetPreview() }

