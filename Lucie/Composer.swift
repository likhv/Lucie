import SwiftUI

/// The popups the composer can show above its input bar.
enum ComposerMenu {
    case attachments
    case widgets
}

/// The message input bar: attachments "+", text field, widgets and voice/send.
/// Owns the attachment and widget popups, which float just above the bar.
struct Composer: View {
    @Binding var text: String
    @Binding var activeMenu: ComposerMenu?
    var onSend: () -> Void
    var onSelectAttachment: (AttachmentOption) -> Void = { _ in }
    var onSelectWidget: (WidgetOption) -> Void = { _ in }

    @FocusState private var isFocused: Bool
    /// True once the placeholder has been tapped and the real text field is shown.
    @State private var isEditing = false
    /// Fades the text field in after it's inserted.
    @State private var isFieldVisible = false
    /// The one-line "Type a message…" placeholder. Hidden the moment it's tapped
    /// and shown again only after the bar has finished collapsing.
    @State private var isPlaceholderVisible = true
    /// Height of the button row (the bar's height when collapsed, minus padding).
    @State private var rowHeight: CGFloat = 36
    /// Bumped to play a light tap for any button in the composer or its popups.
    @State private var tapHapticCount = 0
    /// Bumped to play a slightly firmer tap when a message is sent.
    @State private var sendHapticCount = 0
    /// A widget currently shown in place of the message input, if any.
    @State private var activeWidget: WidgetOption?
    /// False until the glass has finished growing in at launch (see `body`).
    @State private var isContentShown = false

    /// Popups sit at a fixed height relative to their buttons, 12pt above where the
    /// collapsed bar's top edge would be — they don't move up when the field expands.
    private var popupLift: CGFloat { rowHeight + Self.barVerticalPadding * 2 + 12 }
    /// Solid (not vibrant/translucent) gray shared by the text field's prompt and
    /// the one-line placeholder, so both read exactly the same over the glass.
    private static let placeholderColor = Color(uiColor: .systemGray)
    /// Must match the input bar's vertical padding.
    private static let barVerticalPadding: CGFloat = 10

