import SwiftUI
import AppKit

struct GitStatusListView: View {
    let files: [GitFileEntry]
    var repo: URL?
    var refreshFn: () async -> Void
    var onToggleStage: (GitFileEntry, Bool) -> Void
    
    @AppStorage("showType") var showType = 0
    
    @State var showConfirmRestore = false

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
            .contextMenu {
                if let url = URL(string:file.path) {
                    Button("Open") {
                        NSWorkspace.shared.open(url)
                    }
                    Button("Copy path") {
                        NSPasteboard.general.setString(file.path, forType: .string)
                    }
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    Divider()
                    Button("Move to Trash") {
                        do {
                                   var resultingURL: NSURL?
                                   try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                                   print("Moved to trash at: \(resultingURL?.path ?? "unknown")")
                               } catch {
                                   print("Failed to move item to trash: \(error.localizedDescription)")
                               }
                    }
                    Button("Discard Local Changes") {
                        showConfirmRestore = true
                    }
                } else {
                    Text("An error occured")
                        .disabled(true)
                }
            }
            .alert("Are you sure you want to discard changes?", isPresented: $showConfirmRestore, actions: {
                Button("No", role:.cancel) {
                    showConfirmRestore = false
                }
                Button("Yes", role:.destructive) {
                    Task {
                        guard let repo else { return }
                        do {
                            var args = ["restore"]
                            if file.isStaged {
                                args.append(contentsOf: ["--staged", "--worktree"])
                            }
                            args.append(contentsOf: ["--", file.path])
                            try await runGitCommand(args, in: repo)
                            await refreshFn()
                        } catch {
                            print(error)
                        }
                    }
                }
            })
        }
    }
}
