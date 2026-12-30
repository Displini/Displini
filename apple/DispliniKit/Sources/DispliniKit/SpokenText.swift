import Foundation

/// Puts together what speech recognition hears.
///
/// It sends everything so far again and again, but after a pause it can start over with only the new words.
public struct SpokenText: Equatable, Sendable {
    /// Sentences that are finished.
    private var finished: [String] = []
    private var current = ""
    private var hasEnded = false

    public init() {}

    public var text: String { (finished + [current]).filter { !$0.isEmpty }.joined(separator: " ") }

    /// `isEnd` is true for the last words before a pause.
    public mutating func hear(_ words: String, isEnd: Bool) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        // Nothing new. The end can come without any words.
        guard !words.isEmpty else {
            hasEnded = hasEnded || isEnd
            return
        }
        if hasEnded {
            // Either it goes on with everything, or it starts over with what comes next.
            if !goesOn(from: current, to: words) { finished.append(current) }
            hasEnded = false
        }
        current = words
        if isEnd { hasEnded = true }
    }

    /// The same text with the spoken words behind it.
    public func added(to before: String) -> String {
        guard !text.isEmpty else { return before }
        guard let last = before.last else { return text }
        return before + (last.isWhitespace ? "" : " ") + text
    }

    /// Punctuation and capitals can still change, so only the letters count.
    private func goesOn(from old: String, to new: String) -> Bool {
        let letters = { (text: String) in text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let start = letters(old).prefix(12)
        return !start.isEmpty && letters(new).count >= letters(old).count && letters(new).hasPrefix(start)
    }
}
