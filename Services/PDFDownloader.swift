import Foundation

struct PDFDownloader {

    static let pdfSubdirectory = "PDFs"

    /// Download a PDF from `url` and cache it in the app's Documents/PDFs/ directory.
    /// Returns the relative path from Documents (e.g. "PDFs/abc123.pdf") for storage in SwiftData.
    static func download(from url: URL, fileName: String) async throws -> String {
        let (tempURL, response) = try await URLSession.shared.download(from: url)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let pdfDir = docsDir.appendingPathComponent(pdfSubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: pdfDir, withIntermediateDirectories: true)

        let destName = "\(fileName).pdf"
        let destURL = pdfDir.appendingPathComponent(destName)

        if FileManager.default.fileExists(atPath: destURL.path) {
            try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: destURL)

        return "\(pdfSubdirectory)/\(destName)"
    }

    /// Returns true if the PDF is already cached locally.
    static func isCached(relativePath: String?) -> Bool {
        guard let path = relativePath else { return false }
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fullURL = docsDir.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: fullURL.path)
    }
}
