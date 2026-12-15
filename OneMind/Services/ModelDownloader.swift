import Foundation

actor ModelDownloader {
    enum ModelType: String, CaseIterable {
        case whisper = "Whisper"
        case qwen = "Qwen"
        case kokoro = "Kokoro"
    }

    struct ModelStatus {
        let type: ModelType
        let isInstalled: Bool
        let path: URL
    }

    func checkModels() async -> [ModelStatus] {
        var statuses: [ModelStatus] = []

        statuses.append(ModelStatus(
            type: .whisper,
            isInstalled: FileManager.default.fileExists(atPath: PathConfiguration.whisperModel.path),
            path: PathConfiguration.whisperModel
        ))

        statuses.append(ModelStatus(
            type: .qwen,
            isInstalled: PathConfiguration.qwenInstalled,
            path: PathConfiguration.qwenModel
        ))

        statuses.append(ModelStatus(
            type: .kokoro,
            isInstalled: PathConfiguration.kokoroInstalled,
            path: PathConfiguration.kokoroModel
        ))

        return statuses
    }

    func downloadAllModels(progress: @escaping @Sendable (ModelType, Double) -> Void) async throws {
        let scriptPath = PathConfiguration.scriptsDir.appendingPathComponent("download_models.py")

        guard FileManager.default.fileExists(atPath: scriptPath.path) else {
            throw NSError(domain: "ModelDownloader", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Download script missing. Run the app from the OneMind checkout."
            ])
        }

        guard FileManager.default.isExecutableFile(atPath: PathConfiguration.venvPython.path) else {
            throw NSError(domain: "ModelDownloader", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Python environment missing. Run ./build.sh python in the OneMind checkout."
            ])
        }

        let process = Process()
        process.executableURL = PathConfiguration.venvPython
        process.arguments = [scriptPath.path]
        process.environment = [
            "MODELS_DIR": PathConfiguration.modelsDir.path,
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "",
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path
        ]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard let output = String(data: data, encoding: .utf8) else { return }

            let detectedModel: ModelType
            if output.contains("Whisper") {
                detectedModel = .whisper
            } else if output.contains("Qwen") {
                detectedModel = .qwen
            } else if output.contains("Kokoro") {
                detectedModel = .kokoro
            } else {
                return
            }

            if output.contains("ready") || output.contains("downloaded") {
                Task { @MainActor in
                    progress(detectedModel, 1.0)
                }
            }
        }

        try process.run()

        await withCheckedContinuation { continuation in
            process.terminationHandler = { _ in
                continuation.resume()
            }
        }

        pipe.fileHandleForReading.readabilityHandler = nil

        guard process.terminationStatus == 0 else {
            throw NSError(domain: "ModelDownloader", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Model download failed. Run ./build.sh models in Terminal for details."
            ])
        }
    }
}
