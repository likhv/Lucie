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
