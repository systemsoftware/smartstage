import Foundation

struct GitFileEntry: Identifiable {
    var id: String { path }
    let staged: Status
    let worktree: Status
    let path: String
    let originalPath: String?
    let porcelainCode: String

    var isStaged: Bool {
        staged != .unmodified && staged != .untracked && staged != .ignored
    }

    var displayStatus: Status {
        worktree != .unmodified ? worktree : staged
    }
}

extension Status {
    init?(porcelainCode: Character) {
        switch porcelainCode {
        case "M": self = .modified
        case "?": self = .untracked
        case "D": self = .deleted
        case "A": self = .added
        case "R": self = .renamed
        case "C": self = .copied
        case ".", " ": self = .unmodified
        case "!": self = .ignored
        case "U": self = .unmerged
        default: return nil
        }
    }
}

func parsePorcelainV2Z(_ output: String) -> [GitFileEntry] {
    let tokens = output.split(separator: "\0", omittingEmptySubsequences: true)
    var entries: [GitFileEntry] = []
    var i = 0

    while i < tokens.count {
        let token = tokens[i]
        i += 1

        guard let kind = token.first else { continue }

        switch kind {
        case "1":
            // 1 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <path>
            let parts = token.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: false)
            guard parts.count == 9 else { continue }
            entries.append(makeEntry(xy: parts[1], path: String(parts[8]), originalPath: nil))

        case "2":
            // 2 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <X><score> <path>\0<origPath>\0
            let parts = token.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: false)
            guard parts.count == 10 else { continue }
            let origPath = i < tokens.count ? String(tokens[i]) : nil
            i += 1
            entries.append(makeEntry(xy: parts[1], path: String(parts[9]), originalPath: origPath))

        case "u":
            // u <XY> <sub> <m1> <m2> <m3> <mW> <h1> <h2> <h3> <path>
            let parts = token.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: false)
            guard parts.count == 11 else { continue }
            entries.append(makeEntry(xy: parts[1], path: String(parts[10]), originalPath: nil))

        case "?":
            // ? <path>
            let path = String(token.dropFirst(2))
            entries.append(GitFileEntry(staged: .untracked, worktree: .untracked, path: path, originalPath: nil, porcelainCode: String(token)))

        case "!":
            // ! <path>
            let path = String(token.dropFirst(2))
            entries.append(GitFileEntry(staged: .ignored, worktree: .ignored, path: path, originalPath: nil, porcelainCode: String(token)))

        case "#":
            // Optional header lines (when --branch or --show-stash is passed)
            continue

        default:
            continue
        }
    }

    return entries
}

private func makeEntry(xy: Substring, path: String, originalPath: String?) -> GitFileEntry {
    let chars = Array(xy)
    let x = chars.count > 0 ? Status(porcelainCode: chars[0]) ?? .unmodified : .unmodified
    let y = chars.count > 1 ? Status(porcelainCode: chars[1]) ?? .unmodified : .unmodified
    return GitFileEntry(staged: x, worktree: y, path: path, originalPath: originalPath, porcelainCode: String(xy))
}
