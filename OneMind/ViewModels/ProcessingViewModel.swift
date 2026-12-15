import AVFoundation
import Foundation
import SwiftUI

enum CreationMode: Equatable { case viewing, editing, refining, regenerating }

struct RefinementMessage: Identifiable, Equatable {
    let id = UUID()
    let role: String
    let content: String
    let timestamp = Date()

    static func == (lhs: RefinementMessage, rhs: RefinementMessage) -> Bool {
        lhs.id == rhs.id && lhs.role == rhs.role && lhs.content == rhs.content
    }
}

@MainActor
@Observable
final class ProcessingViewModel {
    private(set) var state = ProcessingState()
    private(set) var modelStatuses: [ModelDownloader.ModelStatus] = []
    private(set) var isCheckingModels = false
    private(set) var isDownloadingModels = false

    var creationMode: CreationMode = .viewing
    var editedSummary: String = ""
    var chatMessages: [RefinementMessage] = []
    var isProcessing = false
    var processingProgress: Double = 0
    var directTextInput: String = ""

    private let videoExtractor = VideoExtractor()
    private let documentService = DocumentService()
    private let whisperService = WhisperService()
    private let qwenService = QwenService()
    private let kokoroService = KokoroService()
    private let modelDownloader = ModelDownloader()

    private var audioPlayer: AVAudioPlayer?
    var isPlaying: Bool { audioPlayer?.isPlaying ?? false }
    var currentPlayingURL: URL? { audioPlayer?.url }

    var canProcess: Bool { state.input != nil && state.stage == .idle && allModelsReady }
    var allModelsReady: Bool { !modelStatuses.isEmpty && modelStatuses.allSatisfy { $0.isInstalled } }
    var hasUnsavedChanges: Bool { editedSummary != state.output.summaryText && !editedSummary.isEmpty }
    var sourceText: String { state.output.sourceText ?? state.output.transcriptionText ?? "" }

    var inputDescription: String {
        guard let input = state.input else { return "" }
        switch input {
        case .media(let url): return url.lastPathComponent
        case .document(let url): return url.lastPathComponent
        case .text: return "Text Input"
        }
    }

    func checkModels() async {
        isCheckingModels = true
        modelStatuses = await modelDownloader.checkModels()
        isCheckingModels = false
    }

    func downloadModels() async {
        isDownloadingModels = true
        do {
            try await modelDownloader.downloadAllModels { [weak self] _, _ in
                Task { @MainActor in await self?.checkModels() }
            }
            await checkModels()
        } catch {
            state.fail(at: .idle, message: error.localizedDescription)
        }
        isDownloadingModels = false
    }

    func setInputFile(_ url: URL) {
        state.reset()
        creationMode = .viewing
        editedSummary = ""
        chatMessages = []
        directTextInput = ""

        let ext = url.pathExtension.lowercased()
        if isMediaFile(ext) {
            state.input = .media(url)
        } else if isDocumentFile(ext) {
            state.input = .document(url)
        }
    }

    func setTextInput(_ text: String) {
        state.reset()
        state.input = .text(text)
        creationMode = .viewing
        editedSummary = ""
        chatMessages = []
    }

    func process() async {
        guard let input = state.input else { return }

        do {
            switch input {
            case .media(let url):
                try await processMedia(url)
            case .document(let url):
                try await processDocument(url)
            case .text(let text):
                try await processText(text)
            }

            try await summarize()
            try await synthesize()
            state.setStage(.complete, progress: 1.0)
            editedSummary = state.output.summaryText ?? ""
        } catch {
            if let processingError = error as? ProcessingError {
                state.error = processingError
            } else {
                state.fail(at: state.stage, message: error.localizedDescription)
            }
        }
    }

    private func processMedia(_ url: URL) async throws {
        if isAudioFile(url.pathExtension.lowercased()) {
            try await convertAudio(from: url)
        } else {
            try await extractAudio(from: url)
        }
        try await transcribe()
    }

    private func processDocument(_ url: URL) async throws {
        state.setStage(.extractingText, progress: 0)
        let text = try await documentService.extractText(from: url) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.sourceText = text
        state.output.transcriptionText = text
    }

    private func processText(_ text: String) async throws {
        state.setStage(.extractingText, progress: 0)
        await MainActor.run { state.progress = 0.5 }
        state.output.sourceText = text
        state.output.transcriptionText = text
        await MainActor.run { state.progress = 1.0 }
    }

    func startEditing() {
        editedSummary = state.output.summaryText ?? ""
        creationMode = .editing
    }

    func cancelEditing() {
        editedSummary = state.output.summaryText ?? ""
        creationMode = .viewing
    }

