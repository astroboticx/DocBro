import SwiftUI
import SwiftData
import PDFKit

struct ReaderView: View {
    @Environment(\.modelContext) private var modelContext

    let paper: Paper
    var onHome: (() -> Void)? = nil

    @State private var viewModel = PDFViewModel()
    @State private var showAnnotations = false
    @State private var showCopilot = false
    @State private var showNoteEditor = false
    @State private var copilotPendingQuery: String? = nil
    @State private var copilotPendingHighlightID: UUID? = nil
    @State private var isDownloading = false
    @State private var downloadError: String? = nil
    @State private var sessionStart = Date()
    @State private var showHighlightConversation = false
    @State private var conversationHighlightID: UUID? = nil

    @Query private var allChatTurns: [ChatTurn]

    var pdfReady: Bool {
        guard let url = paper.localPDFURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    var body: some View {
        HStack(spacing: 0) {
            // ── Copilot panel (LEFT) ─────────────────────────────────────
            if showCopilot {
                CopilotView(
                    paper: paper,
                    onJumpToPage: { viewModel.goToPage($0) },
                    onClose: { withAnimation { showCopilot = false } },
                    pendingQuery: $copilotPendingQuery,
                    pendingHighlightID: $copilotPendingHighlightID
                )
                .frame(width: 340)
                .transition(.move(edge: .leading).combined(with: .opacity))
                Divider()
            }

            // ── PDF viewer (CENTER) ──────────────────────────────────────
            ZStack {
                if pdfReady, let url = paper.localPDFURL {
                    GeometryReader { geo in
                        PDFKitView(
                            url: url,
                            highlights: paper.highlights,
                            initialPage: paper.lastPage,
                            viewModel: viewModel
                        )
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { value in
                                    // Only treat as tap — ignore selection drags
                                    let d = hypot(value.translation.width, value.translation.height)
                                    guard d < 8 else { return }
                                    viewModel.handleTap(at: value.location, viewSize: geo.size)
                                }
                        )
                    }
                    .ignoresSafeArea(edges: .bottom)

                    // Floating highlight toolbar (appears on text selection)
                    if viewModel.hasSelection {
                        VStack {
                            Spacer()
                            HighlightToolbar(
                                onHighlight: { color in applyHighlight(colorName: color) },
                                onNote: { showNoteEditor = true },
                                onAsk: {
                                    let selected = viewModel.selectionText
                                    // Auto-apply yellow highlight (clears selection internally)
                                    if let result = viewModel.highlightSelection(colorName: "yellow") {
                                        let highlight = Highlight(
                                            pageIndex: result.pageIndex,
                                            text: result.text,
                                            colorName: "yellow",
                                            boundsX: result.boundsX,
                                            boundsY: result.boundsY,
                                            boundsWidth: result.boundsWidth,
                                            boundsHeight: result.boundsHeight
                                        )
                                        highlight.paper = paper
                                        modelContext.insert(highlight)
                                        viewModel.registerAnnotation(result.annotation, highlightID: highlight.id)
                                        copilotPendingHighlightID = highlight.id
                                    } else {
                                        viewModel.pdfView?.clearSelection()
                                        copilotPendingHighlightID = nil
                                    }
                                    copilotPendingQuery = "Explain this passage: \"\(selected)\""
                                    withAnimation { showCopilot = true }
                                },
                                onDismiss: { viewModel.pdfView?.clearSelection() }
                            )
                            .padding(.bottom, 16)
                            .padding(.horizontal)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        .animation(.spring(duration: 0.25), value: viewModel.hasSelection)
                    }

                    // Delete-highlight toolbar (appears when tapping a highlight)
                    if viewModel.tappedHighlightID != nil {
                        VStack {
                            deleteHighlightBar
                                .transition(.move(edge: .top).combined(with: .opacity))
                            Spacer()
                        }
                        .animation(.spring(duration: 0.25), value: viewModel.tappedHighlightID)
                    }

                } else if isDownloading {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Downloading PDF…")
                            .foregroundStyle(.secondary)
                    }
                } else if let err = downloadError {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundStyle(.orange)
                        Text(err)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("Retry") { Task { await downloadPDF() } }
                            .buttonStyle(.bordered)
                    }
                } else {
                    ProgressView()
                }
            }

            // ── Annotations panel (RIGHT) ────────────────────────────────
            if showAnnotations {
                Divider()
                AnnotationPanel(
                    paper: paper,
                    onJumpToPage: { viewModel.goToPage($0) },
                    onClose: { withAnimation { showAnnotations = false } }
                )
                .frame(width: 300)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: showCopilot)
        .animation(.spring(duration: 0.3), value: showAnnotations)
        .navigationTitle(paper.title.isEmpty ? "Paper" : paper.title)
        .inlineTitleDisplayMode()
        .toolbar {
            if let onHome {
                ToolbarItem(placement: .navigation) {
                    Button {
                        onHome()
                    } label: {
                        Image(systemName: "house")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withAnimation { showAnnotations.toggle() }
                } label: {
                    Image(systemName: showAnnotations
                          ? "list.bullet.rectangle.fill"
                          : "list.bullet.rectangle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withAnimation { showCopilot.toggle() }
                } label: {
                    Label("DocBro", systemImage: "bubble.left.and.sparkles.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(showCopilot ? Color.purple : Color.indigo, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showNoteEditor) {
            NoteEditorSheet(paper: paper, highlight: nil)
        }
        .task {
            sessionStart = Date()
            paper.lastOpenedAt = Date()
            if !pdfReady { await downloadPDF() }
        }
        .onChange(of: viewModel.currentPageIndex) { _, newPage in
            paper.lastPage = newPage
        }
        .onChange(of: viewModel.totalPageCount) { _, total in
            paper.totalPages = total
        }
        .sheet(isPresented: $showHighlightConversation, onDismiss: {
            viewModel.tappedHighlightID = nil
        }) {
            if let hid = conversationHighlightID {
                HighlightConversationSheet(
                    highlightID: hid,
                    paper: paper,
                    onJumpToPage: { viewModel.goToPage($0) }
                )
            }
        }
        .onDisappear {
            paper.lastPage = viewModel.currentPageIndex
            paper.totalPages = viewModel.totalPageCount
            paper.totalReadingSeconds += Date().timeIntervalSince(sessionStart)

            let session = ReadingSession(paper: paper, startPage: paper.lastPage)
            session.endedAt = Date()
            session.endPage = viewModel.currentPageIndex
            modelContext.insert(session)
        }
    }

    // MARK: - Delete highlight bar

    private var tappedHighlightHasTurns: Bool {
        guard let hid = viewModel.tappedHighlightID else { return false }
        return allChatTurns.contains { $0.highlightID == hid }
    }

    private var deleteHighlightBar: some View {
        HStack {
            Image(systemName: "highlighter")
                .foregroundStyle(.secondary)
            Text("Highlight selected")
                .font(.subheadline)
            Spacer()

            if tappedHighlightHasTurns {
                Button("Previous questions") {
                    conversationHighlightID = viewModel.tappedHighlightID
                    showHighlightConversation = true
                }
                .font(.subheadline)
                .foregroundStyle(.purple)
                .buttonStyle(.plain)

                Divider().frame(height: 16)
            }

            Button("Remove") {
                if let hid = viewModel.tappedHighlightID {
                    deleteHighlight(id: hid)
                }
            }
            .foregroundStyle(.red)
            .buttonStyle(.plain)

            Button {
                viewModel.tappedHighlightID = nil
            } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 0))
        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
    }

    // MARK: - Actions

    private func applyHighlight(colorName: String) {
        guard let result = viewModel.highlightSelection(colorName: colorName) else { return }

        let highlight = Highlight(
            pageIndex: result.pageIndex,
            text: result.text,
            colorName: colorName,
            boundsX: result.boundsX,
            boundsY: result.boundsY,
            boundsWidth: result.boundsWidth,
            boundsHeight: result.boundsHeight
        )
        highlight.paper = paper
        modelContext.insert(highlight)
        // Register annotation so it can be tapped/deleted later
        viewModel.registerAnnotation(result.annotation, highlightID: highlight.id)
    }

    private func deleteHighlight(id: UUID) {
        viewModel.removeAnnotation(for: id)
        if let highlight = paper.highlights.first(where: { $0.id == id }) {
            if let note = paper.notes.first(where: { $0.highlightID == highlight.id }) {
                modelContext.delete(note)
            }
            modelContext.delete(highlight)
        }
    }

    private func downloadPDF() async {
        isDownloading = true
        downloadError = nil
        do {
            let meta = try await ArxivService.fetchMetadataFromURL(paper.sourceURL)
            let path = try await PDFDownloader.download(from: meta.pdfURL,
                                                        fileName: paper.id.uuidString)
            paper.pdfLocalPath = path
        } catch {
            downloadError = "Could not download PDF: \(error.localizedDescription)"
        }
        isDownloading = false
    }
}

// MARK: - Highlight Toolbar

struct HighlightToolbar: View {
    let onHighlight: (String) -> Void
    let onNote: () -> Void
    let onAsk: () -> Void
    let onDismiss: () -> Void

    private let colors = [
        ("yellow", Color.yellow),
        ("green",  Color.green),
        ("pink",   Color.pink),
        ("blue",   Color.blue),
    ]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(colors, id: \.0) { name, color in
                Button { onHighlight(name) } label: {
                    Circle()
                        .fill(color.opacity(0.8))
                        .frame(width: 30, height: 30)
                        .overlay(Circle().stroke(Color.primary.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            Divider().frame(height: 24)

            Button("Note", action: onNote)
                .font(.subheadline)
                .foregroundStyle(.blue)

            Button { onAsk() } label: {
                Label("Ask AI", systemImage: "bubble.left.and.sparkles.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.purple, in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
    }
}
