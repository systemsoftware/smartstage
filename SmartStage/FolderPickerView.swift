import SwiftUI
import UniformTypeIdentifiers
import SwiftData

struct FolderPickerView: View {
    @Binding var repository: URL?
    @Binding var errorMessage: String?
    @State private var isShowingPicker = false

    @Environment(\.modelContext) private var context
    @Query private var recents: [RecentRepo]

    var body: some View {
        HStack {
            if let repository {
                Button {
                    isShowingPicker = true
                } label: {
                    Text(repository.path)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .help("Choose Repository")
                .accessibilityLabel("Choose Repository")
            } else {
                Text("Recent Repositories")
                    .font(.title2.bold())
                Spacer()
                Button {
                    isShowingPicker = true
                } label: {
                    Label("Choose Repository…", systemImage: "folder")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .onChange(of: repository) { _, folder in
            guard let folder else { return }
            let title = folder.absoluteString
            if let recent = recents.first(where: { $0.title == title }) {
                recent.lastOpened = .now
            } else {
                context.insert(RecentRepo(title: title))
            }
        }
        .fileImporter(isPresented: $isShowingPicker, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder):
                repository = folder
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }
}
