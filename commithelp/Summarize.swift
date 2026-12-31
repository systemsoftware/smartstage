import Foundation
import FoundationModels

func trimToFitBudget(
    _ rawInput: String,
    model: SystemLanguageModel = .default,
    session: LanguageModelSession,
    reservedForResponse: Int = 768
) async throws -> String {
    let maxContext = model.contextSize
    let usedByTranscript = try await model.tokenCount(for: session.transcript)
    let budget = maxContext - usedByTranscript - reservedForResponse

    guard budget > 0 else { return "" }

    // Fast path: input already fits
    if try await model.tokenCount(for: Prompt(rawInput)) <= budget {
        return rawInput
    }

    // Binary search on Character count (handles Latin and CJK accurately)
    let chars = Array(rawInput)
    var low = 0
    var high = chars.count
    var best = ""

    while low <= high {
        let mid = (low + high) / 2
        let candidate = String(chars[..<mid])
        let tokens = try await model.tokenCount(for: Prompt(candidate))

        if tokens <= budget {
            best = candidate
            low = mid + 1
        } else {
            high = mid - 1
        }
    }

    return best
}


func summarize(text: String, type:Int) async -> String {
    
    let session = LanguageModelSession(
        instructions: """
        You are a concise assistant. Write a \(type == 1 ? "commit message (subject)" : "commit message detailed description") for git diffs
        """
    )
    

    do {
        let trimmed = try await trimToFitBudget(text, session: session)
        let res = try await session.respond(to: trimmed)
        
        return res.content
    } catch {
        return "Failed"
    }
}
