import Foundation
import Testing
import NotesOnCore

private let utc = TimeZone(secondsFromGMT: 0)!
private let lecture = LectureSnapshot(
    entry: LectureEntry(id: UUID(), course: "CS 101", title: "Search", date: Date(timeIntervalSince1970: 0)),
    duration: 3670.2,
    segments: [
        .init(start: 0, end: 5, text: "First."),
        .init(start: 3601.9, end: 3610, text: "Last.")
    ],
    summary: SummaryValue(keyPoints: ["Visit nodes."], terms: ["graph"], actionItems: ["Read chapter 4."])
)

@Test func markdownFormat() {
    let result = MarkdownExporter.render(lecture, timeZone: utc)
    let expected = [
        "# Search", "", "**Course:** CS 101  ", "**Date:** 1970-01-01  ", "**Duration:** 01:01:10", "",
        "## Summary", "", "### Key points", "", "- Visit nodes.", "", "### Terms", "", "- graph", "",
        "### Action items", "", "- [ ] Read chapter 4.", "", "## Transcript", "",
        "**[00:00]** First.", "", "**[01:00:01]** Last.", ""
    ].joined(separator: "\n")
    #expect(result == expected)
}

@Test func emptySummary() {
    for summary in [nil, SummaryValue()] {
        let empty = LectureSnapshot(entry: lecture.entry, duration: 0, segments: [], summary: summary)
        let result = MarkdownExporter.render(empty)
        #expect(result.contains("## Summary\n\n_No summary available._\n\n## Transcript\n"))
        #expect(!result.contains("###"))
    }
}

@Test func frontMatter() {
    let result = ObsidianExporter.render(lecture, timeZone: utc)
    #expect(result == """
        ---
        title: "Search"
        course: "CS 101"
        date: 1970-01-01
        duration: "01:01:10"
        tags: ["lecture", "course/cs-101"]
        ---

        """ + "\n" + MarkdownExporter.render(lecture, timeZone: utc))
}

@Test func yamlEscapingAndUnicodeTag() {
    let entry = LectureEntry(id: UUID(), course: "大学 / 数学", title: "a: \"b\"\n---\\", date: Date())
    let result = ObsidianExporter.render(.init(entry: entry, duration: 3, segments: []))
    #expect(result.contains(#"title: "a: \"b\"\n---\\""#))
    #expect(result.contains(#""course/大学-数学""#))
}

@Test func sanitizedComponents() {
    #expect(ObsidianExporter.sanitizedComponent(" /A:B\\C ") == "A-B-C")
    #expect(ObsidianExporter.sanitizedComponent("..") == "Untitled")
    #expect(ObsidianExporter.sanitizedComponent("📚 中文：第一节") == "📚 中文：第一节")
    let long = String(repeating: "讲座", count: 100)
    let short = ObsidianExporter.sanitizedComponent(long)
    #expect(short.utf8.count <= 200)
    #expect(long.hasPrefix(short))
}

@Test func vaultPaths() {
    let vault = URL(fileURLWithPath: "/Vault")
    let entry = LectureEntry(id: UUID(), course: "语言/文学", title: "导论:第一课", date: lecture.entry.date)
    let nested = ObsidianExporter.destination(vault: vault, subfolder: "School/Notes", entry: entry, timeZone: utc)
    #expect(nested.path == "/Vault/School/Notes/语言-文学/1970-01-01 导论-第一课.md")
    let root = ObsidianExporter.destination(vault: vault, subfolder: "", entry: entry, timeZone: utc)
    #expect(root.path == "/Vault/语言-文学/1970-01-01 导论-第一课.md")
    let unsafe = ObsidianExporter.destination(vault: vault, subfolder: "/../../", entry: entry, timeZone: utc)
    #expect(unsafe.standardizedFileURL.path.hasPrefix("/Vault/Untitled/Untitled/"))
}

@Test func exportUsesLocalDay() {
    let west = TimeZone(secondsFromGMT: -3600)!
    #expect(ObsidianExporter.filename(for: lecture.entry, timeZone: west) == "1969-12-31 Search.md")
    #expect(ObsidianExporter.render(lecture, timeZone: west).contains("date: 1969-12-31"))
}

@Test func vaultWriteCreatesFoldersAndPreservesEdits() throws {
    let files = FileManager.default
    let vault = files.temporaryDirectory.appending(path: UUID().uuidString)
    try files.createDirectory(at: vault, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: vault) }

    let url = try ObsidianExporter.write(lecture, vault: vault, subfolder: "School/Notes")
    #expect(try String(contentsOf: url, encoding: .utf8) == ObsidianExporter.render(lecture))
    try "Personal edits".write(to: url, atomically: true, encoding: .utf8)
    #expect(throws: (any Error).self) {
        try ObsidianExporter.write(lecture, vault: vault, subfolder: "School/Notes")
    }
    #expect(try String(contentsOf: url, encoding: .utf8) == "Personal edits")
}

@Test func vaultWriteRejectsSymlinkedSubfolder() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: UUID().uuidString)
    let vault = root.appending(path: "Vault")
    try files.createDirectory(at: vault, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: root) }
    try files.createSymbolicLink(at: vault.appending(path: "Outside"), withDestinationURL: root)

    #expect(throws: CocoaError.self) {
        try ObsidianExporter.write(lecture, vault: vault, subfolder: "Outside")
    }
    #expect(!files.fileExists(atPath: root.appending(path: lecture.entry.course).path))
}
