import SwiftUI

/// A single to-do entry.
struct TodoItem: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var isDone = false
}

/// The to-do list state of the input bar: a title, checkable tasks, an "Add task"
/// row and a close button that returns to the regular message bar.
/// Rendered inside the composer's glass, so it has no background of its own.
struct TodoWidget: View {
    var onClose: () -> Void

    @State private var title = "Test assignment"
    @State private var items: [TodoItem] = [
        TodoItem(title: "Website Wireframes", isDone: true),
        TodoItem(title: "User Interface Kit"),
        TodoItem(title: "Style Guide Creation"),
    ]
    @State private var newTask = ""
    @FocusState private var isAddingTask: Bool

    /// Bumped on every check/uncheck to play a selection haptic.
    @State private var toggleCount = 0

    private static let checkboxSize: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 6)

            ForEach($items) { $item in
                taskRow($item)
            }

            addTaskRow
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .sensoryFeedback(.selection, trigger: toggleCount)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.headline)
                .lineLimit(1)

            Spacer(minLength: 12)

            Button(action: onClose) {
                Label { Text("Close To-do List") } icon: { LucideImage(.x, size: 20) }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.black.opacity(0.8), in: .circle)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Rows

    private func taskRow(_ item: Binding<TodoItem>) -> some View {
        Button {
            withAnimation(.snappy) { item.wrappedValue.isDone.toggle() }
            toggleCount += 1
        } label: {
            HStack(spacing: 12) {
                checkbox(isDone: item.wrappedValue.isDone)
                Text(item.wrappedValue.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item.wrappedValue.isDone ? .isSelected : [])
    }

    private func checkbox(isDone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return ZStack {
            if isDone {
                shape.fill(Color(.userBubble))
                LucideImage(.check, size: 14)
                    .foregroundStyle(Color(.userBubbleText))
                    .transition(.scale.combined(with: .opacity))
            } else {
                shape.strokeBorder(.secondary, lineWidth: 1.5)
            }
        }
        .frame(width: Self.checkboxSize, height: Self.checkboxSize)
    }

    private var addTaskRow: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: Self.checkboxSize, height: Self.checkboxSize)

            TextField("Add task", text: $newTask)
                .focused($isAddingTask)
                .submitLabel(.done)
                .onSubmit(addTask)
                .typingHaptic(for: newTask)
        }
        .padding(.vertical, 9)
    }

    private func addTask() {
        let trimmed = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(.snappy) {
            items.append(TodoItem(title: trimmed))
        }
        newTask = ""
        // Stay in the field so several tasks can be added in a row.
        isAddingTask = true
    }
}

#Preview {
    TodoWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
