import Foundation

actor KokoroService {
    func synthesize(
        text: String,
        outputURL: URL,
        voice: String? = nil,
        speed: Float = 1.0,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard PathConfiguration.kokoroInstalled else {
            throw PythonRunner.Failure(message: "Kokoro models missing. Run ./build.sh models first.")
        }

        var arguments = [
            "--output", outputURL.path,
            "--model-dir", PathConfiguration.kokoroModel.path,
            "--speed", String(speed)
        ]
        if let voice { arguments += ["--voice", voice] }

        _ = try await PythonRunner.run(
            "kokoro_tts.py",
            arguments: arguments,
            input: Data(text.utf8),
            progress: progress
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw PythonRunner.Failure(message: "Kokoro did not create an audio file.")
        }
        return outputURL
    }
}
