import SwiftUI

/// The dark round icon button used in widget headers (close, more…).
struct WidgetCircleButton: View {
    let icon: Lucide
    let title: LocalizedStringKey
    var action: () -> Void

    init(_ icon: Lucide, title: LocalizedStringKey, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { LucideImage(icon, size: 20) }
                .labelStyle(.iconOnly)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.black.opacity(0.8), in: .circle)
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
        title
            .font(.headline)
            .lineLimit(1)
            // Keep clear of the close button on both sides so the title stays centered.
            .padding(.horizontal, 48)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .overlay(alignment: .trailing) {
                WidgetCircleButton(.x, title: closeLabel, action: onClose)
            }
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

extension ShapeStyle where Self == Color {
    /// Subtle recessed fill used inside widgets (wheel selection, preset chips).
    static var widgetSurface: Color { .black.opacity(0.2) }
}
