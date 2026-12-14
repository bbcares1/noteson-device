#if canImport(SwiftData) && canImport(WhisperKit)
import Foundation
import NotesOnCore
import Observation
import SwiftData

/// Keep model mutations on the main actor. Services only receive URLs and Sendable values.
@MainActor @Observable
final class LectureProcessor {
    private(set) var activeID: UUID?
    private(set) var progress: Double = 0
    private(set) var summarizing = false
    private(set) var failure: (id: UUID, message: String)?
    private let transcription: any TranscriptionService

    init(transcription: any TranscriptionService = WhisperKitTranscriptionService()) {
        self.transcription = transcription
    }

    func start(_ lecture: Lecture, context: ModelContext) {
        guard activeID == nil else { return }
        let id = lecture.id
        activeID = id
        failure = nil
        progress = 0
        summarizing = false
        Task { @MainActor in
            defer {
                activeID = nil
                summarizing = false
            }
            do {
                var values = lecture.snapshot.segments
                if values.isEmpty {
                    let url = try LocalFiles.recording(id: id)
                    values = try await transcription.transcribe(audioURL: url) { [self] fraction in
                        Task { @MainActor in
                            guard self.activeID == id, !self.summarizing, fraction > self.progress else { return }
                            self.progress = min(1, fraction)
                        }
                    }
                    lecture.segments = values.enumerated().map { index, segment in
                        let row = TranscriptSegment(position: index, value: segment)
                        context.insert(row)
                        return row
                    }
                    try context.save()
                }

                summarizing = true
                let result = try await localSummaryService().summarize(values)
                if let summary = lecture.summary {
                    summary.keyPoints = result.keyPoints
                    summary.terms = result.terms
                    summary.actionItems = result.actionItems
                } else {
                    let summary = Summary(result)
                    context.insert(summary)
                    lecture.summary = summary
                }
                try context.save()
            } catch {
                context.rollback()
                failure = (id, error.localizedDescription)
            }
        }
    }
}
#endif
