import SwiftUI
import Playgrounds

// MARK: - Model

struct ChatMessage: Identifiable {
    enum Role {
        case user
        case assistant
    }

    let id = UUID()
    let role: Role
    let text: String
    /// Optional duration the assistant spent "thinking" before replying.
    var workedFor: Duration? = nil
}

// MARK: - Lucide Icons

/// Lucide icons stored in Assets.xcassets. Each asset is named exactly like
/// its Lucide icon (e.g. `message-circle.svg` → asset "message-circle").
/// Set each image set to "Render As: Template Image" and
/// "Preserve Vector Data" so it can be tinted and scaled.
enum Lucide: String {
    case menu
    case search
    case ghost
    case messageCircle = "message-circle"
    case copy
    case volume1 = "volume-1"
    case thumbsUp = "thumbs-up"
    case thumbsDown = "thumbs-down"
    case share
    case plus
    case audioLines = "audio-lines"
    case chevronRight = "chevron-right"
    case arrowUp = "arrow-up"
}

/// Renders a Lucide icon as a tintable template image. The size scales
/// with Dynamic Type, using the given text style as reference.
struct LucideImage: View {
    let icon: Lucide
    @ScaledMetric private var size: CGFloat

    init(_ icon: Lucide, size: CGFloat = 22, relativeTo textStyle: Font.TextStyle = .body) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
    }

    var body: some View {
        Image(icon.rawValue)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Screen

struct ContentView: View {
    enum ChatMode {
        case temporary
        case standard
    }

    @State private var messages: [ChatMessage] = [
        ChatMessage(role: .assistant, text: "I can help you pull up places, routes and anything else around you."),
        ChatMessage(role: .user, text: "Let’s run short breathing"),
        ChatMessage(role: .assistant, text: "Two minutes of box breathing is ready. Tap Start when you're set.", workedFor: .seconds(5))
    ]
    @State private var draft = ""
    @State private var mode: ChatMode = .standard
    @State private var isAttachmentMenuPresented = false
    @Namespace private var switcherNamespace

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(messages) { message in
                        switch message.role {
                        case .user:
                            UserBubble(text: message.text)
                        case .assistant:
                            AssistantMessage(message: message)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                // Breathing room between the last message and the composer.
                .padding(.bottom, 24)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .toolbar { toolbarContent }
            .navigationBarTitleDisplayMode(.inline)
            // Composer floats over the scroll content with Liquid Glass.
            .safeAreaBar(edge: .bottom) {
                Composer(
                    text: $draft,
                    isAttachmentMenuPresented: $isAttachmentMenuPresented,
                    onSend: send
                )
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        // Covers the whole screen, including the composer, like the Messages "+" menu.
        .overlay(alignment: .bottomLeading) {
            if isAttachmentMenuPresented {
                ZStack(alignment: .bottomLeading) {
                    // A tap anywhere outside the menu dismisses it.
                    Color.clear
                        .contentShape(.rect)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.bouncy) { isAttachmentMenuPresented = false }
                        }
                        .accessibilityHidden(true)

                    AttachmentMenu(onSelect: selectAttachment)
                        .glassEffect(.regular, in: .rect(cornerRadius: 34))
                        // Same insets as the composer, so the menu's bottom-leading
                        // corner lines up with it and covers the "+" button.
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                        .transition(.scale(scale: 0.2, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {} label: {
                Label { Text("Menu") } icon: { LucideImage(.menu) }
            }
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {} label: {
                Label { Text("Search") } icon: { LucideImage(.search) }
            }
        }

        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        // A single custom item, so the toolbar keeps its glass capsule but
        // renders the switcher's own colors instead of restyling the buttons.
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 4) {
                modeButton(.temporary, title: "Temporary Chat", icon: .ghost)
                modeButton(.standard, title: "Chat", icon: .messageCircle)
            }
        }
    }

    private func modeButton(_ value: ChatMode, title: LocalizedStringKey, icon: Lucide) -> some View {
        let isSelected = mode == value
        return Button {
            withAnimation(.snappy) { mode = value }
        } label: {
            LucideImage(icon)
                .foregroundStyle(isSelected ? Color(.switcherSelectedIcon) : Color.primary)
                .frame(width: 40, height: 40)
                .background {
                    if isSelected {
                        // Slides between the two options when the mode changes.
                        Circle()
                            .fill(Color(.switcherSelected))
                            .matchedGeometryEffect(id: "selection", in: switcherNamespace)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Actions

    private func send() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation {
            messages.append(ChatMessage(role: .user, text: trimmed))
        }
        draft = ""
    }

    private func selectAttachment(_ option: AttachmentOption) {
        withAnimation(.bouncy) { isAttachmentMenuPresented = false }
        // Hook up camera, photo picker, file importer, etc. here.
    }
}

// MARK: - Message Views

private struct UserBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundStyle(Color(.userBubbleText))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.userBubble), in: .rect(cornerRadius: 22))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 48)
            .textSelection(.enabled)
    }
}

private struct AssistantMessage: View {
    let message: ChatMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let workedFor = message.workedFor {
                Button {
                    // Show reasoning details.
                } label: {
                    HStack(spacing: 4) {
                        Text("Worked for \(workedFor.formatted(.units(allowed: [.seconds], width: .wide)))")
                        LucideImage(.chevronRight, size: 14, relativeTo: .subheadline)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(message.text)
                .textSelection(.enabled)

            MessageActions(text: message.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MessageActions: View {
    let text: String

    var body: some View {
        HStack(spacing: 20) {
            actionButton("Copy", icon: .copy) {
                UIPasteboard.general.string = text
            }
            actionButton("Read Aloud", icon: .volume1) {}
            actionButton("Good Response", icon: .thumbsUp) {}
            actionButton("Bad Response", icon: .thumbsDown) {}
            ShareLink(item: text) {
                Label { Text("Share") } icon: { icon(.share) }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private func actionButton(_ title: LocalizedStringKey, icon lucide: Lucide, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { icon(lucide) }
        }
    }

    private func icon(_ lucide: Lucide) -> some View {
        LucideImage(lucide, size: 18, relativeTo: .subheadline)
    }
}

// MARK: - Composer

private struct Composer: View {
    @Binding var text: String
    @Binding var isAttachmentMenuPresented: Bool
    var onSend: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        inputBar
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
            .animation(.snappy, value: text.isEmpty)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button {
                isFocused = false
                withAnimation(.bouncy) { isAttachmentMenuPresented = true }
            } label: {
                Label { Text("Add Attachment") } icon: { LucideImage(.plus, size: 24) }
            }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 36)
            .foregroundStyle(.primary)

            TextField("Type a message…", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .focused($isFocused)
                .submitLabel(.send)
                .onSubmit(onSend)
                .padding(.vertical, 8)

            if text.isEmpty {
                Button {} label: {
                    Label { Text("Voice") } icon: { LucideImage(.audioLines, size: 20) }
                }
                .labelStyle(.iconOnly)
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.25), in: .circle)
            } else {
                Button(action: onSend) {
                    Label { Text("Send") } icon: { LucideImage(.arrowUp, size: 20) }
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.tint, in: .circle)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

// MARK: - Attachment Menu

enum AttachmentOption: String, CaseIterable, Identifiable {
    case camera
    case photos
    case files
    case location

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .camera: "Camera"
        case .photos: "Photos"
        case .files: "Files"
        case .location: "Location"
        }
    }
}

/// Glass panel that grows out of the composer, similar to the Messages "+" menu.
private struct AttachmentMenu: View {
    var onSelect: (AttachmentOption) -> Void

    @ScaledMetric(relativeTo: .title3) private var illustrationSize: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(AttachmentOption.allCases) { option in
                Button {
                    onSelect(option)
                } label: {
                    HStack(spacing: 20) {
                        // Placeholder until the custom illustrations are ready.
                        Circle()
                            .fill(.quaternary)
                            .frame(width: illustrationSize, height: illustrationSize)
                            .accessibilityHidden(true)

                        Text(option.title)
                            .font(.title3)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(width: 280)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}

#Playground {
    _ = 1 + 2
}
