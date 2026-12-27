import Foundation
import FoundationModels

/// Apple's language model, which runs on the device: free, private and offline.
@MainActor
final class OnDeviceModel {
    enum Availability {
        case ready
        case needsAppleIntelligence
        case downloading
        case unsupported
    }

    /// A `LanguageModelSession`, which older systems don't have.
    private var session: AnyObject?

    var availability: Availability {
        guard #available(iOS 26, macOS 26, *) else { return .unsupported }
        switch SystemLanguageModel.default.availability {
        case .available: return .ready
        case .unavailable(.appleIntelligenceNotEnabled): return .needsAppleIntelligence
        case .unavailable(.modelNotReady): return .downloading
        case .unavailable: return .unsupported
        }
    }

    func forget() { session = nil }

    func answer(_ question: String, situation: String) async throws -> ModelReply {
        guard #available(iOS 26, macOS 26, *) else { throw CancellationError() }
        let current = (session as? LanguageModelSession) ?? LanguageModelSession(instructions: Self.instructions)
        session = current
        do {
            let answer = try await current.respond(
                to: "\(situation)\n\nThe person says: \(question)",
                generating: GeneratedAnswer.self
            ).content
            return ModelReply(message: answer.message, items: answer.tasks.map(\.item))
        } catch {
            // The conversation may have become too long, so the next question starts a new one.
            if session === current { session = nil }
            throw error
        }
    }

    private static let instructions = """
        You are the planning assistant in Displini, a day planner.
        Answer in the language the person writes in, in at most three short, friendly sentences.
        Propose tasks only when the person wants to plan, add or break down something. Otherwise return no tasks.
        Plan only in free time after the current time. Do not repeat what is already planned.
        When you plan a reminder from the list, use its exact title.
        The app shows your proposals with an Add button, so never say that something has been added.
        You are not a doctor. For medical questions, suggest asking a professional.
        """
}

@available(iOS 26, macOS 26, *)
@Generable
private struct GeneratedAnswer {
    @Guide(description: "The answer to the person, in their language")
    var message: String
    @Guide(description: "Proposed tasks, or empty when there is nothing to plan", .maximumCount(6))
    var tasks: [GeneratedTask]
}

@available(iOS 26, macOS 26, *)
@Generable
private struct GeneratedTask {
    @Guide(description: "Short title in the person's language")
    var title: String
    @Guide(description: "One emoji that fits the task")
    var emoji: String
    @Guide(description: "Start hour, 24-hour clock", .range(0...23))
    var startHour: Int
    @Guide(description: "Start minute", .range(0...59))
    var startMinute: Int
    @Guide(description: "Length in minutes", .range(5...240))
    var durationMinutes: Int
    @Guide(description: "Steps, only when the person asks to break something down", .maximumCount(6))
    var steps: [String]

    var item: ModelReply.Item {
        ModelReply.Item(
            title: title,
            emoji: emoji.first.map(String.init) ?? "📝",
            start: startHour * 60 + startMinute,
            duration: durationMinutes,
            steps: steps
        )
    }
}
