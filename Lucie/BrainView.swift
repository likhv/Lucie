import SwiftUI

/// The "Brain": a full-screen overview of what the assistant knows about the
/// user's day — a summary, calendar, nutrition, mood, a recent insight, today's
/// to-dos and spending. Mockup data only. Pushed onto the chat's navigation
/// stack, so it has no stack of its own.
struct BrainView: View {
    @Environment(\.dismiss) private var dismiss
    /// Flipped on appear to play the cards' staggered entrance.
    @State private var isRevealed = false
    /// Bumped once per card as the cards cascade in, for a soft haptic ripple.
    @State private var revealTick = 0

    var body: some View {
        ScrollView {
            VStack(spacing: Self.cardSpacing) {
                SummaryCard()
                    .revealCard(isRevealed, order: 0)
                CalendarCard()
                    .revealCard(isRevealed, order: 1)
                HStack(spacing: Self.cardSpacing) {
                    ProteinCard()
                        .revealCard(isRevealed, order: 2)
                    MoodCard()
                        .revealCard(isRevealed, order: 3)
                }
                .frame(height: BrainCardHeight.standard)
                InsightCard(onBack: { dismiss() })
                    .revealCard(isRevealed, order: 4)
                TodoCard()
                    .revealCard(isRevealed, order: 5)
                SpendingCard()
                    .revealCard(isRevealed, order: 6)
            }
            .padding(.horizontal, 12)
            // Breathing room under the toolbar buttons, as in the mockup.
            .padding(.top, 20)
            .padding(.bottom, 12)
        }
        // Dark gray rather than black, so the cards read as raised surfaces.
        .background(Color(white: 0.07))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {} label: {
                    Label { Text("Search") } icon: { LucideImage(.search) }
                }
                .hapticTap()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // `.task` runs after the hidden state has rendered, so the entrance animates.
        .task {
            isRevealed = true
            await playRevealHaptics()
        }
        // A soft, light tick per card: the entrance is felt as a quick ripple.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.45), trigger: revealTick)
    }

    /// One tick as each card starts appearing, on the same schedule as
    /// `CardRevealModifier` (`CardReveal.firstDelay`, then every `stagger`).
    private func playRevealHaptics() async {
        try? await Task.sleep(for: .seconds(CardReveal.firstDelay))
        for _ in 0..<Self.cardCount {
            revealTick += 1
            try? await Task.sleep(for: .seconds(CardReveal.stagger))
        }
    }

    /// Number of cards in the entrance cascade (orders 0…6 below).
    private static let cardCount = 7

    /// Gap between cards, both vertically and side by side.
    private static let cardSpacing: CGFloat = 8
}

// MARK: - Card

/// Rounded dark card every Brain section sits on.
///
/// Type scale shared by all cards (standard text styles, so they follow Dynamic Type):
/// - `.title`: headlines and key values (summary, date, quote, amount, protein)
/// - `.body`: content (tasks, weekday, links)
/// - `.subheadline`: card labels and event titles
/// - `.footnote`: small metadata (event times, units)
private extension Color {
    /// A faint lift off a Brain card: inactive calendar events, chevron buttons.
    static let brainRaisedSurface = Color.white.opacity(0.06)
}

/// Card heights, shared so cards line up: one standard height for both the
/// small (half-width) and medium (full-width) cards, and a large one.
private enum BrainCardHeight {
    /// Small and medium cards. Fits the protein ring (148pt) plus padding.
    static let standard: CGFloat = 190
    /// Large cards (to-do list).
    static let large: CGFloat = 350
}

private struct BrainCard<Content: View>: View {
    /// Minimum outer height of the card, padding included.
    var minHeight: CGFloat = BrainCardHeight.standard
    @ViewBuilder var content: Content

    static var padding: CGFloat { 16 }
    private static var cornerRadius: CGFloat { 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Self.padding)
        .frame(minHeight: minHeight)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: Self.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.06))
        }
    }
}

// MARK: - Entrance Animation

/// A card's entrance state, handed down to its contents so they can animate
/// in right after the card itself.
private struct CardReveal {
    var isRevealed = true
    /// When the card starts appearing, in seconds after the screen appears.
    var delay: Double = 0

    /// When the card's contents start appearing.
    var contentDelay: Double { delay + 0.06 }

