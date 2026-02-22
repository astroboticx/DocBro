import Foundation
import SwiftData

@Model
final class ReadingSession {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var endedAt: Date? = nil
    var startPage: Int = 0
    var endPage: Int = 0
    var paper: Paper? = nil

    init(paper: Paper, startPage: Int) {
        self.id = UUID()
        self.startedAt = Date()
        self.startPage = startPage
        self.endPage = startPage
        self.paper = paper
    }

    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }
}
