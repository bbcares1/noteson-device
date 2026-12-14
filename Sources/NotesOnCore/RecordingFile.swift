import Foundation

public enum RecordingFile {
    private static func hasRecording(at url: URL) throws -> Bool {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw CocoaError(.fileWriteInvalidFileName, userInfo: [NSFilePathErrorKey: url.path])
            }
            return true
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return false
        }
    }

    /// Rename in the same directory so a failed store save can be rolled back
    /// without copying an entire lecture. A missing file needn't block deletion.
    public static func delete(at url: URL, commit: () throws -> Void) throws {
        let files = FileManager.default
        let staged = url.appendingPathExtension("deleting")
        if try hasRecording(at: url) {
            try files.moveItem(at: url, to: staged)
        } else if try !hasRecording(at: staged) {
            try commit()
            return
        }
        // A previous process may have exited between the rename and the save.
        do {
            try commit()
        } catch {
            try files.moveItem(at: staged, to: url)
            throw error
        }
        try files.removeItem(at: staged)
    }
}