    /// Entrance timing, kept brisk so the whole screen settles in ~0.7s.
    /// When the first card starts.
    static let firstDelay: Double = 0.03
    /// Gap between consecutive cards (also the haptic ripple's interval).
    static let stagger: Double = 0.035
    /// Gap between consecutive rows inside a card (e.g. to-do items).
    static let rowStagger: Double = 0.035
}

extension EnvironmentValues {
    @Entry fileprivate var cardReveal = CardReveal()
}

/// Slides a card up and fades it in, `order` steps after the first card.
private struct CardRevealModifier: ViewModifier {
    let isRevealed: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let reveal = CardReveal(isRevealed: isRevealed, delay: CardReveal.firstDelay + Double(order) * CardReveal.stagger)
        let isMoving = !isRevealed && !reduceMotion
        content
            .environment(\.cardReveal, reveal)
            .opacity(isRevealed ? 1 : 0)
            .scaleEffect(isMoving ? 0.96 : 1)
            .offset(y: isMoving ? 24 : 0)
            .animation(.bouncy(duration: 0.42, extraBounce: 0.04).delay(reveal.delay), value: isRevealed)
    }
}

/// Fades, lifts and un-blurs a piece of card content once its card appears,
/// `extraDelay` seconds after the card's contents start.
private struct ContentRevealModifier: ViewModifier {
    let extraDelay: Double
    @Environment(\.cardReveal) private var reveal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isMoving = !reveal.isRevealed && !reduceMotion
        content
            .opacity(reveal.isRevealed ? 1 : 0)
            .offset(y: isMoving ? 10 : 0)
            .blur(radius: isMoving ? 4 : 0)
            .animation(.smooth(duration: 0.32).delay(reveal.contentDelay + extraDelay), value: reveal.isRevealed)
    }
}

/// Hides a to-do row quickly, then brings it back after `order` steps:
/// fades, lifts and un-blurs like the card entrance, so a newly selected
/// list's tasks appear one by one.
private struct TaskRowReveal: ViewModifier {
    let isVisible: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let hideDuration: Double = 0.12
    static let stagger: Double = 0.05

    func body(content: Content) -> some View {
        let isMoving = !isVisible && !reduceMotion
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isMoving ? 8 : 0)
            .blur(radius: isMoving ? 3 : 0)
            .animation(
                isVisible
                    ? .smooth(duration: 0.3).delay(Double(order) * Self.stagger)
                    : .easeOut(duration: Self.hideDuration),
                value: isVisible
            )
    }
}

private extension View {
    func switchReveal(_ isVisible: Bool, order: Int) -> some View {
        modifier(TaskRowReveal(isVisible: isVisible, order: order))
    }

    func revealCard(_ isRevealed: Bool, order: Int) -> some View {
        modifier(CardRevealModifier(isRevealed: isRevealed, order: order))
    }

    func revealContent(after extraDelay: Double = 0) -> some View {
        modifier(ContentRevealModifier(extraDelay: extraDelay))
    }
}

// MARK: - Summary

/// "You have [calendar] 3 meetings today and a message from Vanessa [avatar]",
/// with the small pictures flowing inline with the words.
private struct SummaryCard: View {
    private enum Token: Hashable {
        case word(String)
        case calendar
        case avatar
    }

    private static let tokens: [Token] =
        [.word("You"), .word("have"), .calendar]
        + "3 meetings today and a message from Vanessa".split(separator: " ").map { .word(String($0)) }
        + [.avatar]

    var body: some View {
        BrainCard {
            FlowLayout(spacing: 7, lineSpacing: 0) {
                // Word by word.
                ForEach(Array(Self.tokens.enumerated()), id: \.offset) { index, token in
                    tokenView(token)
                        .revealContent(after: Double(index) * 0.03)
                }
            }
            .font(.title)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You have 3 meetings today and a message from Vanessa")
        }
    }

    @ViewBuilder
    private func tokenView(_ token: Token) -> some View {
        switch token {
        case .word(let word):
            Text(word)
        case .calendar:
            CalendarBadge(date: .now)
        case .avatar:
            Image(.vanessa)
                .resizable()
                .scaledToFill()
                .frame(width: 34, height: 34)
                .clipShape(.circle)
        }
    }
}

/// A tiny calendar page: month on top, day number below.
private struct CalendarBadge: View {
    let date: Date

    var body: some View {
        VStack(spacing: 0) {
            Text(date, format: .dateTime.month(.abbreviated))
                .font(.system(size: 6, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 8)
                .background(Color(.switcherSelected))
            Text(date, format: .dateTime.day())
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(.userBubbleText))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.userBubble))
        }
        .frame(width: 27, height: 27)
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
    }
}

