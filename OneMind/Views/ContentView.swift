import SwiftUI
import UniformTypeIdentifiers

enum InputMode: String, CaseIterable {
    case media = "Media"
    case document = "Document"
    case text = "Text"

    var icon: String {
        switch self {
        case .media: return "film"
        case .document: return "doc.text"
        case .text: return "text.cursor"
        }
    }

    var fileTypes: [UTType] {
        switch self {
        case .media: return [.movie, .video, .audio, .mp3, .wav, .mpeg4Audio, .quickTimeMovie, .mpeg4Movie]
        case .document: return [.pdf, .plainText, .rtf]
        case .text: return []
        }
    }
}

struct ContentView: View {
    @State private var viewModel = ProcessingViewModel()
    @State private var inputMode: InputMode = .media
    @State private var showFileImporter = false
    @FocusState private var isTextEditorFocused: Bool

    var body: some View {
        ZStack {
            backgroundGradient
            VStack(spacing: 0) {
                headerBar
                Divider().opacity(0.06)
                mainContent
            }
        }
        .frame(minWidth: 880, minHeight: 660)
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: inputMode.fileTypes, allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                _ = url.startAccessingSecurityScopedResource()
                viewModel.setInputFile(url)
            }
        }
        .task { await viewModel.checkModels() }
    }

    private var backgroundGradient: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.08)
            RadialGradient(colors: [Color.accentColor.opacity(0.06), .clear], center: .topLeading, startRadius: 0, endRadius: 500)
            RadialGradient(colors: [Color.purple.opacity(0.04), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 400)
        }
        .ignoresSafeArea()
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [Color.accentColor.opacity(0.3), Color.purple.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 32, height: 32)
                    Image(systemName: "waveform.circle.fill").font(.system(size: 18)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("OneMind").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    Text("Audio Summary Studio").font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
                }
            }
            Spacer()
            if viewModel.state.stage != .idle || viewModel.state.input != nil {
                Button(action: { viewModel.reset() }) {
                    HStack(spacing: 5) { Image(systemName: "plus"); Text("New") }
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(HeaderButtonStyle())
            }
            if !viewModel.allModelsReady && !viewModel.isCheckingModels {
                Button(action: { Task { await viewModel.downloadModels() } }) {
                    HStack(spacing: 6) {
                        if viewModel.isDownloadingModels { ProgressView().scaleEffect(0.6) }
                        else { Circle().fill(.orange).frame(width: 6, height: 6) }
                        Text(viewModel.isDownloadingModels ? "Downloading..." : "Models needed")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(.orange.opacity(0.15)).strokeBorder(.orange.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain).disabled(viewModel.isDownloadingModels)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder
    private var mainContent: some View {
        switch viewModel.state.stage {
        case .idle:
            if viewModel.state.input == nil { inputSelectionView }
            else { readyToProcessView }
        case .complete: ResultsView(viewModel: viewModel)
        case .failed: errorView
        default: processingView
        }
    }

    private var inputSelectionView: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 24) {
                inputModeSelector
                inputArea
            }
            .frame(maxWidth: 520)
            Spacer()
        }
        .padding(32)
    }

    private var inputModeSelector: some View {
        HStack(spacing: 4) {
            ForEach(InputMode.allCases, id: \.self) { mode in
                Button(action: { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { inputMode = mode } }) {
                    VStack(spacing: 3) {
                        Image(systemName: mode.icon).font(.system(size: 13))
                        Text(mode.rawValue).font(.system(size: 10, weight: inputMode == mode ? .semibold : .medium))
                    }
                    .foregroundStyle(inputMode == mode ? .white : .white.opacity(0.45))
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(inputMode == mode ? .white.opacity(0.1) : .clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.04)))
    }

    @ViewBuilder
    private var inputArea: some View {
        switch inputMode {
        case .media, .document:
            FileDropZone(mode: inputMode, onTap: { showFileImporter = true })
                .onDrop(of: inputMode.fileTypes, isTargeted: nil) { handleDrop($0) }
        case .text:
            TextInputArea(text: $viewModel.directTextInput, isFocused: $isTextEditorFocused) {
                let trimmed = viewModel.directTextInput.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { viewModel.setTextInput(trimmed) }
            }
        }
    }

    private var readyToProcessView: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 24) {
                InputPreviewCard(description: viewModel.inputDescription, input: viewModel.state.input) { viewModel.reset() }
                Button(action: { Task { await viewModel.process() } }) {
                    HStack(spacing: 10) {
                        Image(systemName: "wand.and.stars")
                        Text("Generate Audio Summary")
                    }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 28).padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(viewModel.canProcess
                                ? LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                : LinearGradient(colors: [.gray.opacity(0.3), .gray.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                }
                .buttonStyle(ScaleButtonStyle()).disabled(!viewModel.canProcess)
            }
            .frame(maxWidth: 480)
            Spacer()
        }
        .padding(32)
    }

    private var processingView: some View {
        VStack(spacing: 0) {
            Spacer()
            PipelineProgressView(currentStage: viewModel.state.stage, progress: viewModel.state.progress)
            Spacer()
        }
        .padding(32)
    }

    private var errorView: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 20) {
                ZStack {
                    Circle().fill(Color.red.opacity(0.12)).frame(width: 64, height: 64)
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 28)).foregroundStyle(.red)
                }
                VStack(spacing: 6) {
                    Text("Processing Failed").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    Text(viewModel.state.error?.message ?? "An error occurred")
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
                }
                Button(action: { viewModel.reset() }) {
                    Text("Try Again").font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(HeaderButtonStyle())
            }
            .frame(maxWidth: 360)
            Spacer()
        }
        .padding(32)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        for type in inputMode.fileTypes {
            if provider.hasItemConformingToTypeIdentifier(type.identifier) {
                provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                    if let url = item as? URL { DispatchQueue.main.async { viewModel.setInputFile(url) } }
                }
                return true
            }
        }
        return false
    }
}

