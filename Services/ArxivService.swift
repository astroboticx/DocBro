import Foundation

struct PaperMetadata {
    var title: String
    var authors: [String]
    var abstract: String
    var pdfURL: URL
}

struct ArxivService {

    // MARK: - URL → arXiv ID

    static func extractArxivID(from urlString: String) -> String? {
        // Matches patterns like arxiv.org/abs/2301.12345 or arxiv.org/pdf/2301.12345v2
        let pattern = #"arxiv\.org/(?:abs|pdf)/([0-9]{4}\.[0-9]{4,5}(?:v\d+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: urlString,
                                           range: NSRange(urlString.startIndex..., in: urlString)),
              let range = Range(match.range(at: 1), in: urlString)
        else { return nil }
        return String(urlString[range])
    }

    // MARK: - Fetch

    static func fetchMetadataFromURL(_ urlString: String) async throws -> PaperMetadata {
        if let arxivID = extractArxivID(from: urlString) {
            return try await fetchArxivMetadata(id: arxivID)
        }
        // Direct PDF URL — minimal metadata
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        return PaperMetadata(title: url.lastPathComponent,
                             authors: [],
                             abstract: "",
                             pdfURL: url)
    }

    static func fetchArxivMetadata(id: String) async throws -> PaperMetadata {
        // Strip version suffix for API lookup (keep for PDF URL)
        let baseID = id.components(separatedBy: "v").first ?? id
        let apiURL = URL(string: "https://export.arxiv.org/api/query?id_list=\(baseID)")!
        let (data, response) = try await URLSession.shared.data(from: apiURL)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        guard let xml = String(data: data, encoding: .utf8) else {
            throw URLError(.cannotDecodeContentData)
        }

        let parsed = parseAtomEntry(xml)
        guard !parsed.title.isEmpty else {
            throw NSError(domain: "ArxivService", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Paper not found on arXiv"])
        }

        let pdfURL = URL(string: "https://arxiv.org/pdf/\(baseID).pdf")!
        return PaperMetadata(title: parsed.title,
                             authors: parsed.authors,
                             abstract: parsed.abstract,
                             pdfURL: pdfURL)
    }

    // MARK: - Atom XML parsing (string-based, no delegate threading issues)

    private static func parseAtomEntry(_ xml: String) -> (title: String, authors: [String], abstract: String) {
        // Find the <entry> block (skip feed-level <title>)
        guard let entryStart = xml.range(of: "<entry>") else {
            return ("", [], "")
        }
        let entry = String(xml[entryStart.upperBound...])

        let title = extractFirst(tag: "title", from: entry) ?? ""
        let abstract = extractFirst(tag: "summary", from: entry) ?? ""
        let authors = extractAllNames(from: entry)

        return (
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            authors: authors,
            abstract: abstract.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Extract the inner text of the first occurrence of <tag …>…</tag>
    private static func extractFirst(tag: String, from text: String) -> String? {
        let pattern = "<\(tag)[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[range])
    }

    /// Extract all <name> values that appear inside <author> blocks
    private static func extractAllNames(from text: String) -> [String] {
        let pattern = "<author>[\\s\\S]*?<name>([\\s\\S]*?)</name>[\\s\\S]*?</author>"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        return matches.compactMap { match -> String? in
            guard let range = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
