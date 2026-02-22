import SwiftUI

struct PaperRowView: View {
    let paper: Paper

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(paper.title.isEmpty ? "Untitled" : paper.title)
                .font(.headline)
                .lineLimit(2)

            if !paper.authors.isEmpty {
                Text(paper.authors.prefix(3).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                StatusBadge(status: paper.status)

                if paper.totalPages > 0 {
                    ProgressView(value: paper.progress)
                        .frame(maxWidth: 80)
                    Text("p.\(paper.lastPage + 1)/\(paper.totalPages)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                if let opened = paper.lastOpenedAt {
                    Text(opened, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct StatusBadge: View {
    let status: PaperStatus

    var body: some View {
        Text(status.label)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(badgeColor.opacity(0.15))
            .foregroundStyle(badgeColor)
            .clipShape(Capsule())
    }

    var badgeColor: Color {
        switch status {
        case .notStarted: .secondary
        case .inProgress: .blue
        case .finished:   .green
        }
    }
}
