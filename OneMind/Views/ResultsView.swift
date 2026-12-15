import SwiftUI
import AVFoundation

struct ResultsView: View {
    @Bindable var viewModel: ProcessingViewModel
    @State private var selectedTab = 0
    @State private var chatInput = ""
    @State private var showCopiedToast = false
    @FocusState private var isEditorFocused: Bool
    @FocusState private var isChatFocused: Bool

    private let tabs = [
        ("Audio", "waveform"),
        ("Summary", "text.quote"),
        ("Transcript", "doc.text"),
        ("Source", "waveform.badge.mic")
    ]

    var body: some View {
        HStack(spacing: 0) {
            mainPanel
            if viewModel.creationMode == .refining {
                refinementPanel
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.88), value: viewModel.creationMode)
        .overlay(alignment: .top) {
            if showCopiedToast {
                CopiedToast()
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            withAnimation { showCopiedToast = false }
                        }
                    }
            }
        }
    }

    private var mainPanel: some View {
        VStack(spacing: 0) {
            headerSection
            Divider().opacity(0.06)
            tabBarSection
            Divider().opacity(0.04)
            contentSection
        }
        .frame(maxWidth: viewModel.creationMode == .refining ? 540 : .infinity)
    }

    private var headerSection: some View {
        HStack(spacing: 14) {
            SuccessIcon()

            VStack(alignment: .leading, spacing: 2) {
                Text("Creation Complete")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                Text(headerSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }

            Spacer()

            headerActions
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var headerSubtitle: String {
        switch viewModel.creationMode {
        case .viewing: return "Edit summary or refine with AI"
        case .editing: return "Editing summary text"
        case .refining: return "AI refinement active"
        case .regenerating: return "Generating audio..."
        }
    }

    @ViewBuilder
    private var headerActions: some View {
        HStack(spacing: 8) {
            switch viewModel.creationMode {
            case .viewing:
                ActionButton(icon: "sparkles", title: "Refine with AI", style: .ghost) {
                    viewModel.openRefinePanel()
                }

            case .editing:
                ActionButton(title: "Cancel", style: .ghost) {
                    viewModel.cancelEditing()
                }
                ActionButton(icon: "arrow.clockwise", title: "Regenerate", style: .accent) {
                    Task { await viewModel.saveAndRegenerate() }
                }
                .disabled(!viewModel.hasUnsavedChanges || viewModel.isProcessing)

            case .refining:
                ActionButton(title: "Close", style: .ghost) {
                    viewModel.closeRefinePanel()
                }
                ActionButton(icon: "waveform", title: "Generate Audio", style: .accent) {
                    Task { await viewModel.applyAndGenerateAudio() }
                }
                .disabled(viewModel.isProcessing)

            case .regenerating:
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.65)
                    Text("Generating...")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 12)
            }
        }
    }

    private var tabBarSection: some View {
        HStack(spacing: 4) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                TabPill(title: tab.0, icon: tab.1, isSelected: selectedTab == index) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                        selectedTab = index
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private var contentSection: some View {
        ScrollView {
            VStack(spacing: 16) {
                switch selectedTab {
                case 0: audioContent
                case 1: summaryContent
                case 2: transcriptContent
                case 3: sourceAudioContent
                default: EmptyView()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private var audioContent: some View {
        VStack(spacing: 16) {
            if let url = viewModel.state.output.synthesizedAudioURL {
                AudioCard(
                    url: url,
                    title: "Generated Summary",
                    isPlaying: viewModel.isPlaying && viewModel.currentPlayingURL == url,
                    onToggle: { viewModel.togglePlayback(for: url) }
                )
            }
            fileActionsRow
        }
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel("Summary")
                Spacer()
                if viewModel.creationMode == .viewing {
                    ActionButton(icon: "pencil", title: "Edit", style: .ghost) {
                        viewModel.startEditing()
                    }
                }
            }

            if viewModel.creationMode == .editing || viewModel.creationMode == .refining {
                editableSummaryEditor
            } else {
                readOnlySummary
            }

            statsRow
        }
    }

    private var editableSummaryEditor: some View {
        TextEditor(text: $viewModel.editedSummary)
            .font(.system(size: 14))
            .lineSpacing(5)
            .foregroundStyle(.white.opacity(0.9))
            .scrollContentBackground(.hidden)
            .focused($isEditorFocused)
            .frame(minHeight: 160, maxHeight: 280)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.white.opacity(0.025))
                    .strokeBorder(
                        isEditorFocused ? Color.accentColor.opacity(0.4) : .white.opacity(0.06),
                        lineWidth: 1
                    )
            )
            .onAppear { isEditorFocused = true }
    }

    private var readOnlySummary: some View {
        Text(viewModel.state.output.summaryText ?? "")
            .font(.system(size: 14))
            .lineSpacing(5)
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.white.opacity(0.025))
                    .strokeBorder(.white.opacity(0.05), lineWidth: 1)
            )
    }

    private var statsRow: some View {
        let text = viewModel.creationMode == .editing || viewModel.creationMode == .refining
            ? viewModel.editedSummary
            : (viewModel.state.output.summaryText ?? "")
        let wordCount = text.split(separator: " ").count
        let readTime = max(1, wordCount / 150)

        return HStack(spacing: 16) {
            StatBadge(icon: "text.word.spacing", value: "\(wordCount)", label: "words")
            StatBadge(icon: "clock", value: "~\(readTime)", label: "min read")
            Spacer()
        }
    }

    private var transcriptContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel("Original Transcript")
                Spacer()
                ActionButton(icon: "doc.on.doc", style: .ghost) {
                    copyToClipboard(viewModel.state.output.transcriptionText ?? "")
                }
            }

            ScrollView {
                Text(viewModel.state.output.transcriptionText ?? "")
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.white.opacity(0.025))
                    .strokeBorder(.white.opacity(0.05), lineWidth: 1)
            )
        }
    }

    private var sourceAudioContent: some View {
        VStack(spacing: 16) {
            if let url = viewModel.state.output.extractedAudioURL {
                AudioCard(
                    url: url,
                    title: "Source Audio",
                    isPlaying: viewModel.isPlaying && viewModel.currentPlayingURL == url,
                    onToggle: { viewModel.togglePlayback(for: url) },
                    variant: .secondary
                )
            }
        }
    }

    private var fileActionsRow: some View {
        HStack(spacing: 10) {
            if let url = viewModel.state.output.synthesizedAudioURL {
                ActionButton(icon: "folder", title: "Finder", style: .ghost) {
                    revealInFinder(url)
                }
                ActionButton(icon: "square.and.arrow.up", title: "Share", style: .ghost) {
                    shareFile(url)
                }
            }
        }
    }

    private var refinementPanel: some View {
        VStack(spacing: 0) {
            refinementHeader
            Divider().opacity(0.06)
            refinementMessages
            Divider().opacity(0.06)
            refinementInput
        }
        .frame(width: 360)
        .background(Color(white: 0.065))
    }

    private var refinementHeader: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.purple.opacity(0.3), .purple.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 28, height: 28)
                Image(systemName: "sparkles")
                    .font(.system(size: 12))
                    .foregroundStyle(.purple)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("AI Refinement")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Uses transcript to optimize")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
            }
            Spacer()
            if viewModel.isProcessing {
                ProgressView().scaleEffect(0.6)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var refinementMessages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(viewModel.chatMessages) { msg in
                        MessageBubble(
                            message: msg,
                            isLoading: viewModel.isProcessing && msg.content.isEmpty && msg.role == "assistant"
                        )
                        .id(msg.id)
                    }
                }
                .padding(18)
            }
            .onChange(of: viewModel.chatMessages.count) { _, _ in
                if let last = viewModel.chatMessages.last {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var refinementInput: some View {
        HStack(spacing: 12) {
            TextField("e.g. Make it shorter, focus on key points...", text: $chatInput)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isChatFocused)
                .onSubmit { sendRefinement() }
                .disabled(viewModel.isProcessing)

            Button(action: sendRefinement) {
                ZStack {
                    Circle()
                        .fill(canSendRefinement ? Color.accentColor : .white.opacity(0.1))
                        .frame(width: 28, height: 28)
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(canSendRefinement ? .white : .white.opacity(0.3))
                }
            }
            .buttonStyle(.plain)
            .disabled(!canSendRefinement)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var canSendRefinement: Bool {
        !chatInput.isEmpty && !viewModel.isProcessing
    }

    private func sendRefinement() {
        guard canSendRefinement else { return }
        let text = chatInput
        chatInput = ""
        Task { await viewModel.sendRefinementRequest(text) }
    }

    private func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation { showCopiedToast = true }
    }

    private func revealInFinder(_ url: URL) {
        NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
    }

    private func shareFile(_ url: URL) {
        let picker = NSSharingServicePicker(items: [url])
        if let window = NSApp.keyWindow, let contentView = window.contentView {
            picker.show(relativeTo: .zero, of: contentView, preferredEdge: .minY)
        }
    }
}

struct SuccessIcon: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color.green.opacity(0.1))
                .frame(width: 40, height: 40)
            Circle()
                .strokeBorder(Color.green.opacity(0.3), lineWidth: 1)
                .frame(width: 40, height: 40)
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.green)
        }
    }
}

