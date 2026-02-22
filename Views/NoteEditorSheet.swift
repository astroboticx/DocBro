import SwiftUI
import SwiftData

struct NoteEditorSheet: View {
    let paper: Paper
    let highlight: Highlight?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                if let highlight {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "highlighter")
                                .foregroundStyle(.secondary)
                            Text("Page \(highlight.pageIndex + 1)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("\u{201C}\(highlight.text)\u{201D}")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08))

                    Divider()
                }

                TextEditor(text: $noteText)
                    .padding(.horizontal)
                    .padding(.top, 8)
            }
            .navigationTitle(highlight != nil ? "Note on Highlight" : "New Note")
            .inlineTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveNote()
                        dismiss()
                    }
                    .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                // Pre-fill if editing existing note on this highlight
                if let highlight,
                   let existing = paper.notes.first(where: { $0.highlightID == highlight.id }) {
                    noteText = existing.content
                }
            }
        }
    }

    private func saveNote() {
        let trimmed = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let highlight {
            // Update or create note for this highlight
            if let existing = paper.notes.first(where: { $0.highlightID == highlight.id }) {
                existing.content = trimmed
            } else {
                let note = Note(content: trimmed, paper: paper, highlightID: highlight.id)
                modelContext.insert(note)
                highlight.noteID = note.id
            }
        } else {
            let note = Note(content: trimmed, paper: paper)
            modelContext.insert(note)
        }
    }
}
