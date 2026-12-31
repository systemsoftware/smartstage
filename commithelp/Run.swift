import Foundation

@discardableResult
func runTerminalCommand(_ command: String, state: State) throws -> String {
    let process = Process()
    let pipe = Pipe()
    
    process.standardOutput = pipe
    process.currentDirectoryURL = state.cwd
    process.standardError = pipe
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-c", command]
    
    try process.run()
    
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    
    return String(data: data, encoding: .utf8) ?? ""
}


@discardableResult
func runGitCommand(
    _ arguments: [String],
    state: State
) throws -> String {
    let process = Process()
    let pipe = Pipe()

    process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    process.arguments = arguments
    process.currentDirectoryURL = state.cwd
    process.standardOutput = pipe
    process.standardError = pipe

    try process.run()

    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    guard process.terminationStatus == 0 else {
        throw NSError(
            domain: "Git",
            code: Int(process.terminationStatus),
            userInfo: [
                NSLocalizedDescriptionKey:
                    String(decoding: data, as: UTF8.self)
            ]
        )
    }

    return String(decoding: data, as: UTF8.self)
}