struct TabPill: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? .white : .white.opacity(0.45))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isSelected ? .white.opacity(0.1) : .clear)
            )
        }
        .buttonStyle(.plain)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.4))
            .textCase(.uppercase)
            .tracking(0.5)
    }
}

struct StatBadge: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text("\(value) \(label)")
                .font(.system(size: 11))
        }
        .foregroundStyle(.white.opacity(0.35))
    }
}

struct ActionButton: View {
    var icon: String?
    var title: String?
    let style: Style
    let action: () -> Void

    enum Style { case ghost, accent }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 11))
                }
                if let title = title {
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .foregroundStyle(style == .accent ? .white : .white.opacity(0.7))
            .padding(.horizontal, style == .accent ? 14 : 10)
            .padding(.vertical, 7)
            .background(background)
        }
        .buttonStyle(ScaleButtonStyle())
    }

    @ViewBuilder
    private var background: some View {
        if style == .accent {
            RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            RoundedRectangle(cornerRadius: 7)
                .fill(.white.opacity(0.05))
        }
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct AudioCard: View {
    let url: URL
    let title: String
    let isPlaying: Bool
    let onToggle: () -> Void
    var variant: Variant = .primary

    enum Variant { case primary, secondary }

    @State private var duration: TimeInterval = 0
    @State private var fileSize: String = ""

    var body: some View {
        HStack(spacing: 14) {
            playButton
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                HStack(spacing: 10) {
                    Label(formatDuration(duration), systemImage: "clock")
                    Label(fileSize, systemImage: "doc")
                }
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
            }
            Spacer()
            MiniWaveform(isAnimating: isPlaying)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.white.opacity(0.03))
                .strokeBorder(.white.opacity(0.06), lineWidth: 1)
        )
        .onAppear { loadInfo() }
    }

    private var playButton: some View {
        Button(action: onToggle) {
            ZStack {
                Circle()
                    .fill(variant == .primary
                        ? LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 42, height: 42)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .offset(x: isPlaying ? 0 : 1)
            }
        }
        .buttonStyle(ScaleButtonStyle())
    }

    private func loadInfo() {
        Task {
            let asset = AVURLAsset(url: url)
            if let d = try? await asset.load(.duration) {
                await MainActor.run { duration = CMTimeGetSeconds(d) }
            }
            if let attr = try? FileManager.default.attributesOfItem(atPath: url.path),
               let size = attr[.size] as? Int64 {
                await MainActor.run { fileSize = ByteCountFormatter.string(fromByteCount: size, countStyle: .file) }
            }
        }
    }

    private func formatDuration(_ s: TimeInterval) -> String {
        String(format: "%d:%02d", Int(s) / 60, Int(s) % 60)
    }
}

