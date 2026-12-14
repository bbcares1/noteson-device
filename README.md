# NotesOn-Device

NotesOn-Device is a native macOS lecture recorder for students. It records microphone audio, transcribes speech with WhisperKit, and makes study notes on your Mac. The library starts empty.

## Using the app

1. Open the course sidebar. Courses are alphabetized and each course shows the newest lecture first.
2. Click **Record** (⌘R), choose an existing course or type a new one, enter the lecture title and start recording. Get permission before recording a class.
3. Watch the microphone level and elapsed time. Click **Stop and transcribe** to save the audio and follow transcription progress.
4. Read the selected lecture’s key points, terms, action items and timestamped transcript. If the Whisper files are missing, install them and click **Retry transcription**. Use **Resume summary** after an interruption or **Re-run summary** to replace existing notes from the saved transcript. Neither action transcribes the audio again.
5. Use **Export → Save Markdown** to pick a file, or **Export → Export to Obsidian** to choose a local vault on first use. **Obsidian folder** changes the vault and subfolder. The default subfolder is `Lectures`. Leave it empty to put course folders at the vault root.
6. Use **Delete lecture** (trash icon) and confirm to remove a lecture, its recording, transcript and summary. The course remains available for future recordings. Exported files stay in place.

One lecture can be processed at a time. You can browse the library during processing. Recording, deleting and starting another job become available when processing finishes.

## Privacy and local storage

The app has no accounts, analytics, uploads, cloud sync or network client entitlement. The XcodeGen app uses App Sandbox with microphone access, user-selected read/write access and app-scoped bookmarks. SwiftData uses a local store with CloudKit disabled. The app checks for local Whisper files before loading WhisperKit with `download: false`. It provides no model downloader. The signed app’s sandbox blocks outgoing network connections. The SwiftPM executable lacks that sandbox.

The signed app stores recordings in the following folder, one UUID-named AAC `.m4a` per lecture.

```text
~/Library/Containers/com.bbcares1.noteson-device/Data/Library/Application Support/NotesOn-Device/Recordings/
```

If the library save fails after recording, use **Retry save** or **Close and keep audio only**. The latter leaves the named recording in this folder without a library entry. During deletion the app temporarily renames the audio to `<uuid>.m4a.deleting` so it can restore it if the database save fails. If the process is killed mid-delete, check for that suffix here.

The bookmark for your chosen vault stays in local app preferences. Choose a local, unsynced folder if you want exports to stay on this Mac. Other software can sync files you put in its folders. Vault export creates folders as needed, rejects symlinks in the subfolder and course path, and refuses to overwrite existing notes. Use **Save Markdown** to pick another name if a note already exists.

## Requirements

- macOS 14 or later, Xcode 16 or later (Swift 6), and XcodeGen for the sandboxed app. The package requests WhisperKit from 0.9.0 up to, but excluding, 1.0.0.
- A microphone and a local copy of the multilingual Whisper **base** model and tokenizer.
- Foundation Models summaries require a build with the macOS 26 SDK (Xcode 26 or later), macOS 26 or later, supported hardware and an available Apple Intelligence model. Older SDKs compile out that adapter. Older systems, unsupported hardware, disabled Apple Intelligence, a model still preparing or a generation failure use the extractive summarizer.

## Build and run

From the repository root on a Mac, run the following commands.

```sh
brew install xcodegen
xcodegen generate
open NotesOn-Device.xcodeproj
```

Choose the **NotesOn-Device** scheme and **My Mac**, configure local signing if needed and run. Launch once to create the sandbox container. Install the model below before transcribing. Allow microphone access when prompted.

For a package build, run `swift build` or `swift build --product NotesOnDevice` on macOS. The package executable alone lacks the app bundle's privacy description and signing entitlements. Use the XcodeGen app for microphone and sandbox testing. Installing build tools and resolving the Apple-only WhisperKit dependency for the first time require access to the packages or a prepopulated cache.

## Install Whisper once on the Mac

Run these commands manually in Terminal with the Hugging Face `hf` CLI installed. These are separate setup downloads. **The app itself must stay offline.** You can also transfer the same files from another computer. If you change the bundle identifier, adjust the container name.

