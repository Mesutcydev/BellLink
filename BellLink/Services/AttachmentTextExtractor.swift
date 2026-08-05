import Foundation
import PDFKit
import UniformTypeIdentifiers

/// Turns attachment bytes into prompt-safe plain text for the agent.
enum AttachmentTextExtractor {
    static let defaultMaxChars = 32_000

    /// UTF-8 text files, then PDFKit extraction for PDFs. Returns nil when
    /// nothing readable can be recovered (e.g. scanned image-only PDFs).
    static func plainText(from attachment: Attachment, maxChars: Int = defaultMaxChars) -> String? {
        if let utf8 = String(data: attachment.data, encoding: .utf8) {
            let trimmed = utf8.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return String(trimmed.prefix(maxChars))
        }
        if attachment.isPDF {
            return pdfText(data: attachment.data, filename: attachment.filename, maxChars: maxChars)
        }
        return nil
    }

    /// Human-readable block for the model prompt (always non-empty).
    static func promptBlock(for attachment: Attachment, maxChars: Int = defaultMaxChars) -> String {
        if let text = plainText(from: attachment, maxChars: maxChars) {
            return """

            --- Attached file: \(attachment.filename) ---
            \(text)
            ---
            """
        }
        if attachment.isPDF {
            return """

            [PDF attachment \(attachment.filename) (\(attachment.data.count) bytes) — no extractable text. It may be scanned/image-only; ask the user to paste key passages if needed.]
            """
        }
        return """

        [Binary attachment \(attachment.filename) (\(attachment.data.count) bytes) — not inlined]
        """
    }

    private static func pdfText(data: Data, filename: String, maxChars: Int) -> String? {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else { return nil }
        var combined = ""
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let pageText = (page.string ?? "")
                .replacingOccurrences(of: "\u{0C}", with: "\n") // form feed
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pageText.isEmpty else { continue }

            let header = combined.isEmpty ? "" : "\n\n"
            let remaining = maxChars - combined.count - header.count
            if remaining <= 0 {
                combined += "\n\n[PDF truncated after \(index) pages — \(filename)]"
                break
            }
            if pageText.count > remaining {
                combined += header + pageText.prefix(remaining)
                combined += "\n\n[PDF truncated mid-page \(index + 1) — \(filename)]"
                break
            }
            combined += header + pageText
        }
        let trimmed = combined.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
