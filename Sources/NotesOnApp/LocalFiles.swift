import Foundation
import NotesOnCore

enum LocalFiles {
    static func directory(_ name: String) throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let folder = support.appending(path: "NotesOn-Device").appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func recording(id: UUID) throws -> URL {
        try directory("Recordings").appending(path: LectureFormat.recordingName(id: id))
    }
}

struct LectureError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