    var body: some View {
        content
            // At launch the system grows the Liquid Glass in with its own animation,
            // which SwiftUI's layout (and so the clip below) doesn't follow: the
            // content sits at full width while the glass is still small. Keep the
            // content hidden until the glass has settled, then fade it in.
            .opacity(isContentShown ? 1 : 0)
            .task {
                guard !isContentShown else { return }
                try? await Task.sleep(for: .seconds(0.35))
                withAnimation(.easeOut(duration: 0.25)) { isContentShown = true }
            }
            // Not `.interactive()`: its press wobble fought the resize animation.
            // Clip to the glass shape so content (e.g. during transitions) never
            // spills past the rounded edges.
            .clipShape(.rect(cornerRadius: cornerRadius))
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            .animation(.snappy, value: text.isEmpty)
            .sensoryFeedback(.impact(weight: .light), trigger: tapHapticCount)
            .sensoryFeedback(.impact(weight: .medium), trigger: sendHapticCount)
            // Inset more when idle; editing and widgets get the extra width.
            // The bar eases between the two widths.
            .padding(.horizontal, isIdle ? 24 : 12)
            .animation(.smooth(duration: 0.35), value: isIdle)
            // Popups are drawn outside the bar's bounds so they don't change its height.
            // They're attached outside the bar's padding, so they always sit a fixed
            // 12pt from the screen edge, whatever width the bar currently has.
            // Attachments grow from the "+" (leading); widgets from the grid button (trailing).
            .overlay(alignment: .bottomLeading) {
                if activeMenu == .attachments {
                    PopupMenu(items: AttachmentOption.allCases, onSelect: { playTapHaptic(); onSelectAttachment($0) }) { option in
                        LucideImage(option.icon, size: 22)
                    } title: { $0.title }
                    .popupPresentation(anchor: .bottomLeading, liftedBy: popupLift)
                    .padding(.leading, Self.popupEdgeInset)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if activeMenu == .widgets {
                    PopupMenu(
                        items: WidgetOption.allCases,
                        style: .large,
                        isEnabled: \.isAvailable,
                        onSelect: selectWidget
                    ) { widget in
                        // Accent-blue pictogram on a faint accent-tinted circle,
                        // like the voice button.
                        LucideImage(widget.icon, size: 22)
                            .foregroundStyle(Color(.switcherSelectedIcon)) // #8EC2FF
                            .frame(width: 40, height: 40)
                            .background(Color(.switcherSelectedIcon).opacity(0.15), in: .circle)
                            .accessibilityHidden(true)
                    } title: { $0.title }
                    .popupPresentation(anchor: .bottomTrailing, liftedBy: popupLift, cornerRadius: 34)
                    .padding(.trailing, Self.popupEdgeInset)
                }
            }
    }

    /// Distance between a popup and the screen edge.
    private static let popupEdgeInset: CGFloat = 12

    /// Expanded while editing or while there's a draft: field on top, buttons below.
    private var isExpanded: Bool { isEditing || !text.isEmpty }

    /// The collapsed, one-line message bar with no widget showing.
    private var isIdle: Bool { activeWidget == nil && !isExpanded }

    /// Fully rounded (half the collapsed bar's height) when idle, 26pt while
    /// the text field is expanded, and 32pt when showing a widget.
    private var cornerRadius: CGFloat {
        if activeWidget != nil { return Self.widgetCornerRadius }
        return isIdle ? rowHeight / 2 + Self.barVerticalPadding : 26
    }

    /// Corner radius of the bar while it shows a widget.
    static let widgetCornerRadius: CGFloat = 32

    /// The bar's current state: the regular message input, or a widget that
    /// temporarily takes its place. Both share the same glass shape, which springs
    /// between their sizes.
    @ViewBuilder
    private var content: some View {
        switch activeWidget {
        case .todoList:
            TodoWidget(onClose: closeWidget, onSubmit: { _ in closeWidget() })
                .transition(Self.barContentTransition)
        case .pomodoroTimer:
            PomodoroWidget(onClose: closeWidget, onStart: { _ in closeWidget() })
                .transition(Self.barContentTransition)
        case .mealCheckIn:
            MealCheckInWidget(onClose: closeWidget, onCapture: { _ in closeWidget() })
                .transition(Self.barContentTransition)
        case .weightCheckIn:
            WeightCheckInWidget(onClose: closeWidget, onCheckIn: { _ in closeWidget() })
                .transition(Self.barContentTransition)
        case .moodCheckIn:
            MoodCheckInWidget(onClose: closeWidget, onCheckIn: { _ in closeWidget() })
                .transition(Self.barContentTransition)
        // Unavailable widgets can't be selected, so they fall back to the input.
        case nil, .waterIntake, .sleepLog, .breathing, .medication, .workout, .journal, .gratitude:
            inputBar
                .transition(Self.barContentTransition)
        }
    }

    /// Spring used when the bar swaps between the input and a widget.
    private static let widgetSwapAnimation = Animation.bouncy(duration: 0.45, extraBounce: 0.12)
    /// Content cross-fade during a swap. The fades carry their own short
    /// animations so the outgoing content (e.g. the "Type a message…" label)
    /// is gone quickly instead of riding the bar's spring and lingering on top
    /// of the incoming widget. The incoming side waits for the outgoing fade.
    private static let barContentTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.1)),
        removal: .opacity.animation(.easeOut(duration: 0.1))
    )
    private func selectWidget(_ widget: WidgetOption) {
        playTapHaptic()
        onSelectWidget(widget)
        isFocused = false
        withAnimation(Self.widgetSwapAnimation) {
            activeMenu = nil
            activeWidget = widget
        }
    }

    private func closeWidget() {
        playTapHaptic()
        withAnimation(Self.widgetSwapAnimation) { activeWidget = nil }
    }

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isExpanded {
                // Explicit prompt so it uses the same color as the one-line
                // placeholder in the button row (the default prompt is dimmer).
                TextField(
                    "Type a message…",
                    text: $text,
                    prompt: Text("Type a message…").foregroundStyle(Self.placeholderColor),
                    axis: .vertical
                )
                    .lineLimit(1...5)
                    .focused($isFocused)
                    .submitLabel(.send)
                    .onSubmit(sendWithHaptic)
                    // A vertical-axis field inserts a newline on Return instead of
                    // submitting, so treat a typed newline as "Send".
                    .onChange(of: text) { old, new in
                        guard new.count == old.count + 1, new.last == "\n" else { return }
                        text.removeLast()
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = ""
                        } else {
                            sendWithHaptic()
                        }
                    }
                    .typingHaptic(for: text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Layout switches instantly (nothing slides); only the field fades in.
                    .opacity(isFieldVisible ? 1 : 0)
                    .onAppear {
                        // The field only exists once activated, so focus it as it
                        // appears to bring up the keyboard. Start fully transparent…
                        isFocused = true
                        isFieldVisible = false
                    }
                    .task {
                        // …and fade in once it's on screen. `.task` runs after the
                        // insertion has rendered, so the fade is actually visible.
                        withAnimation(.easeOut(duration: 0.25)) { isFieldVisible = true }
                    }
            }

            buttonRow
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, Self.barVerticalPadding)
        .onChange(of: isFocused) { _, focused in
            if focused {
                // Tapping into the field closes any open popup.
                if activeMenu != nil {
                    withAnimation(.bouncy) { activeMenu = nil }
                }
            } else if text.isEmpty {
                // Keyboard dismissed with nothing typed: collapse back to one line.
                collapse()
            }
        }
    }

    // MARK: Haptics

    /// Haptics are played from the bar itself (not each button), because some
    /// buttons — Send, popup rows — disappear the moment they're tapped.
    private func playTapHaptic() { tapHapticCount += 1 }

    private func sendWithHaptic() {
        guard !text.isEmpty else { return }
        sendHapticCount += 1
        onSend()
        // Dismiss the keyboard; once the draft is cleared, the unfocus
        // collapses the bar back to one line (see `onChange(of: isFocused)`).
        isFocused = false
    }

    /// Collapses in two steps so the text never slides with the shrinking bar:
    /// first the field fades out in place, then the shape springs back to one line
    /// (with a little bounce) while the placeholder fades back in.
    private func collapse() {
        withAnimation(.easeOut(duration: 0.15)) {
            isFieldVisible = false
        } completion: {
            // The user may have tapped back in or typed during the fade.
            guard !isFocused, text.isEmpty else {
                withAnimation(.easeOut(duration: 0.15)) { isFieldVisible = true }
                return
            }
            withAnimation(.bouncy(duration: 0.4, extraBounce: 0.15)) {
                isEditing = false
            }
            // Bring the one-line placeholder back once the bar's narrowing
            // (0.35s, see `isIdle`) is all but done, so it doesn't visibly slide,
            // without waiting for the spring's full settle. Skip it if the user
            // has started editing again in the meantime.
            Task {
                try? await Task.sleep(for: .seconds(0.25))
                guard !isExpanded else { return }
                isPlaceholderVisible = true
            }
        }
    }

    private var buttonRow: some View {
        HStack(alignment: .center, spacing: 4) {
            Button {
                playTapHaptic()
                toggle(.attachments)
            } label: {
                Label { Text("Add Attachment") } icon: { LucideImage(.plus, size: 24) }
            }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 36)
            .foregroundStyle(.primary)

            // Always in the row (so nothing around it shifts); hidden once activated.
            Button {
                playTapHaptic()
                activeMenu = nil
                isPlaceholderVisible = false
                isEditing = true
            } label: {
                Text("Type a message…")
                    .foregroundStyle(Self.placeholderColor)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .opacity(isPlaceholderVisible ? 1 : 0)
            // Vanish instantly on tap: otherwise it fades with the bar's widening
            // animation, sliding along while the real field's prompt fades in
            // above it. Fading back in is triggered by `collapse()` once the bar
            // has fully settled, so the label never moves while visible.
            .animation(isPlaceholderVisible ? .easeInOut(duration: 0.3) : nil, value: isPlaceholderVisible)
            .allowsHitTesting(!isExpanded)
            .accessibilityHidden(isExpanded)

            Button {
                playTapHaptic()
                // Widgets take over the bar, so put the keyboard away. With no draft,
                // losing focus also collapses the field (see `onChange(of: isFocused)`).
                isFocused = false
                toggle(.widgets)
            } label: {
                Label { Text("Widgets") } icon: { LucideImage(.layoutGrid, size: 22) }
            }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 36)
            .foregroundStyle(.primary)

            if text.isEmpty {
                Button {
                    playTapHaptic()
                } label: {
                    Label { Text("Voice") } icon: { LucideImage(.audioLines, size: 20) }
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(Color(.switcherSelectedIcon)) // #8EC2FF
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.25), in: .circle)
            } else {
                Button(action: sendWithHaptic) {
                    Label { Text("Send") } icon: { LucideImage(.arrowUp, size: 20) }
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(Color(.switcherSelectedIcon)) // #8EC2FF
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.25), in: .circle)
            }
        }
        .buttonStyle(.plain)
    }

    /// Opens the given popup (closing any other), or closes it if it's already open.
    /// Leaves the text field and keyboard as they are.
    private func toggle(_ menu: ComposerMenu) {
        // Extra bounce when the popup springs open.
        withAnimation(.bouncy(duration: 0.45, extraBounce: 0.1)) {
            activeMenu = activeMenu == menu ? nil : menu
        }
    }
}

