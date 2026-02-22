import SwiftUI
import SwiftData

struct AddPaperSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var urlText = ""
    @State private var isLoading = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://arxiv.org/abs/2301.12345", text: $urlText)
                        .autocorrectionDisabled()
#if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .submitLabel(.go)
#endif
                        .onSubmit { Task { await submit() } }
                } header: {
                    Text("Paper URL")
                } footer: {
                    Text("Paste an arXiv link (arxiv.org/abs/… or .../pdf/…) or a direct PDF URL.")
                }

                if let msg = errorMessage {
                    Section {
                        Label(msg, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Paper")
            .inlineTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isLoading {
                        ProgressView()
                    } else {
                        Button("Add") { Task { await submit() } }
                            .disabled(urlText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func submit() async {
        var raw = urlText.trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty else { return }
        if !raw.hasPrefix("http://") && !raw.hasPrefix("https://") {
            raw = "https://" + raw
        }

        isLoading = true
        errorMessage = nil

        do {
            let meta = try await ArxivService.fetchMetadataFromURL(raw)
            let paper = Paper(title: meta.title,
                              authors: meta.authors,
                              abstract: meta.abstract,
                              sourceURL: raw)
            modelContext.insert(paper)

            // Download PDF in the background so the sheet can close immediately
            let paperID = paper.id.uuidString
            let pdfURL = meta.pdfURL
            Task {
                if let localPath = try? await PDFDownloader.download(from: pdfURL, fileName: paperID) {
                    paper.pdfLocalPath = localPath
                }
            }

            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
