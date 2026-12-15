import Foundation

/// Run the local inference helpers without putting source text in process arguments or temporary files.
enum PythonRunner {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    struct Result: Decodable {
        let success: Bool
        let summary: String?
        let error: String?
    }

    static func run(
        _ script: String,
        arguments: [String],
        input: Data,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> Result {
        let scriptURL = PathConfiguration.scriptsDir.appendingPathComponent(script)
        guard FileManager.default.fileExists(atPath: scriptURL.path) else {
            throw Failure(message: "Could not find \(script). Run the app from the OneMind checkout.")
        }
        guard FileManager.default.isExecutableFile(atPath: PathConfiguration.venvPython.path) else {
            throw Failure(message: "Run ./build.sh python in the OneMind checkout first.")
        }

        let process = Process()
        process.executableURL = PathConfiguration.venvPython
        process.arguments = [scriptURL.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONIOENCODING"] = "utf-8"
        environment["HF_HUB_OFFLINE"] = "1"
        process.environment = environment
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout

        let progressTask = Task { @MainActor in
            for step in 1...9 {
                guard !Task.isCancelled else { return }
                progress(Double(step) / 10)
                try await Task.sleep(nanoseconds: 350_000_000)
            }
        }
        defer { progressTask.cancel() }

        // A long transcript can fill a pipe. Keep blocking I/O off the cooperative executor.
        let result: Result = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try process.run()
                    try stdin.fileHandleForWriting.write(contentsOf: input)
                    try stdin.fileHandleForWriting.close()
                    let output = try stdout.fileHandleForReading.readToEnd() ?? Data()
                    process.waitUntilExit()
                    let result = try JSONDecoder().decode(Result.self, from: output)
                    guard process.terminationStatus == 0, result.success else {
                        throw Failure(message: result.error ?? "\(script) failed.")
                    }
                    continuation.resume(returning: result)
                } catch {
                    if process.isRunning { process.terminate() }
                    continuation.resume(throwing: error)
                }
            }
        }
        progressTask.cancel()
        await MainActor.run { progress(1) }
        return result
    }
}