// MARK: - Menu Options

enum AttachmentOption: String, CaseIterable, Identifiable {
    case camera
    case photoLibrary
    case files

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .camera: "Camera"
        case .photoLibrary: "Photo Library"
        case .files: "Files"
        }
    }

    var icon: Lucide {
        switch self {
        case .camera: .camera
        case .photoLibrary: .image
        case .files: .paperclip
        }
    }
}

/// Widgets offered by the grid button.
enum WidgetOption: String, CaseIterable, Identifiable {
    case todoList
    case mealCheckIn
    case weightCheckIn
    case moodCheckIn
    case pomodoroTimer
    // Not built yet: listed in the menu but inactive.
    case waterIntake
    case sleepLog
    case breathing
    case medication
    case workout
    case journal
    case gratitude

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .todoList: "To-do list"
        case .mealCheckIn: "Meal check-in"
        case .weightCheckIn: "Weight check-in"
        case .moodCheckIn: "Mood"
        case .pomodoroTimer: "Pomodoro"
        case .waterIntake: "Water intake"
        case .sleepLog: "Sleep log"
        case .breathing: "Breathing"
        case .medication: "Medication"
        case .workout: "Workout"
        case .journal: "Journal"
        case .gratitude: "Gratitude"
        }
    }

    /// Pictogram shown in the widgets menu.
    var icon: Lucide {
        switch self {
        case .todoList: .checkCheck
        case .mealCheckIn: .eggFried
        case .weightCheckIn: .feather
        case .moodCheckIn: .smile
        case .pomodoroTimer: .timer
        case .waterIntake: .droplet
        case .sleepLog: .moon
        case .breathing: .wind
        case .medication: .pill
        case .workout: .dumbbell
        case .journal: .bookOpen
        case .gratitude: .heart
        }
    }

    /// Whether the widget is implemented and can be opened from the menu.
    var isAvailable: Bool {
        switch self {
        case .todoList, .mealCheckIn, .weightCheckIn, .moodCheckIn, .pomodoroTimer:
            true
        case .waterIntake, .sleepLog, .breathing, .medication, .workout, .journal, .gratitude:
            false
        }
    }
}