    func saveAndRegenerate() async {
        guard !editedSummary.isEmpty else { return }
        state.output.summaryText = editedSummary
        creationMode = .regenerating
        isProcessing = true
        processingProgress = 0

        do {
            let outputURL = state.outputDirectory.appendingPathComponent("final_audio.wav")
            stopPlayback()
            let url = try await kokoroService.synthesize(text: editedSummary, outputURL: outputURL) { [weak self] p in
                Task { @MainActor in self?.processingProgress = p }
            }
            state.output.synthesizedAudioURL = url
            creationMode = .viewing
        } catch {
            state.fail(at: .synthesizing, message: error.localizedDescription)
        }
        isProcessing = false
    }

    func openRefinePanel() {
        if chatMessages.isEmpty {
            chatMessages = [RefinementMessage(role: "system", content: "How would you like to improve your summary? I'll use the source content to create a better version.")]
        }
        creationMode = .refining
    }

    func closeRefinePanel() {
        creationMode = .viewing
    }

    func sendRefinementRequest(_ instruction: String) async {
        guard !sourceText.isEmpty else { return }

        chatMessages.append(RefinementMessage(role: "user", content: instruction))
        chatMessages.append(RefinementMessage(role: "assistant", content: ""))

        isProcessing = true
        processingProgress = 0

        do {
            let currentSummary = editedSummary.isEmpty ? (state.output.summaryText ?? "") : editedSummary

            let refined = try await qwenService.refineWithTranscript(
                transcript: sourceText,
                currentSummary: currentSummary,
                instruction: instruction
            ) { [weak self] p in
                Task { @MainActor in self?.processingProgress = p }
            }

            if let lastIndex = chatMessages.indices.last {
                chatMessages[lastIndex] = RefinementMessage(role: "assistant", content: refined)
            }
            editedSummary = refined
            state.output.summaryText = refined
        } catch {
            if let lastIndex = chatMessages.indices.last {
                chatMessages[lastIndex] = RefinementMessage(role: "assistant", content: "Error: \(error.localizedDescription)")
            }
        }
        isProcessing = false
    }

    func applyAndGenerateAudio() async {
        creationMode = .regenerating
        await saveAndRegenerate()
    }

    func reset() {
        stopPlayback()
        state.reset()
        creationMode = .viewing
        editedSummary = ""
        chatMessages = []
        isProcessing = false
        directTextInput = ""
    }

    func playAudio(at url: URL) {
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.play()
        } catch {}
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
    }

    func togglePlayback(for url: URL) {
        if audioPlayer?.isPlaying == true {
            audioPlayer?.pause()
        } else if let player = audioPlayer, player.url == url {
            player.play()
        } else {
            playAudio(at: url)
        }
    }

    private func isMediaFile(_ ext: String) -> Bool {
        ["mp4", "mov", "m4v", "avi", "mkv", "mp3", "m4a", "wav", "aac", "flac", "ogg", "aiff"].contains(ext)
    }

    private func isDocumentFile(_ ext: String) -> Bool {
        ["pdf", "txt", "text", "md", "markdown", "rtf"].contains(ext)
    }

    private func isAudioFile(_ ext: String) -> Bool {
        ["mp3", "m4a", "wav", "aac", "flac", "ogg", "aiff"].contains(ext)
    }

    private func convertAudio(from audioURL: URL) async throws {
        state.setStage(.extractingAudio, progress: 0)
        let url = try await videoExtractor.convertAudioToWav(from: audioURL, to: state.outputDirectory) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.extractedAudioURL = url
    }

    private func extractAudio(from videoURL: URL) async throws {
        state.setStage(.extractingAudio, progress: 0)
        let url = try await videoExtractor.extractAudio(from: videoURL, to: state.outputDirectory) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.extractedAudioURL = url
    }

    private func transcribe() async throws {
        state.setStage(.transcribing, progress: 0)
        guard let audioURL = state.output.extractedAudioURL else {
            throw ProcessingError(stage: .transcribing, message: "No audio")
        }
        let outputURL = state.outputDirectory.appendingPathComponent("transcription.txt")
        let text = try await whisperService.transcribe(audioURL: audioURL, outputURL: outputURL) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.transcriptionText = text
    }

    private func summarize() async throws {
        state.setStage(.summarizing, progress: 0)
        guard let text = state.output.transcriptionText else {
            throw ProcessingError(stage: .summarizing, message: "No content")
        }
        let outputURL = state.outputDirectory.appendingPathComponent("summary.txt")
        let summary = try await qwenService.summarize(text: text, outputURL: outputURL) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.summaryText = summary
    }

    private func synthesize() async throws {
        state.setStage(.synthesizing, progress: 0)
        guard let summary = state.output.summaryText else {
            throw ProcessingError(stage: .synthesizing, message: "No summary")
        }
        let outputURL = state.outputDirectory.appendingPathComponent("final_audio.wav")
        let url = try await kokoroService.synthesize(text: summary, outputURL: outputURL) { [weak self] p in
            Task { @MainActor in self?.state.progress = p }
        }
        state.output.synthesizedAudioURL = url
    }
}