struct FileDropZone: View {
    let mode: InputMode
    let onTap: () -> Void
    @State private var isHovering = false
    @State private var pulsePhase: CGFloat = 0

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color.accentColor.opacity(0.2), .clear], center: .center, startRadius: 0, endRadius: 55))
                        .frame(width: 110, height: 110).scaleEffect(1 + pulsePhase * 0.08).opacity(0.9 - pulsePhase * 0.3)
                    Circle().strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).frame(width: 72, height: 72)
                    Image(systemName: mode.icon).font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(0.8))
                }
                VStack(spacing: 3) {
                    Text("Drop \(mode.rawValue.lowercased()) here").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    Text("or click to browse").font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                }
                HStack(spacing: 5) {
                    let formats = mode == .media ? ["MP4", "MOV", "MP3", "WAV"] : ["PDF", "TXT", "MD"]
                    ForEach(formats, id: \.self) { f in
                        Text(f).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(.white.opacity(0.05)))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 300).padding(36)
            .background(
                RoundedRectangle(cornerRadius: 16).fill(.white.opacity(isHovering ? 0.045 : 0.02))
                    .strokeBorder(LinearGradient(colors: [.white.opacity(isHovering ? 0.16 : 0.08), .white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.2)) { isHovering = h } }
        .onAppear { withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { pulsePhase = 1 } }
    }
}

struct TextInputArea: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            TextEditor(text: $text)
                .font(.system(size: 14)).lineSpacing(4).foregroundStyle(.white.opacity(0.9))
                .scrollContentBackground(.hidden).focused(isFocused)
                .frame(minHeight: 180, maxHeight: 260).padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.02))
                        .strokeBorder(isFocused.wrappedValue ? Color.accentColor.opacity(0.35) : .white.opacity(0.06), lineWidth: 1)
                )
            HStack {
                Text("\(text.split(separator: " ").count) words").font(.system(size: 10)).foregroundStyle(.white.opacity(0.3))
                Spacer()
                Button(action: onSubmit) {
                    HStack(spacing: 5) { Image(systemName: "arrow.right.circle.fill"); Text("Continue") }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(text.isEmpty ? .white.opacity(0.3) : .white)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 7).fill(text.isEmpty ? .white.opacity(0.04) : Color.accentColor))
                }
                .buttonStyle(.plain).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.02)).strokeBorder(.white.opacity(0.06), lineWidth: 1))
    }
}

struct InputPreviewCard: View {
    let description: String
    let input: InputType?
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                Image(systemName: iconName).font(.system(size: 20)).foregroundStyle(.white.opacity(0.7))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(description).font(.system(size: 14, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                Text("Ready to process").font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
            }
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                    .padding(7).background(Circle().fill(.white.opacity(0.05)))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.035)).strokeBorder(.white.opacity(0.07), lineWidth: 1))
    }

    private var iconName: String {
        guard let input = input else { return "doc" }
        switch input {
        case .media: return "film"
        case .document: return "doc.text"
        case .text: return "text.cursor"
        }
    }
}

struct HeaderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.5 : 0.7))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(configuration.isPressed ? 0.08 : 0.06)))
    }
}
