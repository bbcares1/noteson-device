#if canImport(AVFoundation)
import AVFoundation
import AudioToolbox
import Foundation
import Observation

@MainActor @Observable
final class Recorder {
    private var audio: AVAudioRecorder?
    private var monitoring: Task<Void, Never>?
    private(set) var elapsed: TimeInterval = 0
    private(set) var level: Double = 0
    private(set) var interrupted = false
    private(set) var startedAt = Date()

    func start(id: UUID) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw LectureError("Allow microphone access in System Settings → Privacy & Security → Microphone.")
        }
        try Task.checkCancellation()
        let recorder = try AVAudioRecorder(url: LocalFiles.recording(id: id), settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 96_000
        ])
        recorder.isMeteringEnabled = true
        guard recorder.prepareToRecord(), recorder.record() else {
            recorder.stop()
            _ = recorder.deleteRecording()
            throw LectureError("Could not start recording. Check the microphone and available disk space.")
        }
        audio = recorder
        startedAt = Date()
        elapsed = 0
        level = 0
        interrupted = false
        monitoring = Task { @MainActor [weak self] in
            while !Task.isCancelled, let self, let audio = self.audio {
                guard audio.isRecording else {
                    self.interrupted = true
                    self.level = 0
                    return
                }
                audio.updateMeters()
                let decibels = Double(audio.averagePower(forChannel: 0))
                self.level = min(1, max(0, (decibels + 60) / 60))
                self.elapsed = audio.currentTime
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func stop() -> TimeInterval {
        monitoring?.cancel()
        monitoring = nil
        elapsed = max(elapsed, audio?.currentTime ?? 0)
        audio?.stop()
        audio = nil
        return elapsed
    }
}
#endif
