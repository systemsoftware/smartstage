import SwiftUI
import UniformTypeIdentifiers

struct FolderPickerView: View {
    @Binding var repository: URL?
    @Binding var errorMessage: String?
    @State private var isShowingPicker = false

    var body: some View {
        HStack {
            Label("Repository", systemImage: "folder")
            Text(repository?.path ?? "No folder selected")
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Choose…") {
                isShowingPicker = true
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
