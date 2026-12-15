import Foundation
import PDFKit

actor DocumentService {
    enum Error: Swift.Error, LocalizedError {
        case unsupportedFormat
        case extractionFailed
        case emptyContent

        var errorDescription: String? {
            switch self {
            case .unsupportedFormat: return "Unsupported document format"
            case .extractionFailed: return "Failed to extract text"
            case .emptyContent: return "Document is empty"
            }
        }
    }

    func extractText(from url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        await MainActor.run { progress(0.1) }

        let ext = url.pathExtension.lowercased()
        let text: String

        switch ext {
        case "pdf":
            text = try extractPDF(from: url, progress: progress)
        case "txt", "text", "md", "markdown":
            text = try extractPlainText(from: url)
            await MainActor.run { progress(0.8) }
        case "rtf":
            text = try extractRTF(from: url)
            await MainActor.run { progress(0.8) }
        default:
            throw Error.unsupportedFormat
        }

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Error.emptyContent
        }

        await MainActor.run { progress(1.0) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractPDF(from url: URL, progress: @escaping @Sendable (Double) -> Void) throws -> String {
        guard let document = PDFDocument(url: url) else {
            throw Error.extractionFailed
        }

        let pageCount = document.pageCount
        guard pageCount > 0 else { throw Error.emptyContent }

        var texts: [String] = []
        texts.reserveCapacity(pageCount)

        for i in 0..<pageCount {
            if let page = document.page(at: i), let content = page.string {
                texts.append(content)
            }
            let p = 0.1 + (Double(i + 1) / Double(pageCount)) * 0.7
            Task { @MainActor in progress(p) }
        }

        return texts.joined(separator: "\n\n")
    }

    private func extractPlainText(from url: URL) throws -> String {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            if let data = try? Data(contentsOf: url),
               let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) {
                return text
            }
            throw Error.extractionFailed
        }
    }

    private func extractRTF(from url: URL) throws -> String {
        guard let data = try? Data(contentsOf: url),
              let attrString = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) else {
            throw Error.extractionFailed
        }
        return attrString.string
    }
}
