#if canImport(SwiftData)
import Foundation
import NotesOnCore
import SwiftData

@Model
final class Course {
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \Lecture.course)
    var lectures: [Lecture] = []

    init(name: String) {
        self.name = name
    }
}

@Model
final class Lecture {
    @Attribute(.unique) var id: UUID
    var course: Course?
    var title: String
    var date: Date
    var duration: Double
    @Relationship(deleteRule: .cascade, inverse: \TranscriptSegment.lecture)
    var segments: [TranscriptSegment] = []
    @Relationship(deleteRule: .cascade, inverse: \Summary.lecture)
    var summary: Summary?

    init(id: UUID, title: String, date: Date, duration: Double) {
        self.id = id
        self.title = title
        self.date = date
        self.duration = duration
    }

    var entry: LectureEntry {
        LectureEntry(id: id, course: course?.name ?? "Unfiled", title: title, date: date)
    }

    var snapshot: LectureSnapshot {
        LectureSnapshot(
            entry: entry, duration: duration,
            segments: segments.sorted { $0.position < $1.position }.map(\.value),
            summary: summary?.value
        )
    }
}

@Model
final class TranscriptSegment {
    var position: Int
    var start: Double
    var end: Double
    var text: String
    var lecture: Lecture?

    init(position: Int, value: TranscriptSegmentValue) {
        self.position = position
        start = value.start
        end = value.end
        text = value.text
    }

    var value: TranscriptSegmentValue {
        TranscriptSegmentValue(start: start, end: end, text: text)
    }
}

@Model
final class Summary {
    var keyPoints: [String]
    var terms: [String]
    var actionItems: [String]
    var lecture: Lecture?

    init(_ value: SummaryValue) {
        keyPoints = value.keyPoints
        terms = value.terms
        actionItems = value.actionItems
    }

    var value: SummaryValue {
        SummaryValue(keyPoints: keyPoints, terms: terms, actionItems: actionItems)
    }
}

public enum LectureStore {
    @MainActor public static func makeContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(cloudKitDatabase: .none)
        return try ModelContainer(
            for: Course.self, Lecture.self, TranscriptSegment.self, Summary.self,
            configurations: configuration
        )
    }
}
#endif
