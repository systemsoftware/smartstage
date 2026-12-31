import SwiftUI

struct GitStatusListView: View {
    let files: [GitFileEntry]
    var onToggleStage: (GitFileEntry, Bool) -> Void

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

                Text(file.displayStatus.rawValue.uppercased())
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)

                Text(file.path)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}
