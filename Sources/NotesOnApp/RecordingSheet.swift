#if canImport(SwiftUI) && canImport(SwiftData) && canImport(AVFoundation) && os(macOS)
import NotesOnCore
import SwiftData
import SwiftUI

@MainActor
struct RecordingSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Course.name) private var courses: [Course]
    @State private var recorder = Recorder()
    @State private var course = ""
    @State private var title = ""
    @State private var id = UUID()
    @State private var state: Phase = .setup
    @State private var error: String?
    let onSave: @MainActor (Lecture) -> Void

    private enum Phase { case setup, requesting, recording, stopped }
    private var name: String { course.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(state == .recording ? "Recording" : "New lecture").font(.title2.bold())
            if state == .setup || state == .requesting {
                HStack {
                    TextField("Course name", text: $course)
                    if !courses.isEmpty {
                        Menu("Existing course") {
                            ForEach(courses) { existing in
                                Button(existing.name) { course = existing.name }
                            }
                        }
                        .fixedSize()
                    }
                }
                TextField("Lecture title", text: $title)
                Text("Audio stays on this Mac. Get permission before recording.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    if state == .requesting { ProgressView().controlSize(.small) }
                    Button("Start recording") { state = .requesting }
                        .keyboardShortcut(.defaultAction)
                        .disabled(name.isEmpty || trimmedTitle.isEmpty)
                }
            } else {
                Text("\(name) · \(trimmedTitle)").foregroundStyle(.secondary)
                Text(LectureFormat.timestamp(recorder.elapsed))
                    .font(.system(size: 42, design: .rounded).monospacedDigit())
                if state == .recording {
                    ProgressView(value: recorder.level) { Text("Microphone level") }
                        .progressViewStyle(.linear)
                    if recorder.interrupted {
                        Text("Recording was interrupted. Stop to save the captured audio.")
                    }
                    Button {
                        _ = recorder.stop()
                        state = .stopped
                        save()
                    } label: {
                        Label("Stop and transcribe", systemImage: "stop.circle.fill")
                    }
                    .buttonStyle(.borderedProminent).tint(.red)
                } else {
                    HStack {
                        Button("Close and keep audio only") { dismiss() }
                        Spacer()
                        Button("Retry save") { save() }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
        }
        .padding(24)
        .frame(width: 440)
        .disabled(state == .requesting)
        .interactiveDismissDisabled(state != .setup)
        .task(id: state) { @MainActor in
            guard state == .requesting else { return }
            error = nil
            do {
                try await recorder.start(id: id)
                state = .recording
            } catch {
                self.error = error.localizedDescription
                state = .setup
            }
        }
        .onDisappear {
            if state == .recording { _ = recorder.stop() }
        }
    }

    private func save() {
        let existing = courses.first { CourseGroup.key(for: $0.name) == CourseGroup.key(for: name) }
        let selected = existing ?? Course(name: name)
        if existing == nil { context.insert(selected) }
        let lecture = Lecture(
            id: id, title: trimmedTitle,
            date: recorder.startedAt, duration: recorder.elapsed
        )
        context.insert(lecture)
        lecture.course = selected
        do {
            try context.save()
            dismiss()
            onSave(lecture)
        } catch {
            context.rollback()
            self.error = "Library save failed. Audio is in Recordings/\(LectureFormat.recordingName(id: id)). \(error.localizedDescription)"
        }
    }
}
#endif
