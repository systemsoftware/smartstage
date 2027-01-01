import SwiftUI

struct AddRemoteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusURL: Bool
    @State private var remoteName: String = "origin"
    @State private var remoteURL = ""
    @State private var account = AccountDraft()
    @State private var saving = false
    @State private var added = false
    @State private var errorMessage: String?
    @Binding private var restoreBool: Bool
    
    let repository: URL
    let existingNames: [String]
    let onAdded: () -> Void

    init(repository: URL, existingNames: [String], restoreBool: Binding<Bool>, onAdded: @escaping () -> Void,) {
        self.repository = repository
        self.existingNames = existingNames
        self.onAdded = onAdded
        _restoreBool = restoreBool
        _remoteName = State(initialValue: existingNames.contains("origin") ? "" : "origin")
    }

    private var name: String {
        remoteName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var address: String {
        remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validationError: String? {
        if !added && existingNames.contains(name) {
            return "A remote named “\(name)” already exists."
        }
        if name.hasPrefix("-") || name.contains(where: \.isWhitespace) {
            return "Use a remote name without spaces or a leading hyphen."
        }
        if !address.isEmpty {
            guard let url = URLComponents(string: address),
                  url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty,
                  !address.contains(where: \.isWhitespace) else {
                return "Enter an HTTPS repository URL."
            }
            if url.user != nil || url.password != nil {
                return "Remove credentials from the repository URL."
            }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Form {
                TextField("Name", text: $remoteName, prompt: Text("upstream"))
                    .disabled(added)
                TextField("Repository URL", text: $remoteURL, prompt: Text("https://git.example.com/team/repo.git"))
                    .focused($focusURL)
                    .disabled(added)
                if RemoteCredentialStore.account(for: address) != nil {
                    AccountFields(account: $account, address: address)
                }
            }
            .formStyle(.columns)
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .disabled(saving)
            .onChange(of: remoteName) { errorMessage = nil }
            .onChange(of: address) {
                errorMessage = nil
                account = AccountDraft(address: address)
            }

            if let message = validationError ?? account.error ?? errorMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            HStack {
                if saving { ProgressView().controlSize(.small) }
                Spacer()
                Button(added ? "Close" : "Cancel") {
                    dismiss()
                    restoreBool = true
                }
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                Button(added ? "Save Account" : "Add Remote") {
                    Task {
                    await save()
                    dismiss()
                    restoreBool = true
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(saving || name.isEmpty || address.isEmpty || validationError != nil || !account.isValid)
            }
        }
        .padding(20)
        .frame(width: 480)
        .interactiveDismissDisabled(saving)
        .onAppear { focusURL = !name.isEmpty }
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            if !added {
                try await runGitCommand(["remote", "add", "--", name, address], in: repository)
                added = true
                onAdded()
            }
            let pushURL = try await runGitCommand(["remote", "get-url", "--push", "--", name], in: repository)
            if let target = RemoteCredentialStore.account(for: pushURL) {
                try account.save(repository: repository, remote: name, address: target)
            }
            dismiss()
        } catch {
            errorMessage = added
                ? "Remote added. Couldn’t save the account. \(error.localizedDescription)"
                : error.localizedDescription
        }
    }
}

private struct AccountDraft {
    var selection: RemoteCredentialStore.Selection = .anonymous
    var names: [String] = []
    var hasPrevious = false
    var editing = false
    var accountName = ""
    var username = ""
    var token = ""
    var error: String?

    init(address: String = "", selection: RemoteCredentialStore.Selection = .anonymous) {
        self.selection = selection
        guard let target = RemoteCredentialStore.account(for: address) else { return }
        username = RemoteCredentialStore.defaultUsername(for: target)
        hasPrevious = RemoteCredentialStore.hasPrevious(for: target)
        do {
            names = try RemoteCredentialStore.names(for: target)
        } catch {
            self.error = error.localizedDescription
        }
    }

    var name: String {
        accountName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var credentials: RemoteCredentials {
        RemoteCredentials(username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                          token: token.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var isValid: Bool {
        if case .saved(let name) = selection, !names.contains(name) { return false }
        if selection == .new { return !name.isEmpty && !names.contains(name) && credentials.isValid }
        return !editing || credentials.isValid
    }

    func save(repository: URL, remote: String, address: String) throws {
        var selected = selection
        if selection == .new {
            try RemoteCredentialStore.save(credentials, name: name, address: address)
            selected = .saved(name)
        } else if case .saved(let name) = selection, editing {
            try RemoteCredentialStore.save(credentials, name: name, address: address, replacing: true)
        }
        RemoteCredentialStore.select(selected, repository: repository, remote: remote, address: address)
    }
}

private struct AccountFields: View {
    @Binding var account: AccountDraft
    let address: String

    var body: some View {
        Picker("Account", selection: $account.selection) {
            Text("Anonymous").tag(RemoteCredentialStore.Selection.anonymous)
            if account.hasPrevious {
                Text("Saved for this URL").tag(RemoteCredentialStore.Selection.previous)
            }
            ForEach(account.names, id: \.self) { name in
                Text(name).tag(RemoteCredentialStore.Selection.saved(name))
            }
            if case .saved(let name) = account.selection, !account.names.contains(name) {
                Text("\(name) (missing)").tag(account.selection)
            }
            Divider()
            Text("Add Account…").tag(RemoteCredentialStore.Selection.new)
        }
        .pickerStyle(.menu)
        .onChange(of: account.selection) {
            account.token = ""
            account.editing = false
            account.username = RemoteCredentialStore.defaultUsername(for: address)
            account.error = nil
        }
        if case .saved(let name) = account.selection, account.names.contains(name), !account.editing {
            Button("Update Credentials…") {
                do {
                    account.username = try RemoteCredentialStore.load(account.selection, address: address)?.username ?? ""
                    account.editing = true
                } catch {
                    account.error = error.localizedDescription
                }
            }
        }
        if account.selection == .new {
            TextField("Account name", text: $account.accountName, prompt: Text("Work"))
            if account.names.contains(account.name) {
                Text("Choose a different name for this server.").foregroundStyle(.red)
            }
        }
        if account.selection == .new || account.editing {
            TextField("Username", text: $account.username)
            SecureField("Token", text: $account.token, prompt: Text("Personal access token"))
            Link("Create token", destination: URL(string:"https://github.com/settings/personal-access-tokens/new?contents=write")!)
            if account.editing {
                Text("This updates every remote using this account.").font(.caption)
            }
        }
    }
}

struct RemoteCredentialSheet: View {
    let repository: URL
    let name: String
    let address: String

    @Environment(\.dismiss) private var dismiss
    @State private var account: AccountDraft
    @Binding private var restoreBool: Bool

    init(repository: URL, name: String, address: String, restoreBool: Binding<Bool>) {
        self.repository = repository
        self.name = name
        self.address = address
        let selection = RemoteCredentialStore.selection(repository: repository, remote: name, address: address)
        _account = State(initialValue: AccountDraft(address: address, selection: selection))
        _restoreBool = restoreBool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remote Account").font(.headline)
            Text(name).fontWeight(.medium)
            Text(address)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
            Form {
                AccountFields(account: $account, address: address)
            }
            .formStyle(.columns)
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            if let error = account.error { Text(error).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                    restoreBool = true
                }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    do {
                        try account.save(repository: repository, remote: name, address: address)
                        dismiss()
                        restoreBool = true
                    } catch {
                        account.error = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!account.isValid)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
