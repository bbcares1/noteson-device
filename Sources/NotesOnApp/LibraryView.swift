#if canImport(SwiftUI) && canImport(SwiftData) && canImport(AVFoundation) && canImport(WhisperKit) && os(macOS)
import NotesOnCore
import SwiftData
import SwiftUI

@MainActor
public struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query private var lectures: [Lecture]
    @State private var selectedID: UUID?
    @State private var recording = false
    @State private var processor = LectureProcessor()
    @State private var deletionError: String?

    public init() {}

    public var body: some View {
        NavigationSplitView {
            List(selection: $selectedID) {
                ForEach(CourseGroup.grouped(lectures.map(\.entry))) { group in
                    Section(group.name) {
                        ForEach(group.lectures) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.title).lineLimit(2)
                                    Text(entry.date, format: .dateTime.month().day().year())
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if processor.activeID == entry.id {
                                    Spacer()
                                    ProgressView().controlSize(.small)
                                }
                            }
                            .tag(entry.id)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 240)
            .navigationTitle("Lectures")
        } detail: {
            if let lecture = lectures.first(where: { $0.id == selectedID }) {
                LectureDetail(lecture: lecture, processor: processor) {
                    delete(lecture)
                }
                .id(lecture.id)
            } else {
                ContentUnavailableView(
                    lectures.isEmpty ? "Record your first lecture" : "Select a lecture",
                    systemImage: "waveform",
                    description: Text("Select Record to start a new lecture on this Mac.")
                )
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .toolbar {
            Button {
                recording = true
            } label: {
                Label("Record", systemImage: "record.circle").labelStyle(.titleAndIcon)
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(processor.activeID != nil)
        }
        .sheet(isPresented: $recording) {
            RecordingSheet { lecture in
                selectedID = lecture.id
                processor.start(lecture, context: context)
            }
        }
        .alert("Lecture deletion", isPresented: Binding(
            get: { deletionError != nil }, set: { if !$0 { deletionError = nil } }
        )) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
    }

    private func delete(_ lecture: Lecture) {
        guard processor.activeID == nil else { return }
        let id = lecture.id
        var saved = false
        do {
            let url = try LocalFiles.recording(id: id)
            try RecordingFile.delete(at: url) {
                selectedID = nil
                context.delete(lecture)
                try context.save()
                saved = true
            }
        } catch {
            if saved {
                let filename = LectureFormat.recordingName(id: id) + ".deleting"
                deletionError = "Lecture deleted. Could not remove Recordings/\(filename). \(error.localizedDescription)"
            } else {
                context.rollback()
                selectedID = id
                deletionError = "Could not delete lecture. \(error.localizedDescription)"
            }
        }
    }
}

@MainActor
private struct LectureDetail: View {
    @Environment(\.modelContext) private var context
    let lecture: Lecture
    let processor: LectureProcessor
    let onDelete: @MainActor () -> Void
    @State private var confirmingDelete = false

    var body: some View {
        let snapshot = lecture.snapshot
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(snapshot.entry.title).font(.largeTitle.bold())
                HStack {
                    Text(snapshot.entry.course)
                    Text("·")
                    Text(snapshot.entry.date, style: .date)
                    Spacer()
                    Text(LectureFormat.timestamp(snapshot.duration)).monospacedDigit()
                }
                .foregroundStyle(.secondary)
                Divider()
                if processor.activeID == lecture.id {
                    ProcessingProgress(processor: processor)
                } else {
                    if let failure = processor.failure, failure.id == lecture.id {
                        Text(failure.message).foregroundStyle(.red)
                    }
                    let action = snapshot.segments.isEmpty ? "Retry transcription"
                        : (snapshot.summary == nil ? "Resume summary" : "Re-run summary")
                    Button(action) {
                        processor.start(lecture, context: context)
                    }
                    .disabled(processor.activeID != nil)
                }
                if let summary = snapshot.summary {
                    Text("Summary").font(.title2.bold())
                    notes("Key points", items: summary.keyPoints)
                    notes("Terms", items: summary.terms)
                    notes("Action items", items: summary.actionItems, symbol: "square")
                }
                if !snapshot.segments.isEmpty {
                    Divider()
                    Text("Transcript").font(.title2.bold())
                    ForEach(snapshot.segments.indices, id: \.self) { index in
                        let segment = snapshot.segments[index]
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(LectureFormat.timestamp(segment.start))
                                .monospacedDigit().foregroundStyle(.secondary)
                            Text(segment.text)
                        }
                    }
                }
            }
            .textSelection(.enabled)
            .padding(28)
        }
        .toolbar {
            ToolbarItemGroup {
                if !snapshot.segments.isEmpty {
                    ExportActions(snapshot: snapshot)
                        .disabled(processor.activeID == lecture.id)
                }
                Button(role: .destructive) {
                    confirmingDelete = true
                } label: {
                    Label("Delete lecture", systemImage: "trash")
                }
                .help("Delete lecture")
                .disabled(processor.activeID != nil)
            }
        }
        .alert("Delete lecture?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { onDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes “\(snapshot.entry.title)”, its audio, transcript and summary. Exported notes are kept.")
        }
    }

    @ViewBuilder
    private func notes(_ heading: String, items: [String], symbol: String = "circle.fill") -> some View {
        Text(heading).font(.headline)
        if items.isEmpty { Text("None found.").foregroundStyle(.secondary) }
        ForEach(items.indices, id: \.self) { index in
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: symbol).font(.caption2).foregroundStyle(.secondary)
                Text(items[index])
            }
        }
    }
}

// Keep frequent progress updates from rebuilding the entire transcript.
@MainActor
private struct ProcessingProgress: View {
    let processor: LectureProcessor

    var body: some View {
        if processor.summarizing {
            ProgressView("Summarizing on this Mac…")
        } else if processor.progress > 0 {
            ProgressView("Transcribing…", value: processor.progress)
                .progressViewStyle(.linear)
        } else {
            ProgressView("Loading Whisper and transcribing…")
        }
    }
}
#endif
