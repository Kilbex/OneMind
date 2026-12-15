import Foundation

struct ChatMessage: Sendable {
    let role: String
    let content: String
}

actor QwenService {
    private let summarizePrompt = "You are an expert summarizer. Create a concise summary (~150 words, ~1 minute read). Focus on key points. Write naturally for audio narration. No formatting. Match input language."

    private let refinePrompt = "You are an expert summarizer. Based on the original transcript and user's request, create a NEW optimized summary (~150 words). Focus on user's requirements. Write naturally for audio. No formatting. Match transcript language. Output ONLY the refined summary."

    func summarize(text: String, outputURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let messages = [
            ChatMessage(role: "system", content: summarizePrompt),
            ChatMessage(role: "user", content: "Summarize:\n\n\(text)")
        ]
        let result = try await generate(messages: messages, progress: progress)
        try result.write(to: outputURL, atomically: true, encoding: .utf8)
        return result
    }

    func refineWithTranscript(transcript: String, currentSummary: String, instruction: String, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let messages = [
            ChatMessage(role: "system", content: refinePrompt),
            ChatMessage(role: "user", content: "TRANSCRIPT:\n\(transcript)\n\nCURRENT:\n\(currentSummary)\n\nREQUEST:\n\(instruction)")
        ]
        return try await generate(messages: messages, progress: progress)
    }

    private func generate(messages: [ChatMessage], progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        guard PathConfiguration.qwenInstalled else {
            throw PythonRunner.Failure(message: "Qwen model missing. Run ./build.sh models first.")
        }
        let data = messages.map { ["role": $0.role, "content": $0.content] }
        let result = try await PythonRunner.run(
            "summarize.py",
            arguments: [PathConfiguration.qwenModel.path],
            input: JSONSerialization.data(withJSONObject: data),
            progress: progress
        )
        guard let summary = result.summary, !summary.isEmpty else {
            throw PythonRunner.Failure(message: "The model returned an empty summary.")
        }
        return summary
    }
}
