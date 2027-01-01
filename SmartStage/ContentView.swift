import SwiftUI
import FoundationModels
import AppKit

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

    @Environment(\.appearsActive) var appearsActive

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

    private enum RemoteSheet: Identifiable {
        case add
        case credentials(name: String, address: String)

        var id: String {
            switch self {
            case .add: return "add"
            case .credentials(let name, _): return "credentials-" + name
            }
        }
    }

    @State private var remoteSheet: RemoteSheet?
    @State private var showRemotes = false
    @State private var remoteToRemove: String?
    @State private var removingRemote = false
    @State private var removalError: String?
    @State private var remotes: [String: String] = [:]
    @State private var httpsPushURLs: [String: String] = [:]
    @State private var remoteError: String?
    @State private var loadingRemotes = false

    private var remoteNames: [String] { remotes.keys.sorted() }

    @AppStorage("refreshOnFocus") var refreshOnFocus = true

    private var setup: some View {
        VStack(spacing: 16) {
            HStack {
                if let repo = repository {
                    
                    Button {
                        repository = nil
                    } label: {
                        Image(systemName: "arrow.left")
                    }
                    .buttonStyle(.plain)
                    .disabled(working || staging)
                    .help("Change repo")
                    
                    Button {
                        showRemotes.toggle()
                    } label: {
                        Image(systemName: "server.rack")
                    }
                    .buttonStyle(.plain)
                    .help("Remotes")
                    .accessibilityLabel("Remotes")
                    .disabled(working || staging)
                    .popover(isPresented: $showRemotes) {
                        Group {
                            if let name = remoteToRemove {
                                removeRemoteConfirmation(name)
                            } else {
                                remotesList
                            }
                        }
                        .padding(16)
                        .frame(width: 360)
                        .task { await refreshRemotes() }
                        .onDisappear { remoteToRemove = nil }
                    }
                    .popover(isPresented: $showPushNow) {
                        pushSheet
                    }
                    .popover(item: $remoteSheet) { sheet in
                        switch sheet {
                        case .add:
                            AddRemoteSheet(repository: repo, existingNames: remoteNames, restoreBool: $showRemotes) {
                                Task { await refreshRemotes() }
                            }
                        case .credentials(let name, let address):
                            RemoteCredentialSheet(repository: repo, name: name, address: address, restoreBool: $showRemotes)
                        }
                    }
                }

                FolderPickerView(repository: $repository, errorMessage: $errorMessage)
                    .disabled(working || staging)

                if repository != nil {
                    Button {
                        Task { await refreshStatus() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .contextMenu {
                        Toggle("Refresh on window focus", isOn: $refreshOnFocus)
                    }
                    .buttonStyle(.plain)
                    .disabled(working || staging)
                    
                    Button {
                        reviewing = true
                    } label: {
                        Image(systemName: "arrow.right")
                    }
                    .buttonStyle(.plain)
                    .disabled(working || staging)
                }
            }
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


                GitStatusListView(files: files, repo: repository, refreshFn: refreshStatus) { file, shouldStage in
                    let paths = [file.path] + (file.originalPath.map { [$0] } ?? [])
                    let command = shouldStage ? ["add", "--"] : ["reset", "-q", "--"]
                    Task { await updateIndex(command + paths) }
                }
                .disabled(working || staging)
                .task(id: scenePhase == .active && !staging ? repository : nil) {
                    guard scenePhase == .active, !staging else { return }
                    await refreshStatus()
                }
                .onChange(of: appearsActive) { _,n in
                    if !n || !refreshOnFocus || staging || working { return }
                    print("Refreshing...")
                    Task { await refreshStatus() }
                }
                .onChange(of: repository) {
                    files = []
                    remotes = [:]
                    httpsPushURLs = [:]
                    remoteError = nil
                }
                .task(id: repository) { await refreshRemotes() }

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
                        .disabled(!files.contains { $0.worktree != .unmodified })
                    }
                    Button("Generate Message") {
                        Task { await generate() }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || staging)
                }
            } else {
                RecentRepoView(repo: $repository)
            }
        }
    }

    @State var showPushNow = false

    private var remotesList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Remotes").font(.headline)
                Spacer()
                Button {
                    showRemotes = false
                    remoteSheet = .add
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.plain)
                .help("Add Remote")
                .accessibilityLabel("Add Remote")
            }
            if loadingRemotes && remotes.isEmpty {
                ProgressView("Loading remotes…").controlSize(.small)
            } else if let remoteError {
                Text(remoteError).foregroundStyle(.secondary)
            } else if remoteNames.isEmpty {
                Text("No remotes configured").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(remoteNames, id: \.self) { name in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(name).fontWeight(.medium)
                                    Spacer()
                                    if let target = httpsPushURLs[name] {
                                        
                                        Button("Push") {
                                            openPushSheet(remote: name, branch: "main", pushNow: true)
                                        }
                                       
                                        
                                        Button {
                                            showRemotes = false
                                            remoteSheet = .credentials(name: name, address: target)
                                        } label: {
                                            Label("Set Credentials", systemImage: "key")
                                                .labelStyle(.iconOnly)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Set Credentials for \(name)")
                                        .accessibilityLabel("Set Credentials for \(name)")
                                    }

                                    Button(role: .destructive) {
                                        removalError = nil
                                        remoteToRemove = name
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.plain)
                                    .help("Remove \(name)")
                                    .accessibilityLabel("Remove \(name)")
                                    .disabled(removingRemote)
                                }
                                Text(remotes[name] ?? "")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: min(CGFloat(remoteNames.count) * 52, 260))
            }
        }
    }

    private func removeRemoteConfirmation(_ name: String) -> some View {
        VStack(spacing: 12) {
            Text("Are you sure you want to remove \(name)?")
            if let removalError {
                Text(removalError)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("No", role: .cancel) {
                    remoteToRemove = nil
                }
                Button("Yes", role: .destructive) {
                    guard let folder = repository else { return }
                    removingRemote = true
                    Task {
                        defer { removingRemote = false }
                        do {
                            try await runGitCommand(["remote", "remove", name], in: folder)
                            guard repository == folder else { return }
                            await refreshRemotes()
                            remoteToRemove = nil
                        } catch {
                            removalError = error.localizedDescription
                        }
                    }
                }
            }
            .disabled(removingRemote)
        }
    }

    private func refreshRemotes() async {
        guard let folder = repository else { return }
        loadingRemotes = true
        defer { loadingRemotes = false }
        do {
            let output = try await runGitCommand(["remote", "-v"], in: folder)
            guard !Task.isCancelled, folder == repository else { return }
            var entries: [String: String] = [:]
            var pushURLs: [String: String] = [:]
            for line in output.split(separator: "\n") {
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let name = String(parts[0])
                if parts[1].hasSuffix(" (push)") {
                    let address = String(parts[1].dropLast(" (push)".count))
                    if pushURLs[name] == nil { pushURLs[name] = address }
                    continue
                }
                guard parts[1].hasSuffix(" (fetch)") else { continue }
                let address = String(parts[1].dropLast(" (fetch)".count))
                var url = URLComponents(string: address)
                if url?.user != nil || url?.password != nil {
                    url?.user = nil
                    url?.password = nil
                    entries[name] = url?.string ?? "URL unavailable"
                } else {
                    entries[name] = address
                }
            }
            remotes = entries
            httpsPushURLs = pushURLs.compactMapValues { RemoteCredentialStore.account(for: $0) }
            remoteError = nil
        } catch {
            guard !Task.isCancelled, folder == repository else { return }
            remoteError = error.localizedDescription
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

                TextEditor(text: $description)
                    .border(.separator)
                    .accessibilityLabel("Description")
                    .disabled(working)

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
            NSApp.requestUserAttention(.informationalRequest)
        }
    }

    @State var remote = "origin"
    @State var branch = "main"

    @State var pushed = false
    @State var isPushing = false
    @State var showPush = false
    @State private var pushError: String?
    @State private var checkingAccess = false
    @State private var draftRemote = ""
    @State private var draftBranch = ""

    private var success: some View {
        VStack(spacing: 12) {
            Spacer()
            Label("Changes committed", systemImage: "checkmark.circle")
                .font(.headline)
            Text(subject)
                .foregroundStyle(.secondary)
                .lineLimit(3)

            Spacer()


            HStack {
                Spacer()
                ControlGroup {
                    Button(isPushing ? "Pushing…" : "Push") {
                        Task { await push(to: remote, branch: branch) }
                    }
                    .task {
                        guard let folder = repository, !isPushing, !pushed else { return }
                        do {
                            let pushRef = try await runGitCommand(["rev-parse", "--abbrev-ref", "@{push}"], in: folder)
                                .trimmingCharacters(in: .whitespacesAndNewlines)

                            guard let remoteName = pushRef.split(separator: "/", maxSplits: 1).first else {
                                throw URLError(.cannotParseResponse)
                            }

                            remote = String(remoteName)

                            branch = try await runGitCommand(["branch", "--show-current"], in: folder)
                        } catch {
                            print(error)
                            remote = remoteNames.count == 1 ? remoteNames[0] : "origin"
                            branch = "main"
                        }
                    }
                    .help("Push \(branch) to \(remote)")
                    .disabled(remote.isEmpty || branch.isEmpty)
                    Button {
                        openPushSheet(remote: remote, branch: branch)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel("Choose remote and branch")
                    .help("Choose remote and branch")
                }
                .disabled(pushed || isPushing)


                Button("Done") {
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

    private func openPushSheet(remote: String, branch: String, error: String? = nil, pushNow: Bool = false) {
        draftRemote = remote
        draftBranch = branch
        pushError = error
        if pushNow {
            showRemotes = false
            showPushNow = true
        } else {
            showPush = true
        }
    }

    private func pushAccount(for name: String) -> String? {
        guard let repository, let target = httpsPushURLs[name] else { return nil }
        switch RemoteCredentialStore.selection(repository: repository, remote: name, address: target) {
        case .anonymous: return "Anonymous"
        case .saved(let name): return name
        case .previous: return "Saved for this URL"
        case .new: return nil
        }
    }

    private var pushSheet: some View {
        let targetRemote = draftRemote.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetBranch = draftBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 16) {
            Form {
                HStack {
                    TextField("Remote", text: $draftRemote)
                    if !remoteNames.isEmpty {
                        Menu {
                            ForEach(remoteNames, id: \.self) { name in
                                Button(name) { draftRemote = name }
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .buttonStyle(.plain)
                        .accessibilityLabel("Choose a configured remote")
                    }
                }
                TextField("Branch", text: $draftBranch)
                if let account = pushAccount(for: targetRemote) {
                    LabeledContent("Account", value: account)
                }
            }
            .formStyle(.columns)
            .textFieldStyle(.roundedBorder)
            .disabled(isPushing)
            .task { await refreshRemotes() }
            .onChange(of: draftRemote) { pushError = nil }
            .onChange(of: draftBranch) { pushError = nil }

            if let pushError {
                Text(pushError)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            HStack {
                if isPushing {
                    ProgressView().controlSize(.small)
                    Text(checkingAccess ? "Checking…" : "Pushing…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    if showPushNow {
                        showPushNow = false
                        showRemotes = true
                    }
                    showPush = false
                }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isPushing)
                Button("Check Access") {
                    Task { await push(to: targetRemote, branch: targetBranch, dryRun: true) }
                }
                .help("Run a dry-run push without updating the remote")
                .disabled(isPushing || pushed || targetRemote.isEmpty || targetBranch.isEmpty)
                Button("Push") {
                    Task { await push(to: targetRemote, branch: targetBranch) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isPushing || pushed || targetRemote.isEmpty || targetBranch.isEmpty)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(width: 410)
        .interactiveDismissDisabled(isPushing)
    }

    private func push(to remote: String, branch: String, dryRun: Bool = false) async {
        guard let folder = repository, !isPushing, !pushed else { return }
        isPushing = true
        pushError = nil
        checkingAccess = dryRun
        defer {
            isPushing = false
            checkingAccess = false
        }
        var address: String?
        do {
            if RemoteCredentialStore.account(for: remote) != nil {
                address = remote
            } else if remoteNames.contains(remote) {
                address = try await runGitCommand(["remote", "get-url", "--push", "--", remote], in: folder)
            }
            let arguments = dryRun ? ["push", "--dry-run", "--", remote, branch] : ["push", "--", remote, branch]
            try await runGitCommand(arguments, in: folder, pushURL: address, remote: remote)
            if dryRun {
                pushError = "Dry run succeeded. Git contacted the remote without updating it."
                return
            }
            self.remote = remote
            self.branch = branch
            pushed = true
            showPush = false
        } catch {
            let message = error.localizedDescription
            if let address, URLComponents(string: address)?.host?.lowercased() == "github.com",
               message.localizedCaseInsensitiveContains("Write access to repository not granted") {
                let guidance = "GitHub denied write access. Check the account in Remotes and make sure its token has Contents: Read and write for this repository."
                openPushSheet(remote: remote, branch: branch, error: guidance)
            } else if showPush {
                pushError = message
            } else {
                errorMessage = message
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
                "--no-pager",
                "diff",
                scope,
                "--unified=3",
                "--find-renames",
                "--no-color",
                "--no-ext-diff",
                "--no-textconv"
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
