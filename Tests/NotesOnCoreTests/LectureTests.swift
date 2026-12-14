import Foundation
import Testing
import NotesOnCore

@Test func timestamps() {
    let cases: [(Double, String)] = [
        (0, "00:00"), (59.9, "00:59"), (60, "01:00"), (3599.99, "59:59"),
        (3600, "01:00:00"), (7323.7, "02:02:03"), (360000, "100:00:00"),
        (-1, "00:00"), (.nan, "00:00"), (.infinity, "00:00")
    ]
    for (seconds, expected) in cases {
        #expect(LectureFormat.timestamp(seconds) == expected)
    }
}

@Test func recordingNames() {
    let id = UUID()
    #expect(LectureFormat.recordingName(id: id) == id.uuidString.lowercased() + ".m4a")
    #expect(LectureFormat.recordingName(id: id) != LectureFormat.recordingName(id: UUID()))
}

@Test func groupingAndSorting() {
    func entry(_ name: String, _ day: Double) -> LectureEntry {
        LectureEntry(id: UUID(), course: name, title: "Lecture", date: Date(timeIntervalSince1970: day * 86400))
    }
    let first = entry(" math ", 1)
    let latest = entry("Math", 2)
    let art = entry("Art", 3)
    let groups = CourseGroup.grouped([first, art, latest])
    #expect(groups.map(\.name) == ["Art", "Math"])
    #expect(groups.last?.lectures == [latest, first])
    #expect(CourseGroup.grouped([]).isEmpty)
    let tie = entry("Math", 2)
    #expect(CourseGroup.grouped([latest, tie]) == CourseGroup.grouped([tie, latest]))
}
