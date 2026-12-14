import Foundation

public protocol TranscriptionService: Sendable {
    /// Report a fraction in 0...1. The callback can run on a background thread.
    func transcribe(audioURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws
        -> [TranscriptSegmentValue]
}

public protocol SummaryService: Sendable {
    func summarize(_ segments: [TranscriptSegmentValue]) async throws -> SummaryValue
}

public protocol SummaryAvailabilityProviding {
    var isAvailable: Bool { get }
}

public enum SummaryServiceFactory {
    public static func make(
        availability: any SummaryAvailabilityProviding,
        preferred: () -> any SummaryService,
        fallback: any SummaryService = ExtractiveSummarizer()
    ) -> any SummaryService {
        guard availability.isAvailable else { return fallback }
        return ResilientSummaryService(preferred: preferred(), fallback: fallback)
    }

    private struct ResilientSummaryService: SummaryService {
        let preferred: any SummaryService
        let fallback: any SummaryService

        func summarize(_ segments: [TranscriptSegmentValue]) async throws -> SummaryValue {
            do {
                let result = try await preferred.summarize(segments)
                if !result.isEmpty { return result }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Model readiness, language support and context limits can change at runtime.
            }
            try Task.checkCancellation()
            return try await fallback.summarize(segments)
        }
    }
}