struct MiniWaveform: View {
    let isAnimating: Bool
    @State private var heights: [CGFloat] = (0..<10).map { _ in CGFloat.random(in: 6...24) }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.accentColor.opacity(0.5))
                    .frame(width: 2.5, height: heights[i])
            }
        }
        .frame(height: 28)
        .onAppear { if isAnimating { animate() } }
        .onChange(of: isAnimating) { _, v in if v { animate() } }
    }

    private func animate() {
        Task {
            while isAnimating {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        heights = (0..<10).map { _ in CGFloat.random(in: 6...24) }
                    }
                }
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
    }
}

struct MessageBubble: View {
    let message: RefinementMessage
    let isLoading: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if message.role == "user" { Spacer(minLength: 48) }

            VStack(alignment: message.role == "user" ? .trailing : .leading, spacing: 6) {
                if message.role != "user" && message.role != "system" {
                    Text("AI")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.purple.opacity(0.7))
                }

                if isLoading {
                    LoadingDots()
                } else {
                    Text(message.content)
                        .font(.system(size: 13))
                        .lineSpacing(4)
                        .foregroundStyle(.white.opacity(message.role == "user" ? 0.95 : 0.8))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(bubbleBackground)

            if message.role != "user" { Spacer(minLength: 48) }
        }
    }

    private var bubbleBackground: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(message.role == "user"
                ? Color.accentColor.opacity(0.2)
                : message.role == "system"
                    ? .purple.opacity(0.1)
                    : .white.opacity(0.05)
            )
    }
}

struct LoadingDots: View {
    @State private var phase = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(.white.opacity(0.5))
                    .frame(width: 5, height: 5)
                    .offset(y: phase == i ? -3 : 0)
            }
        }
        .frame(height: 16)
        .onAppear { animate() }
    }

    private func animate() {
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            withAnimation(.easeInOut(duration: 0.2)) {
                phase = (phase + 1) % 3
            }
        }
    }
}

struct CopiedToast: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Copied to clipboard")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color(white: 0.15))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        )
        .padding(.top, 12)
    }
}
