import SwiftUI
import FoundationModels

#if os(macOS)
import AppKit
#endif

enum Status: String, CaseIterable {
    case modified = "modified"
    case untracked = "untracked"
    case deleted = "deleted"
    case added = "added"
    case renamed = "renamed"
    case copied = "copied"
    case unmodified = "unmodified"
    case ignored = "ignored"
    case unmerged = "unmerged"
}

struct ContentView: View {
    private let model = SystemLanguageModel.default

    @State private var repository: URL?
    @State private var onlyStaged = true
    @State private var includeDescription = true
    @State private var subject = ""
    @State private var description = ""
    @State private var reviewing = false
    @State private var working = false
    @State private var committed = false
    @State private var errorMessage: String?

    var body: some View {
        VStack {
            switch model.availability {
            case .available:
                if committed {
                    success
                } else if reviewing {
                    review
                } else {
                    setup
                }
            case .unavailable(.deviceNotEligible):
                unavailable("This device doesn’t support Apple Intelligence.")
            case .unavailable(.modelNotReady):
                unavailable("The language model is still downloading. Try again when it’s ready.")
            case .unavailable(.appleIntelligenceNotEnabled):
                unavailable("Turn on Apple Intelligence in System Settings to generate messages.")
            case .unavailable:
                unavailable("The language model is currently unavailable.")
            }
        }
        .padding(20)
        .frame(minWidth: 420, minHeight: 210)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert("SmartStage", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var files: [GitFileEntry] = []
    @State private var staging = false

    private var setup: some View {
        VStack(spacing: 16) {
            if repository == nil {
                Spacer()
            }
            FolderPickerView(repository: $repository, errorMessage: $errorMessage)
                .disabled(working || staging)
            if repository != nil {
                HStack {
                    Picker("Message from", selection: $onlyStaged) {
                        Text("Staged only").tag(true)
                        Text("All tracked").tag(false)
                    }
                    .pickerStyle(.segmented)
                    Spacer()
                    Toggle("Include a detailed description", isOn: $includeDescription)
                        .toggleStyle(.checkbox)
                }
                .disabled(working || staging)
                
                
                GitStatusListView(files: files) { file, shouldStage in
                    let paths = [file.path] + (file.originalPath.map { [$0] } ?? [])
                    let command = shouldStage ? ["add", "--"] : ["reset", "-q", "--"]
                    Task { await updateIndex(command + paths) }
                }
                .disabled(working || staging)
                .task(id: scenePhase == .active && !staging ? repository : nil) {
                    guard scenePhase == .active, !staging else { return }
                    await refreshStatus()
                }
                .onChange(of: repository) { files = [] }
            } else {
                Spacer()
            }

            HStack {
                if working || staging {
                    ProgressView().controlSize(.small)
                    Text(staging ? "Updating staged changes…" : "Generating message…")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    Spacer()
                    Button("Stage All") {
                        Task { await updateIndex(["add", "-A"]) }
                    }
                    .disabled(repository == nil || !files.contains { $0.worktree != .unmodified })
                }
                Button("Generate Message") {
                    Task { await generate() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(repository == nil || working || staging)
            }
        }
    }

    private func refreshStatus() async {
        guard let folder = repository else { return }
        do {
            let output = try await runGitCommand([
                "status", "--porcelain=v2", "-z", "--untracked-files=all"
            ], in: folder)
            guard !Task.isCancelled else { return }
            files = parsePorcelainV2Z(output)
        } catch {
            guard !Task.isCancelled else { return }
            files = []
            errorMessage = error.localizedDescription
        }
    }

    private func updateIndex(_ command: [String]) async {
        guard let folder = repository, !working, !staging else { return }
        staging = true
        defer { staging = false }
        do {
            try await runGitCommand(["--literal-pathspecs"] + command, in: folder)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let url = repository {
                Label(url.lastPathComponent, systemImage: "folder")
                    .help(url.path)
            }
            TextField("Subject", text: $subject, prompt: Text("Commit subject"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .disabled(working)

            if includeDescription {
                TextEditor(text: $description)
                    .border(.separator)
                    .accessibilityLabel("Description")
                    .disabled(working)
            } else {
                Spacer(minLength: 0)
            }

            if !onlyStaged {
                Text("The message covers all tracked changes. Git will commit only staged changes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                if working {
                    ProgressView().controlSize(.small)
                    Text("Committing…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Back") { reviewing = false }
                    .keyboardShortcut(.cancelAction)
                    .disabled(working)
                Button("Commit Staged Changes") {
                    Task { await commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(working || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear {
            #if os(macOS)
            NSApp.requestUserAttention(.informationalRequest)
            #endif
        }
    }

    @AppStorage("remote") var remote = "origin"
    @AppStorage("branch") var branch = "main"

    @State var pushed = false
    @State var isPushing = false
    @State var showPush = false
    @State private var pushError: String?
    @State private var draftRemote = ""
    @State private var draftBranch = ""

    private var success: some View {
        VStack(spacing: 12) {
            Label("Changes committed", systemImage: "checkmark.circle")
                .font(.headline)
            Text(subject)
                .foregroundStyle(.secondary)
                .lineLimit(3)

            HStack {
                ControlGroup {
                    Button(isPushing ? "Pushing…" : "Push") {
                        Task { await push(to: remote, branch: branch) }
                    }
                    .help("Push \(branch) to \(remote)")
                    .disabled(remote.isEmpty || branch.isEmpty)
                    Button {
                        draftRemote = remote
                        draftBranch = branch
                        pushError = nil
                        showPush = true
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel("Choose remote and branch")
                    .help("Choose remote and branch")
                }
                .disabled(pushed || isPushing)

                Button("New Message") {
                    pushed = false
                    isPushing = false
                    committed = false
                    subject = ""
                    description = ""
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isPushing)
            }
            .sheet(isPresented: $showPush) {
                pushSheet
            }
        }
        .multilineTextAlignment(.center)
    }

    private var pushSheet: some View {
        let targetRemote = draftRemote.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetBranch = draftBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 16) {
            Form {
                TextField("Remote", text: $draftRemote)
                TextField("Branch", text: $draftBranch)
            }
            .formStyle(.columns)
            .textFieldStyle(.roundedBorder)
            .disabled(isPushing)

            if let pushError {
                Text(pushError)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            HStack {
                if isPushing {
                    ProgressView().controlSize(.small)
                    Text("Pushing…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { showPush = false }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isPushing)
                Button("Push") {
                    Task { await push(to: targetRemote, branch: targetBranch) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isPushing || pushed || targetRemote.isEmpty || targetBranch.isEmpty)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(width: 360)
        .interactiveDismissDisabled(isPushing)
    }

    private func push(to remote: String, branch: String) async {
        guard let folder = repository, !isPushing, !pushed else { return }
        isPushing = true
        pushError = nil
        defer { isPushing = false }
        do {
            try await runGitCommand(["push", "--", remote, branch], in: folder)
            self.remote = remote
            self.branch = branch
            pushed = true
            showPush = false
        } catch {
            if showPush {
                pushError = error.localizedDescription
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func unavailable(_ message: String) -> some View {
        ContentUnavailableView("Apple Intelligence", systemImage: "apple.intelligence",
                               description: Text(message))
    }

    private func generate() async {
        guard let folder = repository, !working, !staging else { return }
        working = true
        defer { working = false }
        do {
            let scope = onlyStaged ? "--cached" : "HEAD"
            let diff = try await runGitCommand([
                "--no-pager", "diff", scope, "--unified=0", "--no-color", "--no-ext-diff", "--no-textconv"
            ], in: folder)
            guard !diff.isEmpty else {
                errorMessage = onlyStaged ? "Stage changes in Git before generating a message." : "No tracked changes found."
                return
            }
            let message = try await summarize(diff: diff, includeDescription: includeDescription)
            subject = message.subject
            description = message.body
            reviewing = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func commit() async {
        guard let folder = repository, !working else { return }
        working = true
        defer { working = false }
        do {
            try await runGitCommand(["commit", "-m", subject, "-m", description], in: folder)
            reviewing = false
            committed = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
