import SwiftUI

/// A single to-do entry.
struct TodoItem: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var isDone = false
}

/// The to-do list state of the input bar: a centered title, checkable tasks,
/// an "Add task" row and a Submit button. Rendered inside the composer's glass,
/// so it has no background of its own.
struct TodoWidget: View {
    var onClose: () -> Void
    var onSubmit: ([TodoItem]) -> Void = { _ in }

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
    /// Bumped on Submit to play a firmer haptic.
    @State private var submitCount = 0

    private static let checkboxSize: CGFloat = 26

    var body: some View {
        VStack(spacing: 12) {
            WidgetHeader(title: Text(title), closeLabel: "Close To-do List", onClose: onClose)

            VStack(alignment: .leading, spacing: 0) {
                ForEach($items) { $item in
                    taskRow($item)
                }
                addTaskRow
            }
            .padding(.horizontal, 10)

            WidgetPrimaryButton("Submit") {
                submitCount += 1
                onSubmit(items)
            }
        }
        .padding(10)
        .sensoryFeedback(.selection, trigger: toggleCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: submitCount)
    }

    // MARK: Rows

    private func taskRow(_ item: Binding<TodoItem>) -> some View {
        Button {
            withAnimation(.snappy) { item.wrappedValue.isDone.toggle() }
            toggleCount += 1
        } label: {
            HStack(spacing: 14) {
                checkbox(isDone: item.wrappedValue.isDone)
                Text(item.wrappedValue.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item.wrappedValue.isDone ? .isSelected : [])
    }

    private func checkbox(isDone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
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

    private var addTaskRow: some View {
        HStack(spacing: 14) {
            LucideImage(.plus, size: 22)
                .foregroundStyle(.tertiary)
                .frame(width: Self.checkboxSize, height: Self.checkboxSize)

            TextField("Add task", text: $newTask)
                .focused($isAddingTask)
                .submitLabel(.done)
                .onSubmit(addTask)
                .typingHaptic(for: newTask)
        }
        .padding(.vertical, 10)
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
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
