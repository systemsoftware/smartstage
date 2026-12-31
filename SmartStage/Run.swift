import Foundation

@discardableResult
func runGitCommand(
    _ arguments: [String],
    in folder: URL,
    pushURL: String? = nil,
    remote: String? = nil
) async throws -> String {
    try await Task.detached {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer {
            if scoped { folder.stopAccessingSecurityScopedResource() }
        }

        let process = Process()
        let pipe = Pipe()

        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"

        if let remote, let pushURL, let account = RemoteCredentialStore.account(for: pushURL) {
            let choice = RemoteCredentialStore.selection(repository: folder, remote: remote, address: account)
            // Only the selected Keychain account may authorize this push.
            env["GIT_CONFIG_COUNT"] = "2"
            env["GIT_CONFIG_KEY_0"] = "credential.helper"
            env["GIT_CONFIG_VALUE_0"] = ""
            env["GIT_CONFIG_KEY_1"] = "http.\(account).extraHeader"
            env["GIT_CONFIG_VALUE_1"] = ""
            env["GIT_ASKPASS"] = "/usr/bin/false"
            if let credentials = try RemoteCredentialStore.load(choice, address: account) {
                let basic = Data("\(credentials.username):\(credentials.token)".utf8).base64EncodedString()
                env["GIT_CONFIG_COUNT"] = "3"
                env["GIT_CONFIG_KEY_2"] = "http.\(account).extraHeader"
                env["GIT_CONFIG_VALUE_2"] = "Authorization: Basic \(basic)"
            }
        }

        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = env
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard process.terminationStatus == 0 else {
            throw NSError(
                domain: "Git",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: output]
            )
        }

        return output
    }.value
}
