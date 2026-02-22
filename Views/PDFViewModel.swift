import PDFKit
import Observation
#if canImport(UIKit)
import UIKit
private typealias PlatformColor = UIColor
#else
import AppKit
private typealias PlatformColor = NSColor
#endif

/// Bridges PDFKit and SwiftUI.
@Observable
final class PDFViewModel {
    var pdfView: PDFView?
    var currentPageIndex: Int = 0
    var totalPageCount: Int = 0
    var hasSelection: Bool = false
    var selectionText: String = ""
    /// Set when the user taps an existing highlight annotation.
    var tappedHighlightID: UUID? = nil

    /// Maps ObjectIdentifier(annotation) → Highlight.id so we can
    /// identify and delete annotations by their SwiftData ID.
    private var annotationMap: [ObjectIdentifier: UUID] = [:]

    struct HighlightResult {
        let pageIndex: Int
        let text: String
        let boundsX: Double
        let boundsY: Double
        let boundsWidth: Double
        let boundsHeight: Double
        /// The created annotation — stored so we can register it in the map.
        let annotation: PDFAnnotation
    }

    /// Highlight whatever text is currently selected in the PDFView.
    func highlightSelection(colorName: String) -> HighlightResult? {
        guard let pdfView,
              let selection = pdfView.currentSelection,
              let document = pdfView.document,
              let firstPage = selection.pages.first
        else { return nil }

        var result: HighlightResult?

        for page in selection.pages {
            let bounds = selection.bounds(for: page)
            let annotation = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
            annotation.color = uiColor(for: colorName)
            page.addAnnotation(annotation)

            if result == nil {
                result = HighlightResult(
                    pageIndex: document.index(for: firstPage),
                    text: selection.string ?? "",
                    boundsX: bounds.origin.x,
                    boundsY: bounds.origin.y,
                    boundsWidth: bounds.size.width,
                    boundsHeight: bounds.size.height,
                    annotation: annotation
                )
            }
        }

        pdfView.clearSelection()
        hasSelection = false
        selectionText = ""
        return result
    }

    /// Register a Highlight ID for an annotation (call after inserting into SwiftData).
    func registerAnnotation(_ annotation: PDFAnnotation, highlightID: UUID) {
        annotationMap[ObjectIdentifier(annotation)] = highlightID
    }

    /// Restore saved highlights onto the PDF document and register them in the map.
    func restoreHighlights(_ highlights: [Highlight]) {
        guard let document = pdfView?.document else { return }
        for h in highlights {
            guard let page = document.page(at: h.pageIndex) else { continue }
            let bounds = CGRect(x: h.boundsX, y: h.boundsY,
                                width: h.boundsWidth, height: h.boundsHeight)
            let annotation = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
            annotation.color = uiColor(for: h.colorName)
            page.addAnnotation(annotation)
            annotationMap[ObjectIdentifier(annotation)] = h.id
        }
    }

    /// Called when the user taps the PDF. If the tap lands on a known highlight
    /// annotation, sets `tappedHighlightID`; otherwise clears it.
    ///
    /// `viewSize` is passed so the Y coordinate can be flipped on macOS, where
    /// NSView uses a bottom-left origin while SwiftUI uses top-left.
    func handleTap(at swiftUIPoint: CGPoint, viewSize: CGSize) {
        guard let pdfView else {
            tappedHighlightID = nil
            return
        }
#if canImport(UIKit)
        let viewPoint = swiftUIPoint
#else
        // NSView coordinate system: origin at bottom-left, Y increases upward.
        let viewPoint = CGPoint(x: swiftUIPoint.x, y: viewSize.height - swiftUIPoint.y)
#endif
        guard let page = pdfView.page(for: viewPoint, nearest: true) else {
            tappedHighlightID = nil
            return
        }
        let pagePoint = pdfView.convert(viewPoint, to: page)
        for annotation in page.annotations {
            if annotation.bounds.contains(pagePoint),
               let hid = annotationMap[ObjectIdentifier(annotation)] {
                tappedHighlightID = hid
                return
            }
        }
        tappedHighlightID = nil
    }

    /// Remove the PDFAnnotation associated with a Highlight ID from the document.
    func removeAnnotation(for highlightID: UUID) {
        guard let document = pdfView?.document else { return }
        for i in 0 ..< document.pageCount {
            guard let page = document.page(at: i) else { continue }
            for annotation in page.annotations {
                let key = ObjectIdentifier(annotation)
                if annotationMap[key] == highlightID {
                    page.removeAnnotation(annotation)
                    annotationMap.removeValue(forKey: key)
                    break
                }
            }
        }
        if tappedHighlightID == highlightID { tappedHighlightID = nil }
    }

    func goToPage(_ index: Int) {
        guard let document = pdfView?.document,
              let page = document.page(at: index)
        else { return }
        pdfView?.go(to: page)
    }

    // MARK: - Private helpers

    private func uiColor(for name: String) -> PlatformColor {
        switch name {
        case "yellow": PlatformColor.systemYellow.withAlphaComponent(0.45)
        case "green":  PlatformColor.systemGreen.withAlphaComponent(0.45)
        case "pink":   PlatformColor.systemPink.withAlphaComponent(0.45)
        case "blue":   PlatformColor.systemBlue.withAlphaComponent(0.45)
        default:       PlatformColor.systemYellow.withAlphaComponent(0.45)
        }
    }
}
