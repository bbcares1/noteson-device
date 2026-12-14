import Foundation

public struct ExtractiveSummarizer: SummaryService {
    public init() {}

    private static let stopwords: Set<String> = Set("""
        a about after again all also am an and any are as at be because been before being but by
        can could did do does doing down during each for from had has have having he her here him
        his how i if in into is it its just let like me more most my no not now of on one only or
        other our out over really right so some such than that the their them then there these they
        this those through to too up us very was we were what when where which while who why will
        with would you your today going um uh okay
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    private static let cues = [
        "homework", "due", "assignment", "assignments", "remember to", "read chapter",
        "deadline", "submit", "quiz", "exam"
    ]

    // A decoding window can end in the middle of a sentence or an action cue.
    private func passages(_ segments: [TranscriptSegmentValue]) -> [String] {
        var result: [String] = []
        var previousEnd: TimeInterval = 0
        for segment in segments {
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = text.first else { continue }
            if first.isLowercase, segment.start - previousEnd < 2,
               let previous = result.last, previous.utf8.count < 500,
               let last = previous.last, !".!?。！？".contains(last) {
                result[result.count - 1] += " " + text
            } else {
                result.append(text)
            }
            previousEnd = segment.end
        }
        return result
    }

    private func sentences(in text: String) -> [String] {
        var sentences: [String] = []
        var buffer = ""
        func flush() {
            let line = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.contains(where: { $0.isLetter || $0.isNumber }) { sentences.append(line) }
            buffer = ""
        }
        for index in text.indices {
            let character = text[index]
            buffer.append(character)
            let next = text.index(after: index)
            if character.isNewline || "!?。！？".contains(character)
                || (character == "." && (next == text.endIndex || text[next].isWhitespace)) {
                flush()
            }
        }
        flush()
        return sentences
    }

    public func summarize(_ segments: [TranscriptSegmentValue]) async throws -> SummaryValue {
        var counts: [String: Int] = [:]
        var vocabulary: [String] = []
        var candidates: [(sentence: String, terms: [String])] = []
        var actions: [String] = []
        var seen = Set<String>()
        for passage in passages(segments) {
            try Task.checkCancellation()
            for sentence in sentences(in: passage) {
                let words = sentence.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
                let terms = words.filter { !Self.stopwords.contains($0) && $0.contains(where: \.isLetter) }
                for term in terms {
                    if counts[term] == nil { vocabulary.append(term) }
                    counts[term, default: 0] += 1
                }
                let normalized = " " + words.joined(separator: " ") + " "
                guard seen.insert(normalized).inserted else { continue }
                if Self.cues.contains(where: { normalized.contains(" \($0) ") }) {
                    actions.append(sentence)
                }
                if !terms.isEmpty { candidates.append((sentence, terms)) }
            }
        }

        // Normalize for length. Stable sorting breaks ties by first occurrence.
        let scores = candidates.map { candidate in
            let sum = candidate.terms.reduce(0.0) { $0 + Double(counts[$1, default: 0]) }
            return sum / sqrt(Double(candidate.terms.count))
        }
        let selected = candidates.indices.sorted { scores[$0] > scores[$1] }.prefix(5)
        let terms = vocabulary.sorted { counts[$0, default: 0] > counts[$1, default: 0] }
        return SummaryValue(
            keyPoints: selected.sorted().map { candidates[$0].sentence },
            terms: Array(terms.prefix(10)),
            actionItems: actions
        )
    }
}
