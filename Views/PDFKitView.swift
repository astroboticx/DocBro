import SwiftUI
import PDFKit

#if canImport(UIKit)

struct PDFKitView: UIViewRepresentable {
    let url: URL
    let highlights: [Highlight]
    let initialPage: Int
    let viewModel: PDFViewModel

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = makePDFView()
        setup(pdfView: pdfView, coordinator: context.coordinator)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}

#else

struct PDFKitView: NSViewRepresentable {
    let url: URL
    let highlights: [Highlight]
    let initialPage: Int
    let viewModel: PDFViewModel

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = makePDFView()
        setup(pdfView: pdfView, coordinator: context.coordinator)
        return pdfView
    }

    func updateNSView(_ nsView: PDFView, context: Context) {}
}

#endif

// MARK: - Shared setup (identical on both platforms)

extension PDFKitView {
    func makePDFView() -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        return pdfView
    }

    func setup(pdfView: PDFView, coordinator: Coordinator) {
        viewModel.pdfView = pdfView

        let nc = NotificationCenter.default
        nc.addObserver(coordinator,
                       selector: #selector(Coordinator.pageChanged(_:)),
                       name: .PDFViewPageChanged,
                       object: pdfView)
        nc.addObserver(coordinator,
                       selector: #selector(Coordinator.selectionChanged(_:)),
                       name: .PDFViewSelectionChanged,
                       object: pdfView)

        if let doc = PDFDocument(url: url) {
            pdfView.document = doc
            viewModel.totalPageCount = doc.pageCount
            if initialPage > 0, let page = doc.page(at: initialPage) {
                pdfView.go(to: page)
            }
            viewModel.restoreHighlights(highlights)
        }
    }
}

// MARK: - Coordinator (platform-agnostic)

extension PDFKitView {
    final class Coordinator: NSObject {
        let viewModel: PDFViewModel
        init(viewModel: PDFViewModel) { self.viewModel = viewModel }

        @objc func pageChanged(_ note: Notification) {
            guard let pdfView = note.object as? PDFView,
                  let page = pdfView.currentPage,
                  let doc = pdfView.document
            else { return }
            viewModel.currentPageIndex = doc.index(for: page)
        }

        @objc func selectionChanged(_ note: Notification) {
            guard let pdfView = note.object as? PDFView else { return }
            let sel = pdfView.currentSelection
            viewModel.hasSelection = sel != nil && !(sel?.string?.isEmpty ?? true)
            viewModel.selectionText = sel?.string ?? ""
        }
    }
}