// MARK: - Calendar

private struct CalendarCard: View {
    private struct Event: Identifiable {
        let id = UUID()
        let title: LocalizedStringKey
        let time: String
        var isCurrent = false
    }

    /// Today's events (mockup data).
    private let events: [Event] = [
        Event(title: "Content plan", time: "11:00–11:30", isCurrent: true),
        Event(title: "Dinner", time: "13:00–14:00"),
        Event(title: "Design review", time: "15:00–15:45"),
        Event(title: "Yoga", time: "18:00–19:00"),
        Event(title: "Call with Vanessa", time: "20:30–21:00"),
    ]

    /// The card's padding; the event list runs through the bottom padding
    /// to the card's edge, where it fades out.
    private static let padding: CGFloat = 16
    /// Height of the bottom fade that hides cut-off events.
    private static let fadeHeight: CGFloat = 44

    var body: some View {
        BrainCard {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date.now, format: .dateTime.month(.abbreviated).day())
                        .font(.title)
                        .revealContent()
                    Text(Date.now, format: .dateTime.weekday(.wide))
                        .foregroundStyle(.secondary)
                        .revealContent(after: 0.06)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                            EventRow(title: event.title, time: event.time, isCurrent: event.isCurrent)
                                .revealContent(after: 0.1 + Double(index) * 0.06)
                        }
                    }
                    // Starts where the card's padding would put it…
                    .padding(.top, Self.padding)
                    // …with room to scroll the last event fully clear of the fade.
                    .padding(.bottom, Self.fadeHeight)
                }
                // Fill the card from its top edge to its bottom edge (through
                // the padding), so scrolled events slide under the card's edges
                // instead of being cut at the padding line…
                .frame(height: BrainCardHeight.standard)
                // …and fade out whatever is cut off at either edge. Masked at
                // full height, before the negative padding shrinks the bounds.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.padding)
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.fadeHeight)
                    }
                }
                .padding(.vertical, -Self.padding)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct EventRow: View {
    let title: LocalizedStringKey
    let time: String
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 9) {
            Capsule()
                .fill(Color(.userBubble))
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline)
                Text(time)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 7)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            // Current event: deep navy; others: a faint lift off the card.
            isCurrent ? Color(red: 0.13, green: 0.22, blue: 0.36) : .brainRaisedSurface,
            in: .rect(cornerRadius: 8, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Protein & Mood

private struct ProteinCard: View {
    private let eaten = 64
    private let goal = 120

    @Environment(\.cardReveal) private var reveal

    private static let ringSize: CGFloat = 148
    private static let dotCount = 48
    /// Round dots: zero-length dashes with round caps, spaced so exactly
    /// `dotCount` fit around the ring with no uneven gap where it closes.
    private static let dots = StrokeStyle(
        lineWidth: 5,
        lineCap: .round,
        dash: [0, .pi * ringSize / CGFloat(dotCount)]
    )

    /// Ring fill and the counted-up number, driven together.
    private var fillAnimation: Animation {
        .smooth(duration: 0.7).delay(reveal.contentDelay)
    }

    var body: some View {
        // Starts empty at 0 and fills/counts up to the real value as the card appears.
        let shown = reveal.isRevealed ? eaten : 0
        BrainCard {
            ZStack {
                // Same dot pattern for track and progress, both starting at
                // the top, so the lit dots sit exactly on the dim ones.
                Circle()
                    .stroke(Color(.userBubble).opacity(0.2), style: Self.dots)
                    .rotationEffect(.degrees(-90))
                Circle()
                    .trim(from: 0, to: Double(shown) / Double(goal))
                    .stroke(Color(.userBubble), style: Self.dots)
                    .rotationEffect(.degrees(-90))
                    .animation(fillAnimation, value: shown)
                VStack(spacing: 0) {
                    // Same style as the calendar card's date.
                    Text("\(shown)g")
                        .font(.title.monospacedDigit())
                        .contentTransition(.numericText(value: Double(shown)))
                        .animation(fillAnimation, value: shown)
                    Text("Protein")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .revealContent()
            }
            .frame(width: Self.ringSize, height: Self.ringSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Protein: \(eaten) of \(goal) grams")
        }
    }
}

private struct MoodCard: View {
    /// Today's mood (mockup): pleasant.
    private static let valence = 0.8

    var body: some View {
        BrainCard {
            // The blossom is centered in the whole card, not in the space below the label.
            ZStack(alignment: .topLeading) {
                MoodBlossom(valence: Self.valence)
                    .frame(width: 128, height: 128)
                    .modifier(BreathingPulse(color: MoodBlossom.color(for: Self.valence)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(Mood(valence: Self.valence).title)
                Text("Mood")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .revealContent()
            }
        }
        // Keep the pulsing glow inside the card.
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }
}

/// A slow, calm "breathing" loop: a soft halo behind the view brightens, then
/// settles back. The view itself keeps its size. Off with Reduce Motion.
private struct BreathingPulse: ViewModifier {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Only the halo runs the phase animation. Wrapping `content` in it
        // would also animate the content's per-frame updates (the blossom's
        // shader clock) with the slow breath curve, stalling its spin.
        content.background {
            if !reduceMotion {
                Circle()
                    .fill(color)
                    .blur(radius: 36)
                    .phaseAnimator([false, true]) { halo, isInhaling in
                        halo
                            // A subtle swell and a faint glow that never fully
                            // vanishes, so the breath reads as calm, not flashing.
                            .scaleEffect(isInhaling ? 1.05 : 0.95)
                            .opacity(isInhaling ? 0.12 : 0.05)
                    } animation: { _ in
                        // A slower, relaxed breath: ~2.6s in, ~2.6s out.
                        .easeInOut(duration: 2.6)
                    }
            }
        }
    }
}

// MARK: - Insight

private struct InsightCard: View {
    var onBack: () -> Void

    var body: some View {
        BrainCard {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recent insight")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
                    .revealContent()
                Text("“I want to work less and surf more…”")
                    .font(.title)
                    .revealContent(after: 0.08)
                Spacer(minLength: 16)
                backButton
                    .revealContent(after: 0.16)
            }
        }
    }

    private var backButton: some View {
        Button { onBack() } label: { Text("Back to conversation") }
            .buttonStyle(.plain)
            .foregroundStyle(Color(.switcherSelectedIcon))
            // No tap haptic here: leaving the Brain screen plays one
            // (see ContentView), which would double up with it.
    }
}

// MARK: - To-do

/// A named to-do list shown on the Brain screen's to-do card.
private struct TodoList: Identifiable {
    let id = UUID()
    var title: LocalizedStringKey
    var items: [TodoItem]
}

private struct TodoCard: View {
    /// Mockup lists; the chevrons switch between them (wrapping around).
    @State private var lists: [TodoList] = [
        TodoList(title: "To-do today", items: [
            TodoItem(title: "Website Wireframes", isDone: true),
            TodoItem(title: "User Interface Kit"),
            TodoItem(title: "Style Guide Creation"),
        ]),
        TodoList(title: "Groceries", items: [
            TodoItem(title: "Oat milk", isDone: true),
            TodoItem(title: "Avocados"),
            TodoItem(title: "Sourdough bread"),
            TodoItem(title: "Blueberries"),
        ]),
        TodoList(title: "This week", items: [
            TodoItem(title: "Book a dentist appointment"),
            TodoItem(title: "Renew passport", isDone: true),
            TodoItem(title: "Call Mom on Sunday"),
        ]),
        TodoList(title: "Surf trip", items: [
            TodoItem(title: "Wax the board"),
            TodoItem(title: "Check the swell forecast"),
            TodoItem(title: "Pack the wetsuit"),
        ]),
    ]
    @State private var selection = 0
    /// Hidden briefly while switching lists, then the new rows appear one by one.
    @State private var rowsVisible = true
    @State private var switchTask: Task<Void, Never>?
    @State private var newTask = ""
    @State private var toggleCount = 0
    @State private var addedCount = 0

    private static let checkboxSize: CGFloat = 22
    /// Gap between a checkbox and its title.
    private static let rowSpacing: CGFloat = 12

    var body: some View {
        BrainCard(minHeight: BrainCardHeight.large) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 10)
                    .revealContent()

                taskRows(for: $lists[selection])
            }
        }
        .sensoryFeedback(.selection, trigger: toggleCount)
        .sensoryFeedback(.selection, trigger: selection)
        .sensoryFeedback(.success, trigger: addedCount)
    }

    private var header: some View {
        HStack(spacing: 8) {
            // Blurs from the old title into the new one.
            ZStack(alignment: .leading) {
                Text(lists[selection].title)
                    .font(.title)
                    .id(selection)
                    .transition(.blurReplace)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            WidgetCircleButton(.chevronLeft, title: "Previous List", fill: .brainRaisedSurface) {
                switchList(by: -1)
            }
            WidgetCircleButton(.chevronRight, title: "Next List", fill: .brainRaisedSurface) {
                switchList(by: 1)
            }
        }
    }

    private func taskRows(for list: Binding<TodoList>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.items.enumerated()), id: \.element.id) { index, $item in
                Button {
                    withAnimation(.snappy) { item.isDone.toggle() }
                    toggleCount += 1
                } label: {
                    HStack(spacing: Self.rowSpacing) {
                        checkbox(isDone: item.isDone)
                        Text(item.title)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.isDone ? .isSelected : [])
                // Rows follow the title one by one.
                .revealContent(after: 0.04 + Double(index) * CardReveal.rowStagger)
                .switchReveal(rowsVisible, order: index)
            }

            addTaskRow
                .revealContent(after: 0.04 + Double(list.wrappedValue.items.count) * CardReveal.rowStagger)
                .switchReveal(rowsVisible, order: list.wrappedValue.items.count)
        }
    }

    /// Moves to the previous (-1) or next (+1) list, wrapping around:
    /// the current rows fade out quickly, the title blurs into the new one,
    /// then the new rows appear one by one.
    private func switchList(by step: Int) {
        newTask = ""
        switchTask?.cancel()
        switchTask = Task {
            rowsVisible = false
            try? await Task.sleep(for: .seconds(TaskRowReveal.hideDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.3)) {
                selection = (selection + step + lists.count) % lists.count
            }
            // Let the new list's rows render hidden for a frame, so flipping
            // to visible actually plays their staggered entrance.
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            rowsVisible = true
        }
    }

    private var addTaskRow: some View {
        HStack(spacing: Self.rowSpacing) {
            LucideImage(.plus, size: 20)
                .foregroundStyle(.tertiary)
                .frame(width: Self.checkboxSize, height: Self.checkboxSize)
            TextField(text: $newTask) { Text("Add task") }
                .submitLabel(.done)
                .onSubmit { addTask() }
                // Same per-keystroke tick as the chat composer.
                .typingHaptic(for: newTask)
        }
        .padding(.vertical, 10)
    }

    private func checkbox(isDone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return ZStack {
            if isDone {
                shape.fill(Color(.userBubble))
                // Large relative to the box: Lucide's check has built-in padding.
                LucideImage(.check, size: 19)
                    .foregroundStyle(Color(.userBubbleText))
                    .transition(.scale.combined(with: .opacity))
            } else {
                shape.strokeBorder(.white.opacity(0.3), lineWidth: 1.5)
            }
        }
        .frame(width: Self.checkboxSize, height: Self.checkboxSize)
    }

    private func addTask() {
        let trimmed = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(.snappy) { lists[selection].items.append(TodoItem(title: trimmed)) }
        newTask = ""
        addedCount += 1
    }
}

