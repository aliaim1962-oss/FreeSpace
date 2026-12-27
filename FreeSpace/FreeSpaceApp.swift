import SwiftUI

@main
struct FreeSpaceApp: App {
    @State private var photos = PhotoCleaner()
    @State private var files = FileCleaner()
    @State private var navigator = Navigator()
    @AppStorage("didOnboard") private var didOnboard = false

    var body: some Scene {
        WindowGroup {
            TabView(selection: $navigator.tab) {
                PhotosView(cleaner: photos)
                    .tabItem { Label("Фото", systemImage: "photo.stack.fill") }.tag(AppTab.photos)
                FilesView(cleaner: files)
                    .tabItem { Label("Файлы", systemImage: "folder.fill") }.tag(AppTab.files)
                AppsView()
                    .tabItem { Label("Приложения", systemImage: "square.grid.2x2.fill") }.tag(AppTab.apps)
                TrashView(photos: photos, files: files)
                    .tabItem { Label("Корзина", systemImage: "trash.fill") }.tag(AppTab.trash)
                    .badge(photos.markedCount + files.selection.count)
            }
            .environment(navigator)
            .tint(Theme.aqua)
            .fontDesign(.rounded)
            .preferredColorScheme(.dark)
            .fullScreenCover(isPresented: Binding(get: { !didOnboard }, set: { didOnboard = !$0 })) {
                OnboardingView { didOnboard = true }
            }
        }
    }
}
