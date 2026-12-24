import SwiftUI

@main
struct FreeSpaceApp: App {
    @State private var photos = PhotoCleaner()
    @State private var files = FileCleaner()

    var body: some Scene {
        WindowGroup {
            TabView {
                PhotosView(cleaner: photos).tabItem { Label("Фото", systemImage: "photo.stack.fill") }
                FilesView(cleaner: files).tabItem { Label("Файлы", systemImage: "folder.fill") }
                AppsView().tabItem { Label("Приложения", systemImage: "square.grid.2x2.fill") }
            }
            .tint(Theme.aqua)
            .fontDesign(.rounded)
            .preferredColorScheme(.dark)
        }
    }
}
