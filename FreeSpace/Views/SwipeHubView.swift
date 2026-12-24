import SwiftUI

/// Выбор, что разбирать свайпами: всё подряд, только фото, только видео или один месяц.
struct SwipeHubView: View {
    let cleaner: PhotoCleaner
    @State private var filter = Filter.all
    @State private var deck: Deck?

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "Всё", photos = "Фото", videos = "Видео"
        var id: String { rawValue }
    }

    private struct Deck: Identifiable {
        let id = UUID()
        let items: [MediaItem]
    }

    var body: some View {
        let items = filtered
        let months = MediaMonth.split(items)
        ScrollView {
            LazyVStack(spacing: 12) {
                Picker("Что разбирать", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if items.isEmpty {
                    ContentUnavailableView("Всё разобрано", systemImage: "checkmark.seal.fill",
                                           description: Text("Новые снимки появятся здесь после следующей проверки."))
                        .padding(.top, 60)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Осталось разобрать: \(items.count)").font(.title3.bold())
                        Text("Вправо оставить, влево удалить. Можно остановиться в любой момент, решения сохранятся.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Разобрать подряд") { deck = Deck(items: items) }.buttonStyle(MainButtonStyle())
                    }
                    .panel(padding: 20)
                    Text("Или по месяцам").font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    ForEach(months) { row($0) }
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .navigationTitle("Разбор свайпами")
        .navigationBarTitleDisplayMode(.inline)
        .trashBar(cleaner)
        .fullScreenCover(item: $deck, onDismiss: cleaner.reviewIfWanted) { SwipeDeckView(cleaner: cleaner, queue: $0.items) }
    }

    private var filtered: [MediaItem] {
        switch filter {
        case .all: cleaner.library
        case .photos: cleaner.library.filter { $0.kind == .photo }
        case .videos: cleaner.library.filter { $0.kind == .video }
        }
    }

    private func row(_ month: MediaMonth) -> some View {
        Button { deck = Deck(items: month.items) } label: {
            HStack(spacing: 14) {
                Thumbnail(id: month.items[0].id)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(month.start.map { $0.formatted(.dateTime.month(.wide).year()) } ?? "Без даты").font(.headline)
                    Text(month.items.reduce(0) { $0 + $1.bytes }.asSize).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(month.items.count)").font(.title3.bold()).foregroundStyle(Theme.aqua)
            }
            .foregroundStyle(.white)
            .panel(padding: 12)
        }
        .buttonStyle(.plain)
    }
}