// MARK: - Spending

private struct SpendingCard: View {
    /// One bar per day of the current month.
    private struct Day: Identifiable {
        let id: Int
        let date: Date
        /// Total spent this month by the end of that day.
        let amount: Int
    }

    /// The current month's days with mockup amounts up to today.
    private static let days: [Day] = {
        let calendar = Calendar.current
        let now = Date.now
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        // Only the days so far; the month's remaining days aren't shown.
        let today = calendar.component(.day, from: now)
        // Fixed pattern of daily spending, including a few empty days.
        let pattern = [42, 18, 0, 65, 120, 37, 0, 88, 24, 56, 210, 0, 45, 73,
                       31, 150, 0, 62, 95, 543, 28, 47, 0, 134, 81, 59, 39, 104, 22, 70, 48]
        var runningTotal = 0
        return (0..<today).map { index in
            let date = calendar.date(byAdding: .day, value: index, to: monthStart) ?? now
            runningTotal += pattern[index % pattern.count]
            return Day(id: index, date: date, amount: runningTotal)
        }
    }()
    /// Spent so far this month: today's running total.
    private static let monthTotal = days.last?.amount ?? 0
    private static let maxAmount = max(days.map(\.amount).max() ?? 1, 1)

    /// The day picked by touching and sliding across the card, if any.
    @State private var selectedDay: Int?
    @State private var chartWidth: CGFloat = 0

