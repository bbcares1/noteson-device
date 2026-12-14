import Foundation
import NotesOnCore
import Testing

private func withRecording(_ body: (URL) throws -> Void) throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: directory) }
    let url = directory.appending(path: LectureFormat.recordingName(id: UUID()))
    try Data([1, 2, 3]).write(to: url)
    try body(url)
}

@Test func deletionRemovesRecordingAndAllowsMissingAudio() throws {
    try withRecording { url in
        var commits = 0
        try RecordingFile.delete(at: url) { commits += 1 }
        let folder = url.deletingLastPathComponent()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        try RecordingFile.delete(at: url) { commits += 1 }
        #expect(commits == 2)
    }
}

@Test func failedStoreSaveRestoresRecording() throws {
    struct SaveFailed: Error {}
    try withRecording { url in
        #expect(throws: SaveFailed.self) {
            try RecordingFile.delete(at: url) { throw SaveFailed() }
        }
        let restored = try Data(contentsOf: url)
        #expect(restored == Data([1, 2, 3]))
    }
}

@Test func deletionRefusesDirectoryAtRecordingPath() throws {
    try withRecording { url in
        let files = FileManager.default
        try files.removeItem(at: url)
        try files.createDirectory(at: url, withIntermediateDirectories: false)
        #expect(throws: CocoaError.self) {
            try RecordingFile.delete(at: url) { Issue.record("Unexpected deletion") }
        }
        #expect(files.fileExists(atPath: url.path))
    }
}

@Test func deletionResumesAfterInterruptedRename() throws {
    try withRecording { url in
        let staged = url.appendingPathExtension("deleting")
        try FileManager.default.moveItem(at: url, to: staged)
        var committed = false
        try RecordingFile.delete(at: url) { committed = true }
        #expect(committed)
        #expect(!FileManager.default.fileExists(atPath: staged.path))
    }
}
