import SwiftUI

struct GitStatusListView: View {
    let files: [GitFileEntry]
    var onToggleStage: (GitFileEntry, Bool) -> Void
    
    @AppStorage("showType") var showType = 0

    var body: some View {
        List(files) { file in
            HStack {
                Toggle(
                    "Stage \(file.path)",
                    isOn: Binding(
                        get: { file.isStaged },
                        set: { shouldStage in
                            onToggleStage(file, shouldStage)
                        }
                    )
                )
                .toggleStyle(.checkbox)
                .labelsHidden()

                Button(showType == 0 ? file.displayStatus.rawValue.uppercased() : file.porcelainCode)
                {
                    if showType == 0 {
                        showType = 1
                    } else {
                        showType = 0
                    }
                }
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)

                Text(file.path)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}
