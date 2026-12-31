import SwiftUI
import UniformTypeIdentifiers

struct FolderPickerView: View {
    @State private var isShowingPicker = false
    @State private var selectedFolderURL: URL?
    @Binding var state: State

    var body: some View {
        VStack(spacing: 12) {
            Button("Choose Folder") {
                isShowingPicker = true
            }

            if let url = selectedFolderURL {
                Text(url.path(percentEncoded: false))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fileImporter(
            isPresented: $isShowingPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let folderURL = urls.first else { return }
                selectedFolderURL = folderURL
                accessFolder(folderURL)
            case .failure(let error):
                print("Folder selection failed: \(error.localizedDescription)")
            }
        }
    }

    private func accessFolder(_ url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        state.cwd = url
    }
}
