import Foundation
import SwiftData

enum PaperStatus {
    case notStarted, inProgress, finished

    var label: String {
        switch self {
        case .notStarted: "Not Started"
        case .inProgress: "In Progress"
        case .finished:   "Finished"
        }
    }
}

@Model
final class Paper {
    var id: UUID = UUID()
    var title: String = ""
    var authors: [String] = []
    var abstract: String = ""
    var sourceURL: String = ""
    var pdfLocalPath: String? = nil
    var addedAt: Date = Date()
    var tags: [String] = []

    // Progress
    var lastPage: Int = 0
    var totalPages: Int = 0
    var lastOpenedAt: Date? = nil
    var totalReadingSeconds: Double = 0

    @Relationship(deleteRule: .cascade) var highlights: [Highlight] = []
    @Relationship(deleteRule: .cascade) var notes: [Note] = []
    @Relationship(deleteRule: .cascade) var sessions: [ReadingSession] = []

    init(title: String, authors: [String], abstract: String, sourceURL: String) {
        self.id = UUID()
        self.title = title
        self.authors = authors
        self.abstract = abstract
        self.sourceURL = sourceURL
        self.addedAt = Date()
    }

    var progress: Double {
        guard totalPages > 0 else { return 0 }
        return Double(lastPage + 1) / Double(totalPages)
    }

    var status: PaperStatus {
        guard totalPages > 0 else { return .notStarted }
        if lastPage == 0 && totalReadingSeconds < 10 { return .notStarted }
        if progress >= 0.95 { return .finished }
        return .inProgress
    }

    var localPDFURL: URL? {
        guard let path = pdfLocalPath else { return nil }
        return FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(path)
    }
}
