import SwiftUI
import SwiftData

enum SortFilter: String, CaseIterable {
    case recentlyRead = "Recently Read"
    case inProgress   = "In Progress"
    case notStarted   = "Not Started"
    case newest       = "Newest"
}

struct ReadingListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Paper.addedAt, order: .reverse) private var allPapers: [Paper]

    @State private var showAddPaper = false
    @State private var sortFilter: SortFilter = .recentlyRead
    @State private var selectedPaper: Paper? = nil

    var displayedPapers: [Paper] {
        switch sortFilter {
        case .recentlyRead:
            return allPapers.sorted {
                ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt)
            }
        case .inProgress:
            return allPapers
                .filter { $0.status == .inProgress }
                .sorted { ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt) }
        case .notStarted:
            return allPapers
                .filter { $0.status == .notStarted }
                .sorted { $0.addedAt > $1.addedAt }
        case .newest:
            return allPapers.sorted { $0.addedAt > $1.addedAt }
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            if let paper = selectedPaper {
                ReaderView(paper: paper, onHome: { selectedPaper = nil })
            } else {
                ContentUnavailableView(
                    "No Paper Selected",
                    systemImage: "doc.text",
                    description: Text("Choose a paper from the list.")
                )
            }
        }
        .sheet(isPresented: $showAddPaper) {
            AddPaperSheet()
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        Group {
            if allPapers.isEmpty {
                ContentUnavailableView(
                    "No Papers Yet",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Tap + to add a paper via arXiv link or PDF URL.")
                )
            } else if displayedPapers.isEmpty {
                ContentUnavailableView(
                    "Nothing Here",
                    systemImage: "tray",
                    description: Text("No papers match the current filter.")
                )
            } else {
                List(selection: $selectedPaper) {
                    ForEach(displayedPapers) { paper in
                        PaperRowView(paper: paper)
                            .tag(paper)
                    }
                    .onDelete(perform: delete)
                }
            }
        }
        .navigationTitle("DocBro")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Picker("Filter", selection: $sortFilter) {
                        ForEach(SortFilter.allCases, id: \.self) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                } label: {
                    Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showAddPaper = true } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }

    // MARK: - Delete

    private func delete(at offsets: IndexSet) {
        for idx in offsets {
            let paper = displayedPapers[idx]
            if selectedPaper?.id == paper.id {
                selectedPaper = nil
            }
            if let url = paper.localPDFURL {
                try? FileManager.default.removeItem(at: url)
            }
            modelContext.delete(paper)
        }
    }
}
