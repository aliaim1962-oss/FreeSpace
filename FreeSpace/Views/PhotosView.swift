import SwiftUI

struct PhotosView: View {
    @Bindable var cleaner: PhotoCleaner
    @State private var isReviewing = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                StorageSection()
                switch cleaner.state {
                case .idle: intro
                case .denied: denied
                case .scanning(let step, let fraction): scanning(step, fraction)
                case .ready: results
                }
            }
            .navigationTitle("Фото и видео")
            .safeAreaInset(edge: .bottom) {
                SelectionBar(count: cleaner.selection.count, bytes: cleaner.selectedBytes) { isReviewing = true }
            }
        }
        .sheet(isPresented: $isReviewing) { MediaReviewView(cleaner: cleaner) }
        .resultAlert(Binding(
            get: { isReviewing ? nil : cleaner.message },
            set: { cleaner.message = $0 }
        ))
    }

    private var intro: some View {
        Section {
            Text("Приложение найдёт копии, похожие снимки, скриншоты, записи экрана и большие видео. Удаляется только то, что вы подтвердите.")
            Button("Проверить медиатеку") { Task { await cleaner.scan() } }
        } footer: {
            Text("Проверка идёт на iPhone. Снимки никуда не отправляются.")
        }
    }

    private var denied: some View {
        Section {
            Text("Нет доступа к фото. Откройте настройки и разрешите полный доступ.")
            settingsButton
            Button("Проверить снова") { Task { await cleaner.scan() } }
        }
    }

    private func scanning(_ step: String, _ fraction: Double) -> some View {
        Section {
            VStack(alignment: .leading) {
                Text(step).monospacedDigit()
                ProgressView(value: fraction)
            }
            Button("Остановить", role: .cancel) { cleaner.cancelScan() }
        }
    }

    @ViewBuilder private var results: some View {
        if cleaner.isLimited {
            Section {
                Text("Вы открыли доступ только к части снимков, остальные не проверены.")
                settingsButton
            }
        }
        Section {
            groupLink("Точные копии", "square.on.square", cleaner.duplicates,
                      hint: "Файлы совпадают полностью. Лишние копии уже отмечены.")
            groupLink("Похожие снимки", "photo.stack", cleaner.similar,
                      hint: "Снято в течение минуты и выглядит почти одинаково. Проверьте каждую группу.")
            gridLink("Скриншоты", "camera.viewfinder", cleaner.screenshots)
            gridLink("Записи экрана", "record.circle", cleaner.screenRecordings)
            gridLink("Видео больше 100 МБ", "video", cleaner.largeVideos)
        } header: {
            Text("Проверено: \(cleaner.itemCount)")
        } footer: {
            Text("Если фото хранятся в iCloud с оптимизацией, на iPhone освободится меньше, чем показано.")
        }
        Section {
            Button("Проверить заново") { Task { await cleaner.scan() } }
        }
    }

    private var settingsButton: some View {
        Button("Открыть настройки") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }

    private func groupLink(_ title: String, _ icon: String, _ groups: [MediaGroup], hint: String) -> some View {
        let extras = groups.flatMap(\.extras)
        return NavigationLink {
            MediaGroupsView(cleaner: cleaner, title: title, hint: hint, groups: groups)
        } label: {
            CategoryRow(title: title, icon: icon, count: extras.count, bytes: extras.reduce(0) { $0 + $1.bytes })
        }
        .disabled(groups.isEmpty)
    }

    private func gridLink(_ title: String, _ icon: String, _ items: [MediaItem]) -> some View {
        NavigationLink {
            MediaGridView(cleaner: cleaner, title: title, items: items)
        } label: {
            CategoryRow(title: title, icon: icon, count: items.count, bytes: items.reduce(0) { $0 + $1.bytes })
        }
        .disabled(items.isEmpty)
    }
}
