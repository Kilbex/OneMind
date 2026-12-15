import AVFoundation
import Accelerate
import Foundation

actor VideoExtractor {
    enum Error: Swift.Error, LocalizedError {
        case noAudioTrack
        case exportFailed(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .noAudioTrack: return "No audio track found"
            case .exportFailed(let reason): return reason
            case .cancelled: return "Export cancelled"
            }
        }
    }

    private let processingQueue = DispatchQueue(label: "audio.processing", qos: .userInitiated, attributes: .concurrent)
    private static let targetSampleRate: Double = 16000
    private static let chunkSize = 65536

    func convertAudioToWav(from audioURL: URL, to outputDir: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let accessing = audioURL.startAccessingSecurityScopedResource()
        defer { if accessing { audioURL.stopAccessingSecurityScopedResource() } }

        let outputURL = outputDir.appendingPathComponent("extracted_audio.wav")

        let asset = AVURLAsset(url: audioURL)
        return try await extractAndConvert(asset: asset, outputURL: outputURL, progress: progress)
    }

    func extractAudio(from videoURL: URL, to outputDir: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let accessing = videoURL.startAccessingSecurityScopedResource()
        defer { if accessing { videoURL.stopAccessingSecurityScopedResource() } }

        let outputURL = outputDir.appendingPathComponent("extracted_audio.wav")

        let asset = AVURLAsset(url: videoURL)
        return try await extractAndConvert(asset: asset, outputURL: outputURL, progress: progress)
    }

    private func extractAndConvert(asset: AVURLAsset, outputURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else { throw Error.noAudioTrack }

        let duration = try await asset.load(.duration)
        let durationSeconds = CMTimeGetSeconds(duration)

        guard let reader = try? AVAssetReader(asset: asset) else {
            throw Error.exportFailed("Failed to create reader")
        }

        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Self.targetSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        reader.add(output)

        guard reader.startReading() else {
            throw Error.exportFailed(reader.error?.localizedDescription ?? "Unknown")
        }

        var audioChunks: [Data] = []
        var totalSize = 0

        while let buffer = output.copyNextSampleBuffer() {
            autoreleasepool {
                if let data = extractData(from: buffer) {
                    audioChunks.append(data)
                    totalSize += data.count
                }

                let currentTime = CMSampleBufferGetPresentationTimeStamp(buffer)
                let p = min(1.0, CMTimeGetSeconds(currentTime) / durationSeconds)
                Task { @MainActor in progress(p * 0.9) }
            }
        }

        guard reader.status == .completed, totalSize > 0 else {
            throw Error.exportFailed(reader.error?.localizedDescription ?? "No audio data decoded")
        }

        var audioData = Data(capacity: totalSize)
        for chunk in audioChunks {
            audioData.append(chunk)
        }

        let wavData = createWavFile(audioData: audioData)
        try wavData.write(to: outputURL, options: .atomic)

        await MainActor.run { progress(1.0) }
        return outputURL
    }

    private func extractData(from buffer: CMSampleBuffer) -> Data? {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(buffer) else { return nil }

        var length = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)

        guard status == kCMBlockBufferNoErr, let ptr = dataPointer, length > 0 else { return nil }
        return Data(bytes: ptr, count: length)
    }

    private func createWavFile(audioData: Data) -> Data {
        var wav = Data(capacity: 44 + audioData.count)
        let dataSize = UInt32(audioData.count)
        let sampleRate: UInt32 = 16000
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)

        wav.append(contentsOf: "RIFF".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: (dataSize + 36).littleEndian) { Array($0) })
        wav.append(contentsOf: "WAVE".utf8)
        wav.append(contentsOf: "fmt ".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: channels.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: sampleRate.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: bitsPerSample.littleEndian) { Array($0) })
        wav.append(contentsOf: "data".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Array($0) })
        wav.append(audioData)

        return wav
    }
}
