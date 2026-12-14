#if canImport(WhisperKit)
import Foundation
import NotesOnCore
import WhisperKit

struct WhisperKitTranscriptionService: TranscriptionService {
    func transcribe(audioURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws
        -> [TranscriptSegmentValue] {
        let root = try LocalFiles.directory("Models")
        let model = root.appending(path: "openai_whisper-base")
        let tokenizer = root.appending(path: "models/openai/whisper-base")
        let components = ["MelSpectrogram.mlmodelc", "AudioEncoder.mlmodelc", "TextDecoder.mlmodelc"]
        for name in components {
            let folder = model.appending(path: name)
            guard let contents = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
                  !contents.isEmpty else {
                throw LectureError("Missing or empty model directory at \(folder.path). Install Whisper base as described in the README, then retry.")
            }
        }
        // download: false controls the model. Also check the tokenizer cache
        // before giving WhisperKit a chance to try a missing remote tokenizer.
        for name in ["config.json", "tokenizer.json", "tokenizer_config.json"] {
            let url = tokenizer.appending(path: name)
            guard let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  !json.isEmpty else {
                throw LectureError("Missing or invalid tokenizer file at \(url.path). Install the tokenizer as described in the README, then retry.")
            }
        }

        try Task.checkCancellation()
        let config = WhisperKitConfig(
            model: "openai_whisper-base", modelFolder: model.path, tokenizerFolder: root,
            verbose: false, load: true, download: false
        )
        let kit = try await WhisperKit(config)
        // WhisperKit invokes this on its decoding threads. Capture only the
        // thread-safe Foundation progress object and the Sendable reporter.
        let decodingProgress = kit.progress
        let callback: TranscriptionCallback = { @Sendable _ in
            progress(decodingProgress.fractionCompleted)
            return !Task.isCancelled
        }
        let results: [TranscriptionResult] = try await kit.transcribe(
            audioPath: audioURL.path, decodeOptions: DecodingOptions(skipSpecialTokens: true),
            callback: callback
        )
        try Task.checkCancellation()
        let segments = results.flatMap(\.segments).compactMap { segment -> TranscriptSegmentValue? in
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return TranscriptSegmentValue(start: Double(segment.start), end: Double(segment.end), text: text)
        }
        guard !segments.isEmpty else { throw LectureError("No speech detected in the recording.") }
        progress(1)
        return segments
    }
}
#endif
