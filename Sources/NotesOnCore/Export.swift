import Foundation

public enum MarkdownExporter {
    public static func render(_ lecture: LectureSnapshot, timeZone: TimeZone = .current) -> String {
        let entry = lecture.entry
        var lines = [
            "# \(singleLine(entry.title))", "",
            "**Course:** \(singleLine(entry.course))  ",
            "**Date:** \(dateString(entry.date, timeZone: timeZone))  ",
            "**Duration:** \(LectureFormat.timestamp(lecture.duration))", "",
            "## Summary", ""
        ]
        if let summary = lecture.summary, !summary.isEmpty {
            func section(_ title: String, _ items: [String], prefix: String = "- ") {
                guard !items.isEmpty else { return }
                lines += ["### \(title)", ""] + items.map { prefix + singleLine($0) } + [""]
            }
            section("Key points", summary.keyPoints)
            section("Terms", summary.terms)
            section("Action items", summary.actionItems, prefix: "- [ ] ")
        } else {
            lines += ["_No summary available._", ""]
        }
        lines += ["## Transcript", ""]
        for segment in lecture.segments {
            lines += ["**[\(LectureFormat.timestamp(segment.start))]** \(singleLine(segment.text))", ""]
        }
        return lines.joined(separator: "\n")
    }

    private static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    fileprivate static func dateString(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

public enum ObsidianExporter {
    public static func render(_ lecture: LectureSnapshot, timeZone: TimeZone = .current) -> String {
        let entry = lecture.entry
        let tag = entry.course.lowercased().split {
            !$0.isLetter && !$0.isNumber
        }.joined(separator: "-")
        let tags = tag.isEmpty ? ["lecture"] : ["lecture", "course/\(tag)"]
        let frontMatter = [
            "---",
            "title: \(quoted(entry.title))",
            "course: \(quoted(entry.course))",
            "date: \(MarkdownExporter.dateString(entry.date, timeZone: timeZone))",
            "duration: \(quoted(LectureFormat.timestamp(lecture.duration)))",
            "tags: [\(tags.map(quoted).joined(separator: ", "))]",
            "---", "", ""
        ]
        return frontMatter.joined(separator: "\n") + MarkdownExporter.render(lecture, timeZone: timeZone)
    }

    // JSON string literals are valid YAML double-quoted scalars, including escaped newlines.
    private static func quoted(_ value: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(value) else { return "\"\"" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func sanitizedComponent(_ text: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|#[]^").union(.controlCharacters)
        let trim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        let clean = text.components(separatedBy: forbidden)
            .map { $0.trimmingCharacters(in: trim) }.filter { !$0.isEmpty }.joined(separator: "-")
        // Reserve space for the date and extension, without splitting a grapheme cluster.
        var result = ""
        for character in clean {
            guard result.utf8.count + character.utf8.count <= 200 else { break }
            result.append(character)
        }
        return result.isEmpty ? "Untitled" : result
    }

    public static func filename(for entry: LectureEntry, timeZone: TimeZone = .current) -> String {
        let date = MarkdownExporter.dateString(entry.date, timeZone: timeZone)
        return "\(date) \(sanitizedComponent(entry.title)).md"
    }

    public static func destination(
        vault: URL, subfolder: String, entry: LectureEntry, timeZone: TimeZone = .current
    ) -> URL {
        var directory = vault
        for part in subfolder.split(separator: "/") {
            directory.appendPathComponent(sanitizedComponent(String(part)), isDirectory: true)
        }
        directory.appendPathComponent(sanitizedComponent(entry.course), isDirectory: true)
        return directory.appendingPathComponent(filename(for: entry, timeZone: timeZone))
    }

    /// The caller holds security-scoped access to the selected vault during this write.
    public static func write(_ lecture: LectureSnapshot, vault: URL, subfolder: String) throws -> URL {
        guard vault.isFileURL else { throw CocoaError(.fileWriteUnsupportedScheme) }
        let destination = destination(vault: vault, subfolder: subfolder, entry: lecture.entry)
        let files = FileManager.default
        var folder = vault
        let parts = destination.deletingLastPathComponent().pathComponents.dropFirst(vault.pathComponents.count)
        for part in parts {
            folder.appendPathComponent(part, isDirectory: true)
            do {
                // Check each component without following symbolic links.
                let attributes = try files.attributesOfItem(atPath: folder.path)
                guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                    throw CocoaError(.fileWriteInvalidFileName, userInfo: [NSFilePathErrorKey: folder.path])
                }
            } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
                try files.createDirectory(at: folder, withIntermediateDirectories: false)
            }
        }
        try Data(render(lecture).utf8).write(to: destination, options: .withoutOverwriting)
        return destination
    }
}
