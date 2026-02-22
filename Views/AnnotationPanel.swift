import SwiftUI
import SwiftData

struct AnnotationPanel: View {
    let paper: Paper
    let onJumpToPage: (Int) -> Void
    let onClose: () -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var showNoteEditor = false
    @State private var editingHighlight: Highlight? = nil

    func deleteHighlight(_ h: Highlight) {
        if let note = paper.notes.first(where: { $0.highlightID == h.id }) {
            modelContext.delete(note)
        }
        modelContext.delete(h)
    }

    var sortedHighlights: [Highlight] {
        paper.highlights.sorted { $0.pageIndex < $1.pageIndex || ($0.pageIndex == $1.pageIndex && $0.createdAt < $1.createdAt) }
    }

    var freeformNotes: [Note] {
        paper.notes.filter { $0.highlightID == nil }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Panel header
            HStack {
                Text("Annotations")
                    .font(.headline)
                Spacer()
                Button {
                    editingHighlight = nil
                    showNoteEditor = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            Divider()

            if paper.highlights.isEmpty && freeformNotes.isEmpty {
                ContentUnavailableView(
                    "No Annotations",
                    systemImage: "highlighter",
                    description: Text("Select text in the PDF to highlight it.")
                )
            } else {
                List {
                    if !paper.highlights.isEmpty {
                        Section("Highlights (\(paper.highlights.count))") {
                            ForEach(sortedHighlights) { highlight in
                                HStack(alignment: .top, spacing: 4) {
                                    HighlightRow(
                                        highlight: highlight,
                                        note: paper.notes.first(where: { $0.highlightID == highlight.id }),
                                        onTap: { onJumpToPage(highlight.pageIndex) },
                                        onAddNote: {
                                            editingHighlight = highlight
                                            showNoteEditor = true
                                        },
                                        onDeleteNote: { deleteHighlight(highlight) }
                                    )
                                    Button {
                                        deleteHighlight(highlight)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.red.opacity(0.7))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 4)
                                }
                            }
                            .onDelete { offsets in
                                let items = sortedHighlights
                                for idx in offsets { deleteHighlight(items[idx]) }
                            }
                        }
                    }

                    if !freeformNotes.isEmpty {
                        Section("Notes (\(freeformNotes.count))") {
                            ForEach(freeformNotes) { note in
                                HStack(alignment: .top, spacing: 4) {
                                    Text(note.content)
                                        .font(.body)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button {
                                        if let hid = note.highlightID,
                                           let h = paper.highlights.first(where: { $0.id == hid }) {
                                            deleteHighlight(h)
                                        } else {
                                            modelContext.delete(note)
                                        }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.red.opacity(0.7))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    let note = freeformNotes[idx]
                                    if let hid = note.highlightID,
                                       let h = paper.highlights.first(where: { $0.id == hid }) {
                                        deleteHighlight(h)
                                    } else {
                                        modelContext.delete(note)
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(isPresented: $showNoteEditor) {
            NoteEditorSheet(paper: paper, highlight: editingHighlight)
        }
    }
}

struct HighlightRow: View {
    let highlight: Highlight
    let note: Note?
    let onTap: () -> Void
    let onAddNote: () -> Void
    var onDeleteNote: (() -> Void)? = nil

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(highlightColor(name: highlight.colorName))
                        .frame(width: 4, height: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(highlight.text)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        Text("Page \(highlight.pageIndex + 1)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let note {
                    HStack(alignment: .top, spacing: 4) {
                        Text(note.content)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let onDeleteNote {
                            Button(action: onDeleteNote) {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Button("Add note…", action: onAddNote)
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
            }
        }
        .buttonStyle(.plain)
    }

    func highlightColor(name: String) -> Color {
        switch name {
        case "yellow": .yellow
        case "green":  .green
        case "pink":   .pink
        case "blue":   .blue
        default:       .yellow
        }
    }
}
