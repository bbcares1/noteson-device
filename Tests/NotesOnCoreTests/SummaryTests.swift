import Foundation
import Testing
import NotesOnCore

private struct MockTranscriptionService: TranscriptionService {
    let text: String

    func transcribe(audioURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws
        -> [TranscriptSegmentValue] {
        progress(1)
        return [.init(start: 0, end: 20, text: text)]
    }
}

private func extract(_ text: String) async throws -> SummaryValue {
    let service: any TranscriptionService = MockTranscriptionService(text: text)
    let segments = try await service.transcribe(audioURL: URL(fileURLWithPath: "/fixture.m4a")) {
        #expect($0 == 1)
    }
    return try await ExtractiveSummarizer().summarize(segments)
}

@Test func frequencyRanking() async throws {
    let text = "Rain. Graph theory. Trees. Graph nodes. Graph edges. Graph paths. Graph traversal."
    let summary = try await extract(text)
    #expect(summary.keyPoints == ["Graph theory.", "Graph nodes.", "Graph edges.", "Graph paths.", "Graph traversal."])
    #expect(summary.terms.first == "graph")
    #expect(try await extract(text) == summary)
}

@Test func stopwordsAndDuplicates() async throws {
    let result = try await extract("The cat and the dog are here. The cat and the dog are here. A dog is here.")
    #expect(result.terms == ["dog", "cat"])
    #expect(result.keyPoints.count == 2)
}

@Test func actionCues() async throws {
    let actions = [
        "Homework tonight.", "It is due Monday.", "Assignment two.", "Remember to practice.",
        "Read chapter five.", "Deadline tomorrow.", "Submit online.", "Quiz on Friday.", "Final EXAM!"
    ]
    let result = try await extract(actions.joined(separator: " ") + " For example, a duet.")
    #expect(result.actionItems == actions)
}

@Test func cueAcrossWhisperSegments() async throws {
    let result = try await ExtractiveSummarizer().summarize([
        .init(start: 0, end: 3, text: "Before our lab, remember"),
        .init(start: 3.1, end: 5, text: " to bring a notebook"),
        .init(start: 10, end: 11, text: "next topic.")
    ])
    #expect(result.actionItems == ["Before our lab, remember to bring a notebook"])
}

@Test func emptyTranscript() async throws {
    #expect(try await ExtractiveSummarizer().summarize([]) == SummaryValue())
    #expect(try await extract("   \n...") == SummaryValue())
}

@Test func chineseSentences() async throws {
    let result = try await extract("今天讨论概率。什么是随机变量？下次继续！")
    #expect(result.keyPoints == ["今天讨论概率。", "什么是随机变量？", "下次继续！"])
    #expect(!result.terms.isEmpty)
}

private struct Availability: SummaryAvailabilityProviding {
    let isAvailable: Bool
}

private struct MockSummaryService: SummaryService {
    enum Failure: Error { case unavailable }
    let result: Result<SummaryValue, Failure>
    func summarize(_ segments: [TranscriptSegmentValue]) async throws -> SummaryValue {
        try result.get()
    }
}

private let input = [TranscriptSegmentValue(start: 0, end: 3, text: "Homework today.")]
private let generated = SummaryValue(keyPoints: ["Generated point"])

@Test func availableModel() async throws {
    let service = SummaryServiceFactory.make(availability: Availability(isAvailable: true)) {
        MockSummaryService(result: .success(generated))
    }
    #expect(try await service.summarize(input) == generated)
}

@Test func unavailableModel() async throws {
    let service = SummaryServiceFactory.make(availability: Availability(isAvailable: false)) {
        Issue.record("Should not instantiate an unavailable model")
        return MockSummaryService(result: .success(generated))
    }
    let expected = try await ExtractiveSummarizer().summarize(input)
    #expect(try await service.summarize(input) == expected)
}

@Test func runtimeFailureOrEmptyResponse() async throws {
    let mocks: [MockSummaryService] = [.init(result: .failure(.unavailable)), .init(result: .success(.init()))]
    for mock in mocks {
        let service = SummaryServiceFactory.make(availability: Availability(isAvailable: true)) { mock }
        let summary = try await service.summarize(input)
        #expect(summary.actionItems == ["Homework today."])
    }
}
