import SwiftUI
import AVFoundation
#if os(macOS)
import AppKit
#endif

/// Compact capsule toolbar beneath a completed assistant response.
struct ResponseActionBar: View {
    let message: ChatMessage
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var speech = SpeechSynthesis.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.resolvedTheme) private var theme

    @State private var visible = false
    @State private var showDetails = false
    @State private var showSelectText = false
    @State private var showShareSheet = false
    @State private var feedbackTick = 0
    @State private var listenTick = 0
    @State private var shareTick = 0

    private var isListening: Bool {
        speech.isSpeaking(messageID: message.id)
    }

    private var shareText: String {
        SecretRedactor.redact(message.text)
    }

    private var shareItems: [Any] {
        var items: [Any] = [shareText]
        for att in message.attachments where att.isImage {
            if let image = UIImage(data: att.data) {
                items.append(image)
            }
        }
        return items
    }

    var body: some View {
        HStack(spacing: 2) {
            feedbackButton
                .opacity(visible ? 1 : 0)
                .offset(y: visible ? 0 : -4)
                .animation(appearAnimation.delay(reduceMotion ? 0 : 0.03), value: visible)
            listenButton
                .opacity(visible ? 1 : 0)
                .offset(y: visible ? 0 : -4)
                .animation(appearAnimation.delay(reduceMotion ? 0 : 0.06), value: visible)
            shareButton
                .opacity(visible ? 1 : 0)
                .offset(y: visible ? 0 : -4)
                .animation(appearAnimation.delay(reduceMotion ? 0 : 0.09), value: visible)
            moreMenu
                .opacity(visible ? 1 : 0)
                .offset(y: visible ? 0 : -4)
                .animation(appearAnimation.delay(reduceMotion ? 0 : 0.12), value: visible)
        }
        .padding(4)
        .background { actionBarSurface }
        .fixedSize()
        .opacity(visible ? 1 : 0)
        .accessibilityElement(children: .contain)
        .task {
            let delay = reduceMotion ? 0.0 : 0.14
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard !Task.isCancelled else { return }
            withAnimation(appearAnimation) { visible = true }
        }
        .sensoryFeedback(.selection, trigger: feedbackTick)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.45), trigger: listenTick)
        .sensoryFeedback(.selection, trigger: shareTick)
        .sheet(isPresented: $showDetails) {
            ResponseDetailsSheet(message: message, engine: engine)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSelectText) {
            NavigationStack {
                ScrollView {
                    Text(message.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle("Select text")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showSelectText = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showShareSheet) {
            ResponseShareSheet(items: shareItems)
        }
    }

    private var appearAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .spring(response: 0.22, dampingFraction: 0.82)
    }

    // MARK: - Surface

    @ViewBuilder
    private var actionBarSurface: some View {
        let shape = Capsule(style: .continuous)
        let scheme = colorScheme
        ZStack {
            if reduceTransparency {
                shape.fill(GlassChrome.tint(for: scheme, reduceTransparency: true))
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(GlassChrome.tint(for: scheme, reduceTransparency: false).opacity(usesImageBackground ? 1 : 0.85))
            }
        }
        .overlay {
            shape.strokeBorder(GlassChrome.border(for: scheme), lineWidth: 0.7)
        }
    }

    private var usesImageBackground: Bool {
        theme.backgroundConfig.kind == .image && theme.backgroundImage != nil
    }

    // MARK: - Feedback

    private var feedbackButton: some View {
        Menu {
            Button {
                engine.setFeedback(.good, for: message.id)
                feedbackTick &+= 1
            } label: {
                Label("Good response", systemImage: "hand.thumbsup")
            }
            Button {
                engine.setFeedback(.bad, for: message.id)
                feedbackTick &+= 1
            } label: {
                Label("Bad response", systemImage: "hand.thumbsdown")
            }
            Button {
                engine.setFeedback(.reported, for: message.id)
                feedbackTick &+= 1
            } label: {
                Label("Report issue", systemImage: "exclamationmark.bubble")
            }
            if message.feedback != nil {
                Divider()
                Button("Clear feedback") {
                    engine.setFeedback(nil, for: message.id)
                }
            }
        } label: {
            actionIcon(feedbackSymbol, active: message.feedback != nil, tint: feedbackTint)
        }
        .buttonStyle(ResponseActionButtonStyle())
        .accessibilityLabel("Rate response")
        .accessibilityValue(feedbackAccessibilityValue)
        .help("Rate response")
    }

    private var feedbackSymbol: String {
        switch message.feedback {
        case .good: return "checkmark.circle.fill"
        case .bad, .reported: return "xmark.circle.fill"
        case .none: return "checkmark"
        }
    }

    private var feedbackTint: Color? {
        switch message.feedback {
        case .good: return Theme.ok
        case .bad, .reported: return Theme.danger
        case .none: return nil
        }
    }

    private var feedbackAccessibilityValue: String {
        switch message.feedback {
        case .good: return "Marked good"
        case .bad: return "Marked bad"
        case .reported: return "Reported"
        case .none: return "No rating"
        }
    }

    // MARK: - Listen

    private var listenButton: some View {
        Button {
            listenTick &+= 1
            speech.toggle(messageID: message.id, text: message.text)
        } label: {
            actionIcon(
                isListening ? "stop.fill" : "speaker.wave.2",
                active: isListening,
                tint: nil
            )
            .background {
                if isListening {
                    Capsule(style: .continuous)
                        .fill(Theme.ResponseAction.listenActive)
                }
            }
        }
        .buttonStyle(ResponseActionButtonStyle())
        .contextMenu {
            Button {
                speech.toggle(messageID: message.id, text: message.text)
            } label: {
                Label(isListening ? "Pause" : "Play", systemImage: isListening ? "pause.fill" : "play.fill")
            }
            Button("Restart") {
                speech.restart(messageID: message.id, text: message.text)
            }
            Divider()
            Button(speech.includeCodeBlocks ? "Skip code blocks" : "Include code blocks") {
                speech.includeCodeBlocks.toggle()
            }
            Menu("Speech rate") {
                Button("Slow") { speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.75 }
                Button("Default") { speech.rate = AVSpeechUtteranceDefaultSpeechRate }
                Button("Fast") { speech.rate = AVSpeechUtteranceDefaultSpeechRate * 1.25 }
            }
        }
        .accessibilityLabel("Listen to response")
        .accessibilityValue(isListening ? "Playing" : "Stopped")
        .help("Listen to response")
    }

    // MARK: - Share

    private var shareButton: some View {
        Button {
            shareTick &+= 1
            showShareSheet = true
        } label: {
            actionIcon("square.and.arrow.up", active: false, tint: nil)
        }
        .buttonStyle(ResponseActionButtonStyle())
        .accessibilityLabel("Share response")
        .help("Share response")
    }

    // MARK: - More

    private var moreMenu: some View {
        Menu {
            Button {
                UIPasteboard.general.string = SecretRedactor.redact(message.text)
            } label: {
                Label("Copy response", systemImage: "doc.on.doc")
            }
            Button {
                UIPasteboard.general.string = SecretRedactor.redact(message.text)
            } label: {
                Label("Copy as Markdown", systemImage: "text.badge.checkmark")
            }
            Button {
                showSelectText = true
            } label: {
                Label("Select text", systemImage: "text.cursor")
            }

            Divider()

            if !engine.isRunning {
                Button {
                    engine.regenerate(assistantID: message.id)
                } label: {
                    Label("Regenerate", systemImage: "arrow.clockwise")
                }
                Button {
                    engine.send("continue")
                } label: {
                    Label("Continue response", systemImage: "text.append")
                }
                Button {
                    engine.branch(from: message.id)
                } label: {
                    Label("Create branch", systemImage: "arrow.triangle.branch")
                }
            }

            Button {
                showDetails = true
            } label: {
                Label("View details", systemImage: "info.circle")
            }

            Button {
                engine.setFeedback(.reported, for: message.id)
                feedbackTick &+= 1
            } label: {
                Label("Report", systemImage: "exclamationmark.triangle")
            }

            if !engine.isRunning {
                Divider()
                Button(role: .destructive) {
                    if speech.isSpeaking(messageID: message.id) { speech.stop() }
                    engine.deleteMessage(id: message.id)
                } label: {
                    Label("Delete response", systemImage: "trash")
                }
            }
        } label: {
            actionIcon("ellipsis", active: false, tint: nil)
        }
        .buttonStyle(ResponseActionButtonStyle())
        .accessibilityLabel("More response actions")
        .help("More response actions")
    }

    // MARK: - Icon cell

    private func actionIcon(_ systemName: String, active: Bool, tint: Color?) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(tint ?? (active ? Theme.ResponseAction.foregroundActive : Theme.ResponseAction.foreground))
            .frame(width: 38, height: 36)
            .contentShape(Rectangle())
            .animation(
                reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.22, dampingFraction: 0.82),
                value: active
            )
            .animation(
                reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.22, dampingFraction: 0.82),
                value: message.feedback
            )
    }
}

