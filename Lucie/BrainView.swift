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
    /// `CardRevealModifier` (0.05s, then every 0.07s).
    private func playRevealHaptics() async {
        try? await Task.sleep(for: .milliseconds(50))
        for _ in 0..<Self.cardCount {
            revealTick += 1
            try? await Task.sleep(for: .milliseconds(70))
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
    var contentDelay: Double { delay + 0.15 }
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
        let reveal = CardReveal(isRevealed: isRevealed, delay: 0.05 + Double(order) * 0.07)
        let isMoving = !isRevealed && !reduceMotion
        content
            .environment(\.cardReveal, reveal)
            .opacity(isRevealed ? 1 : 0)
            .scaleEffect(isMoving ? 0.94 : 1)
            .offset(y: isMoving ? 32 : 0)
            .animation(.bouncy(duration: 0.6, extraBounce: 0.06).delay(reveal.delay), value: isRevealed)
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
            .animation(.smooth(duration: 0.5).delay(reveal.contentDelay + extraDelay), value: reveal.isRevealed)
    }
}

private extension View {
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

                VStack(spacing: 5) {
                    EventRow(title: "Content plan", time: "11:00–11:30", isCurrent: true)
                        .revealContent(after: 0.1)
                    EventRow(title: "Dinner", time: "13:00–14:00", isCurrent: false)
                        .revealContent(after: 0.18)
                }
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
            isCurrent ? Color(red: 0.13, green: 0.22, blue: 0.36) : Color.white.opacity(0.06),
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
        .smooth(duration: 1.1).delay(reveal.contentDelay)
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
                    .frame(width: 150, height: 150)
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

private struct TodoCard: View {
    @State private var items: [TodoItem] = [
        TodoItem(title: "Website Wireframes", isDone: true),
        TodoItem(title: "User Interface Kit"),
        TodoItem(title: "Style Guide Creation"),
    ]
    @State private var newTask = ""
    @State private var toggleCount = 0
    @State private var addedCount = 0

    private static let checkboxSize: CGFloat = 22
    /// Gap between a checkbox and its title.
    private static let rowSpacing: CGFloat = 12

    var body: some View {
        BrainCard(minHeight: BrainCardHeight.large) {
            VStack(alignment: .leading, spacing: 0) {
                Text("To-do today")
                    .font(.title)
                    .padding(.bottom, 10)
                    .revealContent()

                ForEach(Array($items.enumerated()), id: \.element.id) { index, $item in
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
                    .revealContent(after: 0.08 + Double(index) * 0.07)
                }

                addTaskRow
                    .revealContent(after: 0.08 + Double(items.count) * 0.07)
            }
        }
        .sensoryFeedback(.selection, trigger: toggleCount)
        .sensoryFeedback(.success, trigger: addedCount)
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
        withAnimation(.snappy) { items.append(TodoItem(title: trimmed)) }
        newTask = ""
        addedCount += 1
    }
}

// MARK: - Spending

private struct SpendingCard: View {
    /// One entry per day: last month's running total (dim bar) and this
    /// month's (bright bar, only for days so far), both as a fraction of the max.
    private struct Day: Identifiable {
        let id: Int
        let lastMonth: Double
        let thisMonth: Double?
    }

    private static let today = 26
    private static let days: [Day] = (0..<37).map { index in
        let lastMonth: Double = switch index {
        case ..<14: 0.12
        case ..<24: 0.28
        default: min(0.28 + Double(index - 23) * 0.075, 1)
        }
        let thisMonth: Double? = switch index {
        case ..<19: nil
        case ..<today: 0.25 + Double(index - 19) * 0.04
        case ..<36: min(0.5 + Double(index - today) * 0.04, 0.9)
        default: 0.85
        }
        return Day(id: index, lastMonth: lastMonth, thisMonth: thisMonth)
    }

    var body: some View {
        BrainCard {
            // The chart fills the card's bottom behind the text: its tall bars
            // rise beside the amount on the right, as in the mockup.
            ZStack(alignment: .topLeading) {
                chart
                    .frame(maxHeight: .infinity, alignment: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Spent this month")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .revealContent()
                    Text(2543, format: .currency(code: "USD").precision(.fractionLength(0)))
                        .font(.title)
                        .revealContent(after: 0.06)
                }
            }
        }
    }

    @Environment(\.cardReveal) private var reveal

    private var chart: some View {
        // Bars start flat and grow up one after another, left to right.
        let growth: Double = reveal.isRevealed ? 1 : 0
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Self.days) { day in
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color(.userBubble).opacity(0.25))
                        .frame(height: max(day.lastMonth, day.thisMonth ?? 0) * Self.chartHeight * growth)
                    if let thisMonth = day.thisMonth {
                        Capsule()
                            .fill(Color(.userBubble))
                            .frame(height: thisMonth * Self.chartHeight * growth)
                    }
                }
                .frame(width: 4)
                .frame(maxWidth: .infinity)
                .animation(
                    .bouncy(duration: 0.6, extraBounce: 0.1).delay(reveal.contentDelay + Double(day.id) * 0.015),
                    value: growth
                )
            }
        }
        .frame(height: Self.chartHeight, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private static var chartHeight: CGFloat { 124 }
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

