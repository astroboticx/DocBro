import Foundation
import SwiftData

@Model
final class Highlight {
    var id: UUID = UUID()
    var pageIndex: Int = 0
    var text: String = ""
    var colorName: String = "yellow"
    var createdAt: Date = Date()

    // Store bounds in PDF page coordinate space for annotation restoration
    var boundsX: Double = 0
    var boundsY: Double = 0
    var boundsWidth: Double = 0
    var boundsHeight: Double = 0

    var paper: Paper? = nil

    // UUID of an associated Note, stored by value to avoid complex SwiftData
    // bidirectional relationships for MVP.
    var noteID: UUID? = nil

    init(pageIndex: Int, text: String, colorName: String = "yellow",
         boundsX: Double, boundsY: Double, boundsWidth: Double, boundsHeight: Double) {
        self.id = UUID()
        self.pageIndex = pageIndex
        self.text = text
        self.colorName = colorName
        self.createdAt = Date()
        self.boundsX = boundsX
        self.boundsY = boundsY
        self.boundsWidth = boundsWidth
        self.boundsHeight = boundsHeight
    }
}
