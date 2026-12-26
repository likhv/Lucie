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
    case brain
    case ghost
    case messageCircle = "message-circle"
    case copy
    case volume1 = "volume-1"
    case thumbsUp = "thumbs-up"
    case thumbsDown = "thumbs-down"
    case share
    case plus
    case audioLines = "audio-lines"
    case chevronLeft = "chevron-left"
    case chevronRight = "chevron-right"
    case arrowUp = "arrow-up"
    case layoutGrid = "layout-grid"
    case camera
    case image
    case paperclip
    case check
    case x
    case ellipsis
    case minus
    case checkCheck = "check-check"
    case eggFried = "egg-fried"
    case feather
    case smile
    case timer
    case droplet
    case moon
    case wind
    case pill
    case dumbbell
    case bookOpen = "book-open"
    case heart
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
        ChatMessage(role: .assistant, text: "Hi! I’m here whenever you want to plan, track or check in on something."),
        ChatMessage(role: .user, text: "Let’s do a quick check-in"),
        ChatMessage(role: .assistant, text: "Sure. Pick what you’d like to start below, and I’ll take it from there.", workedFor: .seconds(3))
    ]
    @State private var draft = ""
    @State private var mode: ChatMode = .standard
    /// Which composer popup is open, if any (attachments or widgets).
    @State private var activeMenu: ComposerMenu?
    @Namespace private var switcherNamespace
    /// Measured height of the composer (plus its bottom gap), mirrored into the bottom bar.
    @State private var composerHeight: CGFloat = 60
    /// Shows the Brain overview, opened from the toolbar's brain button.
    @State private var isBrainPresented = false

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
            // Tapping the conversation closes an open composer popup.
            // Applied before the composer bar so it never blocks the popup itself.
            .dismissesComposerMenu($activeMenu)
            .toolbar { toolbarContent }
            .navigationBarTitleDisplayMode(.inline)
            // Reserve the composer's height as a bottom bar, so messages scroll
            // above it and get the scroll edge effect behind it.
            .safeAreaBar(edge: .bottom) {
                Color.clear.frame(height: composerHeight)
            }
            // The composer itself lives in a full-screen overlay rather than inside
            // the bar: its popups float above its bounds, and touches outside a
            // bar's own frame never reach it.
            .overlay(alignment: .bottom) {
                Composer(
                    text: $draft,
                    activeMenu: $activeMenu,
                    onSend: send,
                    onSelectAttachment: selectAttachment,
                    onSelectWidget: selectWidget
                )
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    // Geometry reports the final size at once, so ease the reserved
                    // space toward it; the chat then glides instead of jumping.
                    withAnimation(.smooth(duration: 0.45)) { composerHeight = height }
                }
            }
            // Pushed onto this stack, so it slides in with a back button.
            .navigationDestination(isPresented: $isBrainPresented) {
                BrainView()
            }
            // Leaving the Brain screen any way (back button, edge swipe,
            // "Back to conversation") gets a light tap. Opening is already
            // covered by the Memory button's tap.
            .sensoryFeedback(.impact(weight: .light), trigger: isBrainPresented) { wasPresented, isPresented in
                wasPresented && !isPresented
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { isBrainPresented = true } label: {
                Label { Text("Memory") } icon: { LucideImage(.brain) }
            }
            .hapticTap()
        }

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
        .hapticTap()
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
        withAnimation(.bouncy) { activeMenu = nil }
        // Hook up camera, photo picker, file importer, etc. here.
    }

    private func selectWidget(_ option: WidgetOption) {
        withAnimation(.bouncy) { activeMenu = nil }
        // Insert or launch the selected widget here.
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
                .hapticTap()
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
            .hapticTap()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private func actionButton(_ title: LocalizedStringKey, icon lucide: Lucide, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { icon(lucide) }
        }
        .hapticTap()
    }

    private func icon(_ lucide: Lucide) -> some View {
        LucideImage(lucide, size: 18, relativeTo: .subheadline)
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}

#Playground {
    _ = 1 + 2
}
