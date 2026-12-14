#if os(macOS) && canImport(SwiftUI) && canImport(SwiftData)
import NotesOnApp
import SwiftData
import SwiftUI

@main
@MainActor
struct NotesOnDeviceApp: App {
    private let store = Result { try LectureStore.makeContainer() }

    var body: some Scene {
        Window("NotesOn-Device", id: "library") {
            switch store {
            case .success(let container):
                LibraryView().modelContainer(container)
            case .failure(let error):
                ContentUnavailableView("Could not open lecture library",
                                       systemImage: "exclamationmark.triangle",
                                       description: Text(error.localizedDescription))
            }
        }
        .defaultSize(width: 1000, height: 700)
    }
}
#endif
