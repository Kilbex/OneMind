import Foundation

actor WhisperService {
    enum Error: Swift.Error, LocalizedError {
        case modelNotFound
        case binaryNotFound
        case transcriptionFailed(String)

        var errorDescription: String? {
            switch self {
            case .modelNotFound: return "Whisper model not found"
            case .binaryNotFound: return "Whisper binary not found"
            case .transcriptionFailed(let reason): return reason
            }
        }
    }

    private static let threadCount = max(4, ProcessInfo.processInfo.activeProcessorCount - 2)

    func transcribe(audioURL: URL, outputURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let modelPath = PathConfiguration.whisperModel
        guard FileManager.default.fileExists(atPath: modelPath.path) else {
            throw Error.modelNotFound
        }

        guard let whisperPath = findWhisperBinary() else {
            throw Error.binaryNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: whisperPath)
        process.arguments = [
            "-m", modelPath.path,
            "-f", audioURL.path,
            "-otxt",
            "-of", outputURL.deletingPathExtension().path,
            "-t", "\(Self.threadCount)",
            "-p", "1",
            "-l", "auto",
            "--no-timestamps",
            "-pp"
        ]

        let pipe = Pipe()
        // The transcript is already written by -otxt. Only capture diagnostics and progress.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = pipe
        try process.run()

        var diagnostics = ""
        var lastProgress = 0.0
        for try await line in pipe.fileHandleForReading.bytes.lines {
            if let match = line.range(of: #"\d+%"#, options: .regularExpression),
               let pct = Double(line[match].dropLast()) {
                let fraction = pct / 100
                if fraction > lastProgress {
                    lastProgress = fraction
                    await MainActor.run { progress(fraction) }
                }
            } else {
                diagnostics += line + "\n"
            }
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Error.transcriptionFailed(diagnostics.isEmpty ? "Transcription failed" : diagnostics)
        }

        let txtPath = outputURL.deletingPathExtension().appendingPathExtension("txt")
        let transcription = try String(contentsOf: txtPath, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)

        try transcription.write(to: outputURL, atomically: true, encoding: .utf8)
        if txtPath != outputURL { try? FileManager.default.removeItem(at: txtPath) }

        return transcription
    }

    private func findWhisperBinary() -> String? {
        [PathConfiguration.whisperBinary.path, "/usr/local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cli"]
            .first { FileManager.default.fileExists(atPath: $0) }
    }
}