// MARK: - Popup Menu

/// Visual size of a popup menu.
private enum PopupMenuStyle {
    /// Small icons and body text (attachments).
    case compact
    /// Big illustrations, large titles and a scrollable list (widgets).
    case large

    var width: CGFloat { self == .compact ? 210 : 300 }
    var rowSpacing: CGFloat { self == .compact ? 14 : 20 }
    var rowPadding: CGFloat { self == .compact ? 12 : 10 }
    var horizontalPadding: CGFloat { self == .compact ? 18 : 24 }
    var verticalPadding: CGFloat { self == .compact ? 6 : 14 }
    var font: Font { self == .compact ? .body : .title3 }
    /// Large menus scroll once they exceed this height; the last visible row is
    /// cut off on purpose, hinting that there's more below.
    /// Fits 4.5 large rows: top padding (14) + 4.5 × row height (40pt icon + 2 × 10 padding).
    var maxHeight: CGFloat? { self == .compact ? nil : 14 + 4.5 * 60 }
}

/// Glass menu whose rows appear line by line after the panel springs open.
private struct PopupMenu<Item: Identifiable & Hashable, Leading: View>: View {
    let items: [Item]
    var style: PopupMenuStyle = .compact
    /// Disabled rows are shown dimmed and can't be tapped.
    var isEnabled: (Item) -> Bool = { _ in true }
    var onSelect: (Item) -> Void
    @ViewBuilder var leading: (Item) -> Leading
    var title: (Item) -> LocalizedStringKey