```sh
models="$HOME/Library/Containers/com.bbcares1.noteson-device/Data/Library/Application Support/NotesOn-Device/Models"
mkdir -p "$models"
hf download argmaxinc/whisperkit-coreml --include 'openai_whisper-base/*' --local-dir "$models"
hf download openai/whisper-base config.json tokenizer.json tokenizer_config.json special_tokens_map.json \
  --local-dir "$models/models/openai/whisper-base"
```

Pass the top-level `Models` folder through unchanged when copying from another computer. The app passes that URL as `tokenizerFolder` and the full path to `openai_whisper-base` as `modelFolder`. It checks that each compiled directory below is nonempty and that the first three tokenizer JSON files contain nonempty objects. Keep all the downloaded files, including the model weights and the additional special-token map. A directory listing or a Git LFS pointer will not suffice.

```text
Models/
├── openai_whisper-base/
│   ├── AudioEncoder.mlmodelc/
│   ├── MelSpectrogram.mlmodelc/
│   └── TextDecoder.mlmodelc/
└── models/openai/whisper-base/
    ├── config.json
    ├── tokenizer.json
    ├── tokenizer_config.json
    └── special_tokens_map.json
```

After copying the files, open the lecture again and click **Retry transcription**. Check the resolved WhisperKit and tokenizer versions against this cache layout on the first Mac run.

## Tests

Run `swift build && swift test` with Swift 6. Linux builds only the Foundation core and tests, without resolving WhisperKit. On macOS, SwiftPM also resolves the Apple dependencies. For the generated project use Product → Test (⌘U) on the **NotesOn-Device** scheme, or run the following after project generation and package resolution.

```sh
xcodebuild test -project NotesOn-Device.xcodeproj -scheme NotesOn-Device -destination 'platform=macOS'
```

Both test targets use the same **25 Swift Testing tests**. They use in-memory fixtures, mock services and temporary directories. No recording, model or microphone is needed.

| File | Count | Coverage |
| --- | ---: | --- |
| `ExportTests.swift` | 9 | Markdown, YAML, Unicode, paths, local date, vault writes, collisions and symlinks |
| `LectureTests.swift` | 3 | Timestamps, recording names and course grouping |
| `RecordingFileTests.swift` | 4 | Deletion, missing audio, failed saves, interruption and directory protection |
| `SummaryTests.swift` | 9 | Ranking, action cues, Chinese text, empty input and service selection with fallback |

## Architecture

- **NotesOnCore** contains Foundation value types, service protocols, summary selection, extractive scoring, grouping, recording file deletion, timestamps and both text exporters.
- **NotesOnApp** bridges SwiftUI, SwiftData and AVFoundation to the core. The macOS views and AppKit file panels are isolated from the reusable logic. The package declares iOS 17 as a future platform.
- **NotesOnDevice** is the SwiftPM executable. The XcodeGen app uses the same `@main` entry point and links the local `NotesOnApp` product.

```text
Microphone → AVAudioRecorder → local .m4a + SwiftData Course / Lecture
    → TranscriptionService (WhisperKit) → ordered TranscriptSegment rows
    → SummaryServiceFactory → SummaryService → SwiftData Summary
    → LectureSnapshot → SwiftUI detail → Markdown file or Obsidian note
```

The recording, transcript and summary are saved in separate steps. SwiftData objects stay on the main actor. Services exchange URLs and plain values. The factory checks a `SummaryAvailabilityProviding` implementation before creating a Foundation Models service. The service summarizes long lectures in passages. If generation fails or returns no notes, the factory's wrapper runs the deterministic fallback on the transcript.

The fallback ranks sentences by term frequency with length normalization, restores lecture order for the top five and lists up to ten frequent terms. It scans separately for cues such as “homework”, “read chapter”, “submit” and “exam”. Stopwords and action cues are English. Unicode text is preserved, but the fallback has no language-specific word segmentation for Chinese.

## Export format

The vault path is `<vault>/<subfolder>/<Course>/<yyyy-MM-dd> <title>.md`. The date uses local time. File and folder names retain Unicode and replace path separators and reserved characters. The vault note adds YAML and tags to the same body used by plain Markdown. For example, `Lectures/CS 101/2026-09-14 Search.md` could contain