    var body: some View {
        BrainCard {
            // The chart fills the card's bottom behind the text: its tall bars
            // rise beside the amount on the right, as in the mockup.
            ZStack(alignment: .topLeading) {
                chart
                    .frame(maxHeight: .infinity, alignment: .bottom)
                header
            }
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chartWidth = $0 }
            .gesture(scrub)
            .sensoryFeedback(.selection, trigger: selectedDay) { _, new in new != nil }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headerTitle)
            .accessibilityValue(amountText)
            .accessibilityAdjustableAction(adjustSelection)
        }
    }

    /// A plain "$" before the number. The currency formatter writes "US$" in
    /// regions with their own dollar, which the mockup doesn't want.
    private var amountText: Text {
        Text("$\(headerAmount, format: .number)")
    }

    private var headerTitle: Text {
        if let selectedDay {
            Text(Self.days[selectedDay].date, format: .dateTime.month(.wide).day())
        } else {
            Text("Spent this month")
        }
    }

    private var headerAmount: Int {
        selectedDay.map { Self.days[$0].amount } ?? Self.monthTotal
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerTitle
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
                .revealContent()
            amountText
                .font(.title)
                // Swap instantly while scrubbing; rolling digits are too busy here.
                .contentTransition(.identity)
                .revealContent(after: 0.06)
        }
    }

    /// Touch and slide to pick a day; lifting the finger returns to the total.
    /// A short hold first keeps quick vertical swipes scrolling the screen.
    private var scrub: some Gesture {
        LongPressGesture(minimumDuration: 0.12, maximumDistance: 12)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                switch value {
                case .first(true):
                    // Held down but not moved yet: nothing to locate.
                    break
                case .second(true, let drag):
                    if let drag { select(at: drag.location.x) }
                default:
                    break
                }
            }
            .onEnded { _ in
                withAnimation(.snappy(duration: 0.25)) { selectedDay = nil }
            }
    }

    private func select(at x: CGFloat) {
        guard chartWidth > 0 else { return }
        let index = Int(x / chartWidth * CGFloat(Self.days.count))
        let clamped = min(max(index, 0), Self.days.count - 1)
        guard clamped != selectedDay else { return }
        withAnimation(.snappy(duration: 0.2)) { selectedDay = clamped }
    }

    /// VoiceOver: swipe up/down to step through the days.
    private func adjustSelection(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment: selectedDay = min((selectedDay ?? -1) + 1, Self.days.count - 1)
        case .decrement: selectedDay = selectedDay.map { $0 > 0 ? $0 - 1 : 0 }
        @unknown default: break
        }
    }

    @Environment(\.cardReveal) private var reveal

    private var chart: some View {
        // Bars start flat and grow up one after another, left to right.
        let growth: Double = reveal.isRevealed ? 1 : 0
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Self.days) { day in
                let isSelected = selectedDay == day.id
                let fraction = Double(day.amount) / Double(Self.maxAmount)
                // A zero total (nothing spent yet) still gets a short stub.
                let height = max(fraction * Self.chartHeight, Self.minBarHeight)
                Capsule()
                    .fill(Color(.userBubble).opacity(selectedDay == nil || isSelected ? 1 : 0.25))
                    .frame(width: Self.barWidth, height: height * growth)
                    // The selected day gets a faint track behind it, spanning
                    // the card's full content height.
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .background(alignment: .bottom) {
                        Capsule()
                            .fill(Color.brainRaisedSurface)
                            .frame(width: Self.barWidth)
                            .opacity(isSelected ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity)
                    .animation(
                        .bouncy(duration: 0.45, extraBounce: 0.1).delay(reveal.contentDelay + Double(day.id) * 0.008),
                        value: growth
                    )
            }
        }
    }

    private static let chartHeight: CGFloat = 124
    private static let minBarHeight: CGFloat = 12
    private static let barWidth: CGFloat = 6
}

// MARK: - Flow Layout

/// Lays subviews out left to right, wrapping onto new lines like text.
/// Items on a line are vertically centered against each other.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width maxWidth: CGFloat, subviews: Subviews) -> [Line] {
        var lines: [Line] = []
        var current = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let added = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if added > maxWidth, !current.indices.isEmpty {
                lines.append(current)
                current = Line()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { lines.append(current) }
        return lines
    }
}

#Preview {
    NavigationStack {
        BrainView()
    }
    .preferredColorScheme(.dark)
}

