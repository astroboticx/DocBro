import PDFKit

/// Extracts plain text from a PDF document, optionally page-by-page.
/// Explicitly `nonisolated` so it can be called from background tasks.
struct PDFTextExtractor {

    /// Returns the full text of the document with page markers inserted,
    /// e.g. "[Page 1]\n…text…\n[Page 2]\n…text…".
    ///
    /// The `[Page N]` markers let the LLM cite specific pages and let the
    /// app parse those citations back into 0-based page indices.
    nonisolated static func extractText(from url: URL) -> String {
        guard let doc = PDFDocument(url: url) else { return "" }
        var parts: [String] = []
        for i in 0 ..< doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let pageText = page.string ?? ""
            parts.append("[Page \(i + 1)]\n\(pageText)")
        }
        return parts.joined(separator: "\n\n")
    }

    /// Returns an array of per-page strings (0-based indexing).
    nonisolated static func extractPages(from url: URL) -> [String] {
        guard let doc = PDFDocument(url: url) else { return [] }
        return (0 ..< doc.pageCount).map { i in
            doc.page(at: i)?.string ?? ""
        }
    }
}
