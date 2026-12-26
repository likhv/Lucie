import SwiftUI

/// The "Brain": a full-screen overview of what the assistant knows about the
/// user's day — a summary, calendar, nutrition, mood, a recent insight, today's
/// to-dos and spending. Mockup data only. Pushed onto the chat's navigation
/// stack, so it has no stack of its own.
struct BrainView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: Self.cardSpacing) {
                SummaryCard()
                CalendarCard()
                HStack(spacing: Self.cardSpacing) {
                    ProteinCard()
                    MoodCard()
                }
                .frame(height: 200)
                InsightCard(onBack: { dismiss() })
                TodoCard()
                SpendingCard()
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
    }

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
/// - `.caption`: small metadata (event times, units)
private struct BrainCard<Content: View>: View {
    /// Minimum outer height of the card, padding included.
    var minHeight: CGFloat = Self.standardHeight
    @ViewBuilder var content: Content

    /// Height of most cards in the mockup.
    static var standardHeight: CGFloat { 170 }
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
                ForEach(Array(Self.tokens.enumerated()), id: \.offset) { _, token in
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
            .font(.title)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You have 3 meetings today and a message from Vanessa")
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
                    Text(Date.now, format: .dateTime.weekday(.wide))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 5) {
                    EventRow(title: "Content plan", time: "11:00–11:30", isCurrent: true)
                    EventRow(title: "Dinner", time: "13:00–14:00", isCurrent: false)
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
                    .font(.caption)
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

    var body: some View {
        BrainCard {
            ZStack {
                Circle()
                    .stroke(Color(.userBubble).opacity(0.2), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: Double(eaten) / Double(goal))
                    .stroke(Color(.userBubble), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(eaten)/\(goal)")
                        .font(.title.weight(.medium).monospacedDigit())
                    Text("Protein, g")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 148, height: 148)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Protein: \(eaten) of \(goal) grams")
        }
    }
}

private struct MoodCard: View {
    var body: some View {
        BrainCard {
            // The blossom is centered in the whole card, not in the space below the label.
            ZStack(alignment: .topLeading) {
                MoodBlossom(valence: 0.6)
                    .frame(width: 120, height: 120)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Slightly Pleasant")
                Text("Mood")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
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
                Text("“I want to work less and surf more…”")
                    .font(.title)
                Spacer(minLength: 16)
                backButton
            }
        }
    }

    private var backButton: some View {
        Button { onBack() } label: { Text("Back to conversation") }
            .buttonStyle(.plain)
            .foregroundStyle(Color(.switcherSelectedIcon))
            .hapticTap()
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

    private static let checkboxSize: CGFloat = 24
    /// Gap between a checkbox and its title.
    private static let rowSpacing: CGFloat = 12

    var body: some View {
        BrainCard(minHeight: 350) {
            VStack(alignment: .leading, spacing: 0) {
                Text("To-do today")
                    .font(.title)
                    .padding(.bottom, 10)

                ForEach($items) { $item in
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
                }

                addTaskRow
            }
        }
        .sensoryFeedback(.selection, trigger: toggleCount)
    }

    private var addTaskRow: some View {
        HStack(spacing: Self.rowSpacing) {
            LucideImage(.plus, size: 22)
                .foregroundStyle(.tertiary)
                .frame(width: Self.checkboxSize, height: Self.checkboxSize)
            TextField(text: $newTask) { Text("Add task") }
                .submitLabel(.done)
                .onSubmit { addTask() }
        }
        .padding(.vertical, 10)
    }

    private func checkbox(isDone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            if isDone {
                shape.fill(Color(.userBubble))
                LucideImage(.check, size: 16)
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
                    Text(2543, format: .currency(code: "USD").precision(.fractionLength(0)))
                        .font(.title)
                }
            }
        }
    }

    private var chart: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Self.days) { day in
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color(.userBubble).opacity(0.25))
                        .frame(height: max(day.lastMonth, day.thisMonth ?? 0) * Self.chartHeight)
                    if let thisMonth = day.thisMonth {
                        Capsule()
                            .fill(Color(.userBubble))
                            .frame(height: thisMonth * Self.chartHeight)
                    }
                }
                .frame(width: 4)
                .frame(maxWidth: .infinity)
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

