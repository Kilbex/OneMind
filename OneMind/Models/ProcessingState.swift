import Foundation

enum InputType: Equatable {
    case media(URL)
    case text(String)
    case document(URL)
}

enum PipelineStage: Int, CaseIterable, Identifiable {
    case idle
    case extractingAudio
    case extractingText
    case transcribing
    case summarizing
    case synthesizing
    case complete
    case failed

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .idle: return "Ready"
        case .extractingAudio: return "Extracting Audio"
        case .extractingText: return "Reading Document"
        case .transcribing: return "Transcribing"
        case .summarizing: return "Summarizing"
        case .synthesizing: return "Synthesizing Speech"
        case .complete: return "Complete"
        case .failed: return "Failed"
        }
    }

    var icon: String {
        switch self {
        case .idle: return "play.circle"
        case .extractingAudio: return "waveform"
        case .extractingText: return "doc.text"
        case .transcribing: return "text.bubble"
        case .summarizing: return "brain"
        case .synthesizing: return "speaker.wave.3"
        case .complete: return "checkmark.circle"
        case .failed: return "xmark.circle"
        }
    }

    var isProcessing: Bool {
        switch self {
        case .extractingAudio, .extractingText, .transcribing, .summarizing, .synthesizing: return true
        default: return false
        }
    }
}

struct ProcessingOutput {
    var extractedAudioURL: URL?
    var transcriptionText: String?
    var summaryText: String?
    var synthesizedAudioURL: URL?
    var sourceText: String?

    static let empty = ProcessingOutput()
}

struct ProcessingError: Error, LocalizedError {
    let stage: PipelineStage
    let message: String
    var errorDescription: String? { "[\(stage.title)] \(message)" }
}

@MainActor
@Observable
final class ProcessingState {
    var stage: PipelineStage = .idle
    var progress: Double = 0
    var output = ProcessingOutput.empty
    var error: ProcessingError?
    var input: InputType?

    var outputDirectory: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("OneMind/output")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var inputVideoURL: URL? {
        if case .media(let url) = input { return url }
        return nil
    }

    func reset() {
        stage = .idle
        progress = 0
        output = .empty
        error = nil
        input = nil
    }

    func setStage(_ newStage: PipelineStage, progress: Double = 0) {
        self.stage = newStage
        self.progress = progress
    }

    func fail(at stage: PipelineStage, message: String) {
        self.stage = .failed
        self.error = ProcessingError(stage: stage, message: message)
    }
}
