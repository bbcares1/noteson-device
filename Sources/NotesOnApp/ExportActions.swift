#if canImport(SwiftUI) && canImport(AppKit) && os(macOS)
import AppKit
import NotesOnCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ExportActions: View {
    let snapshot: LectureSnapshot
    @AppStorage("vaultBookmark") private var bookmark = Data()
    @AppStorage("vaultSubfolder") private var subfolder = "Lectures"
    @State private var editingVault = false
    @State private var notice: String?

    var body: some View {
        Menu {
            Button("Save Markdown…") { saveMarkdown() }
            Button("Export to Obsidian") { exportToVault() }
            Button("Obsidian folder…") { editingVault = true }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .sheet(isPresented: $editingVault) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Obsidian export").font(.title2.bold())
                Text("Choose a local vault. Files go into a course folder under the subfolder below.")
                TextField("Subfolder (optional)", text: $subfolder)
                HStack {
                    Button("Choose vault…") {
                        do {
                            if try chooseVault() != nil { editingVault = false }
                        } catch {
                            editingVault = false
                            notice = error.localizedDescription
                        }
                    }
                    Spacer()
                    Button("Done") { editingVault = false }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(24).frame(width: 420)
        }
        .alert("Export", isPresented: Binding(
            get: { notice != nil }, set: { if !$0 { notice = nil } }
        )) {
            Button("OK") { notice = nil }
        } message: {
            Text(notice ?? "")
        }
    }

    private func saveMarkdown() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ObsidianExporter.filename(for: snapshot.entry)
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try MarkdownExporter.render(snapshot).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            notice = error.localizedDescription
        }
    }

    private func chooseVault() throws -> Data? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use vault"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        // A panel selection may already have an implicit sandbox grant.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        bookmark = data
        return data
    }

    private func exportToVault() {
        do {
            let data: Data
            if bookmark.isEmpty {
                guard let selection = try chooseVault() else { return }
                data = selection
            } else {
                data = bookmark
            }
            var stale = false
            let vault: URL
            do {
                vault = try URL(resolvingBookmarkData: data,
                                options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                relativeTo: nil, bookmarkDataIsStale: &stale)
            } catch {
                throw LectureError("Choose the vault again from Obsidian folder. \(error.localizedDescription)")
            }
            guard vault.startAccessingSecurityScopedResource() else {
                throw LectureError("Access denied. Choose the vault again from Obsidian folder.")
            }
            defer { vault.stopAccessingSecurityScopedResource() }
            if stale {
                bookmark = try vault.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            }

            let destination = try ObsidianExporter.write(snapshot, vault: vault, subfolder: subfolder)
            notice = "Saved \(destination.path)"
        } catch {
            notice = error.localizedDescription
        }
    }
}
#endif