    /// Drives the staggered, line-by-line entrance of the rows.
    @State private var itemsVisible = false

    /// Time for the panel's own spring to mostly finish before rows start.
    private static var firstRowDelay: Double { 0.16 }
    /// Gap between consecutive rows.
    private static var rowStagger: Double { 0.1 }
    /// Rows beyond this index appear together with the last staggered one.
    private static var maxStaggeredRows: Int { 6 }

    var body: some View {
        if let maxHeight = style.maxHeight {
            ScrollView {
                rows
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // Always open showing the first rows.
            .defaultScrollAnchor(.top)
            .frame(maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: true)
            // Keep scrolled rows inside the panel's rounded corners.
            .clipShape(.rect(cornerRadius: 34))
        } else {
            rows
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                Button {
                    onSelect(item)
                } label: {
                    HStack(spacing: style.rowSpacing) {
                        leading(item)
                        Text(title(item))
                            .font(style.font)
                    }
                    .padding(.vertical, style.rowPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled(item))
                .opacity(itemsVisible ? (isEnabled(item) ? 1 : 0.35) : 0)
                .offset(y: itemsVisible ? 0 : 12)
                .blur(radius: itemsVisible ? 0 : 4)
                // Rows wait until the panel has mostly opened, then follow one another.
                // The stagger stops growing past the rows visible without scrolling,
                // so the rest are already in place when scrolled to.
                .animation(
                    .bouncy(duration: 0.4, extraBounce: 0.15)
                        .delay(Self.firstRowDelay + Double(min(index, Self.maxStaggeredRows)) * Self.rowStagger),
                    value: itemsVisible
                )
            }
        }
        .padding(.horizontal, style.horizontalPadding)
        .padding(.vertical, style.verticalPadding)
        .frame(width: style.width)
        // Start hidden on every presentation, then reveal from `.task`, which runs
        // after the hidden rows have rendered. Flipping the flag in `onAppear` lands
        // in the same frame as the insertion, so reopenings had nothing to animate from.
        .onAppear { itemsVisible = false }
        .task { itemsVisible = true }
    }
}

extension View {
    /// Closes the composer popup when this view is tapped while one is open.
    /// Apply it to the content *behind* the composer (e.g. the conversation),
    /// so the layer never sits on top of the popup or the input bar.
    func dismissesComposerMenu(_ activeMenu: Binding<ComposerMenu?>) -> some View {
        overlay {
            if activeMenu.wrappedValue != nil {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture {
                        withAnimation(.bouncy) { activeMenu.wrappedValue = nil }
                    }
                    .accessibilityHidden(true)
            }
        }
    }
}

private extension View {
    /// Glass background, a spring-in transition from `anchor`, and a lift above the bar.
    func popupPresentation(anchor: UnitPoint, liftedBy lift: CGFloat, cornerRadius: CGFloat = 24) -> some View {
        self
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            .transition(.scale(scale: 0.2, anchor: anchor).combined(with: .opacity))
            .offset(y: -lift)
    }
}

// MARK: - Previews

/// Hosts the composer at the bottom of an empty screen, with tap-outside dismissal.
private struct ComposerPreview: View {
    @State var text = ""
    @State var activeMenu: ComposerMenu?

    var body: some View {
        Color.clear
            .ignoresSafeArea()
            .dismissesComposerMenu($activeMenu)
            .overlay(alignment: .bottom) {
                Composer(text: $text, activeMenu: $activeMenu, onSend: {})
                    .padding(.bottom)
            }
            .preferredColorScheme(.dark)
    }
}

#Preview("Empty") {
    ComposerPreview()
}

//#Preview("With Text") {
//    ComposerPreview(text: "Let’s run a short breathing session before my meeting")
//}
//
//#Preview("Attachments Open") {
//    ComposerPreview(activeMenu: .attachments)
//}
//
#Preview("Widgets Open") {
    ComposerPreview(activeMenu: .widgets)
}
