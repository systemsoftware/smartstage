import SwiftUI
import FoundationModels
import SwiftData

@MainActor
@Observable
final class State {
    var cwd: URL? = nil
}

struct ContentView: View {
    
    private var model = SystemLanguageModel.default
    
    @State var suggestedCommitMessage = ""
    @State var suggestedCommitBody = ""
    @State private var state = State()
    
    @State var loading = false

        var body: some View {
                switch model.availability {
                case .available:
                    if suggestedCommitMessage.isEmpty {
                        SummarizeView(msg: $suggestedCommitMessage, bdy: $suggestedCommitBody, state: $state, loading: $loading)
                    } else {
                        CommitView(msg: $suggestedCommitMessage, bdy: $suggestedCommitBody, state: $state)
                    }
                case .unavailable(.deviceNotEligible):
                    ContentUnavailableView("Unavailable", systemImage: "apple.intelligence.badge.xmark", description: Text("Your device is not supported."))
                case .unavailable(.modelNotReady):
                    ContentUnavailableView("Unavailable", systemImage: "apple.intelligence", description: Text("The model isn't ready yet."))
                case .unavailable(_):
                    ContentUnavailableView("Unavailable", systemImage: "questionmark", description: Text("An enknown error occured"))
                }
    }
}



struct SummarizeView: View {
    
    @Binding var msg: String
    @Binding var bdy: String
    @Binding var state: State
    @Binding var loading: Bool
    
    @State var onlyStaged = true
    @State var detailedToo = true
    
    var body: some View {
        if loading {
            ProgressView()
        } else {
            VStack {
            FolderPickerView(state: $state)
                Toggle("Only Staged", isOn: $onlyStaged)
                Toggle("Detailed Description", isOn: $detailedToo)
                Button("Generate Commit Message") {
                    Task {
                        do {
                            loading = true
                            let diff = try runGitCommand([
                                "--no-pager",
                                "diff",
                                onlyStaged ? "--cached" : "HEAD",
                                "--no-color",
                                "--no-ext-diff",
                                "--no-textconv"
                            ], state: state)
                            msg = await summarize(text: diff, type: 1)
                            if detailedToo {
                                bdy = await summarize(text: diff, type: 2)
                            }
                            loading = false
                        } catch {
                            print("Failed to run command: \(error)")
                        }
                    }
                }
            }
        }
    }
    
}


struct CommitView: View {
    
    @Binding var msg: String
    @Binding var bdy: String
    @Binding var state: State
    
    var body: some View {
        VStack {
            Text(msg)
            Text(bdy)
            Button("Commit") {
                do {
                    let output = try runGitCommand([
                        "commit",
                        "-m", msg,
                        "-m", bdy
                    ], state: state)
                    print(output)
                } catch {
                    print("Failed to run command: \(error)")
                }
            }
        }
    }
    
}