```markdown
---
title: "Search"
course: "CS 101"
date: 2026-09-14
duration: "01:01:10"
tags: ["lecture", "course/cs-101"]
---

# Search

**Course:** CS 101
**Date:** 2026-09-14
**Duration:** 01:01:10

## Summary

### Key points

- Breadth-first search visits nodes by distance.

### Terms

- graph

### Action items

- [ ] Read chapter 4.

## Transcript

**[00:00]** Breadth-first search visits nodes by distance.

**[01:00:01]** Read chapter 4.
```

## Project structure

```text
├── App/
│   ├── Info.plist
│   ├── NotesOn-Device.entitlements
│   └── NotesOnDeviceApp.swift
├── Sources/
│   ├── NotesOnApp/
│   │   ├── ExportActions.swift
│   │   ├── FoundationModelsSummaryService.swift
│   │   ├── LectureProcessor.swift
│   │   ├── LibraryView.swift
│   │   ├── LocalFiles.swift
│   │   ├── Models.swift
│   │   ├── Recorder.swift
│   │   ├── RecordingSheet.swift
│   │   └── WhisperKitTranscriptionService.swift
│   └── NotesOnCore/
│       ├── Export.swift
│       ├── ExtractiveSummarizer.swift
│       ├── Lecture.swift
│       ├── RecordingFile.swift
│       └── Services.swift
├── Tests/NotesOnCoreTests/
│   ├── ExportTests.swift
│   ├── LectureTests.swift
│   ├── RecordingFileTests.swift
│   └── SummaryTests.swift
├── .gitignore
├── LICENSE
├── Package.swift
├── project.yml
└── README.md
```

## Not verified on a real Mac

This code was written and reviewed on Linux. Swift 6.1.2 built NotesOnCore and ran its 25 tests. The Apple sources passed syntax parsing with and without Foundation Models enabled. No Apple SDK, WhisperKit checkout or XcodeGen binary was available. The app has never been compiled or run on macOS. The manual model commands, cache layout, SDK signatures and generated test scheme still need verification.

### First Mac run

- [ ] **`Package.swift` and `project.yml`** — Generate with XcodeGen. Check dependency resolution and build the package and the signed app with Xcode 16 and 26 targeting macOS 14. Run `swift test` and ⌘U and confirm 25 tests in each.
- [ ] **`App/Info.plist`** — Confirm the deployment target and microphone purpose string in the built bundle and in the permission prompt.
- [ ] **`App/NotesOn-Device.entitlements`** — Inspect the signed app for sandbox, audio input, user-selected read/write and app-scoped bookmarks. Confirm no network client entitlement.
- [ ] **`App/NotesOnDeviceApp.swift`** — Launch an empty library, relaunch with saved data and check the error view if the store cannot open.
- [ ] **`Models.swift`** — Check local SwiftData persistence, inverse relationships, segment order and one summary per lecture after re-running. Delete a lecture and verify cascades leave the course and other lectures intact.
- [ ] **`LocalFiles.swift`** — Compare the sandbox Application Support paths and UUID filenames to the instructions above.
- [ ] **`RecordingSheet.swift`** — Try a new and an existing course, blank fields, cancellation, microphone denial, Stop and failed-save recovery.
- [ ] **`Recorder.swift`** — Grant access, check meter and elapsed time during a long recording, interrupt input and confirm the resulting AAC file is playable.
- [ ] **`WhisperKitTranscriptionService.swift`** — Inspect the resolved config, callback and array-returning transcription overload. Try missing files, then install the model and tokenizer and retry offline. Verify no attempted downloads, progress over several decoding windows and accurate timestamps.
- [ ] **`LectureProcessor.swift`** — Check main-actor saves, restart between transcription and summary, re-run without loading Whisper, and verify rollback on save failure.
- [ ] **`FoundationModelsSummaryService.swift`** — Check fallback with Xcode 16 and on macOS 14. On macOS 26 with Xcode 26, test guided generation, long lectures, disabled or unready Apple Intelligence and generation failure.
- [ ] **`LibraryView.swift`** — Check course grouping, selection after Stop, progress, all three summary sections, scrolling, re-running and confirmed deletion including removal of the audio.
- [ ] **`ExportActions.swift`** — Save and cancel Markdown exports. Pick a vault, change its subfolder, relaunch, move the vault and test bookmark renewal, revoked access, Unicode names and duplicate notes.