private struct ResponseActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .background {
                if configuration.isPressed {
                    Capsule(style: .continuous)
                        .fill(Theme.ResponseAction.pressed)
                }
            }
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

// MARK: - Share sheet

#if os(iOS)
private struct ResponseShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#else
private struct ResponseShareSheet: NSViewRepresentable {
    let items: [Any]

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let picker = NSSharingServicePicker(items: items)
        DispatchQueue.main.async {
            picker.show(relativeTo: .zero, of: view, preferredEdge: .minY)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif

// MARK: - Details

private struct ResponseDetailsSheet: View {
    let message: ChatMessage
    @ObservedObject var engine: AgentEngine

    var body: some View {
        NavigationStack {
            List {
                Section("Response") {
                    LabeledContent("Characters", value: "\(message.text.count)")
                    LabeledContent("Words", value: "\(message.text.split { $0.isWhitespace || $0.isNewline }.count)")
                    LabeledContent("Date", value: message.date.formatted(date: .abbreviated, time: .shortened))
                    if let feedback = message.feedback {
                        LabeledContent("Feedback", value: feedback.rawValue.capitalized)
                    }
                }
                Section("Model") {
                    LabeledContent("Provider", value: engine.activeProvider.displayName)
                    LabeledContent("Model", value: engine.selectedModel)
                    if let decision = engine.lastRoutingDecision {
                        LabeledContent("Routed", value: decision.modelID)
                        LabeledContent("Context", value: decision.contextPlan?.strategy.userLabel ?? "—")
                    }
                }
            }
            .navigationTitle("Details")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
