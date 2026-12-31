import SwiftUI
import AppKit
import SwiftData

@Model final class RecentRepo {
    var title: String
    var lastOpened: Date?

    init(title: String) {
        self.title = title
        lastOpened = .now
    }
}

struct RecentRepoView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [
        SortDescriptor(\RecentRepo.lastOpened, order: .reverse),
        SortDescriptor(\RecentRepo.title)
    ]) private var recents: [RecentRepo]
    @State private var hovered: String?

    @Binding var repo: URL?

    private var uniqueRecents: [RecentRepo] {
        var seen = Set<String>()
        return recents.filter { seen.insert($0.title).inserted }
    }

    var body: some View {
        if recents.isEmpty {
            ContentUnavailableView(
                "No Recent Repositories",
                systemImage: "folder",
                description: Text("Choose a Git repository to get started.")
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(uniqueRecents) { recent in
                        if let url = URL(string: recent.title), url.isFileURL {
                            row(for: url, recent: recent)
                        }
                    }
                }
            }
        }
    }

    private func row(for url: URL, recent: RecentRepo) -> some View {
        let parent = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        return Button {
            repo = url
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.lastPathComponent)
                        .font(.headline)
                    Text(parent)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .truncationMode(.middle)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hovered = inside ? recent.title : nil
        }
        .help(url.path)
        .contextMenu {
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Divider()
            Button("Remove from Recents") {
                for entry in recents where entry.title == recent.title {
                    context.delete(entry)
                }
            }
        }
    }
}
