import Foundation

public struct TranscriptSegmentValue: Equatable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval
    public let text: String

    public init(start: TimeInterval, end: TimeInterval, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

public struct SummaryValue: Equatable, Sendable {
    public let keyPoints: [String]
    public let terms: [String]
    public let actionItems: [String]

    public init(keyPoints: [String] = [], terms: [String] = [], actionItems: [String] = []) {
        self.keyPoints = keyPoints
        self.terms = terms
        self.actionItems = actionItems
    }

    public var isEmpty: Bool {
        keyPoints.isEmpty && terms.isEmpty && actionItems.isEmpty
    }
}

/// Lightweight sidebar data. Grouping should never need to load a transcript.
public struct LectureEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let course: String
    public let title: String
    public let date: Date

    public init(id: UUID, course: String, title: String, date: Date) {
        self.id = id
        self.course = course
        self.title = title
        self.date = date
    }
}

public struct LectureSnapshot: Equatable, Sendable {
    public let entry: LectureEntry
    public let duration: TimeInterval
    public let segments: [TranscriptSegmentValue]
    public let summary: SummaryValue?

    public init(entry: LectureEntry, duration: TimeInterval,
                segments: [TranscriptSegmentValue], summary: SummaryValue? = nil) {
        self.entry = entry
        self.duration = duration
        self.segments = segments
        self.summary = summary
    }
}

public struct CourseGroup: Identifiable, Equatable, Sendable {
    public let name: String
    public let lectures: [LectureEntry]
    public var id: String { Self.key(for: name) }

    public static func key(for name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func grouped(_ entries: [LectureEntry]) -> [CourseGroup] {
        let groups = Dictionary(grouping: entries) { key(for: $0.course) }
        return groups.keys.sorted().map { key in
            let lectures = groups[key, default: []].sorted {
                if $0.date != $1.date { return $0.date > $1.date }
                return $0.id.uuidString < $1.id.uuidString
            }
            return CourseGroup(
                name: lectures[0].course.trimmingCharacters(in: .whitespacesAndNewlines),
                lectures: lectures
            )
        }
    }
}

public enum LectureFormat {
    public static func timestamp(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int.max) else { return "00:00" }
        let total = Int(seconds)
        let minutes = String(format: "%02d:%02d", total / 60 % 60, total % 60)
        return total < 3600 ? minutes : String(format: "%02lld:", Int64(total / 3600)) + minutes
    }

    public static func recordingName(id: UUID) -> String {
        "\(id.uuidString.lowercased()).m4a"
    }
}
