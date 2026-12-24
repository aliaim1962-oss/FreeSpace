import SwiftUI

private let columns = [GridItem(.adaptive(minimum: 105), spacing: 4)]

struct MediaGroupsView: View {
    let cleaner: PhotoCleaner
    let title: String
    let hint: String
    let groups: [MediaGroup]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                Text(hint).font(.footnote).foregroundStyle(.secondary)
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if let date = group.keeper.createdAt {
                                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                            }
                            Spacer()
                            Button("Оставить лучшее") {
                                cleaner.selection.formUnion(group.extras.map(\.id))
                                cleaner.selection.remove(group.keeper.id)
                            }
                            .font(.subheadline)
                        }
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(group.items) { item in
                                MediaTile(cleaner: cleaner, item: item, isBest: item.id == group.keeper.id)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MediaGridView: View {
    let cleaner: PhotoCleaner
    let title: String
    let items: [MediaItem]

    private var allSelected: Bool { items.allSatisfy { cleaner.selection.contains($0.id) } }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(items) { MediaTile(cleaner: cleaner, item: $0) }
            }
            .padding(4)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button(allSelected ? "Снять всё" : "Выбрать всё") {
                let ids = items.map(\.id)
                if allSelected { cleaner.selection.subtract(ids) } else { cleaner.selection.formUnion(ids) }
            }
        }
    }
}

/// Нажатие отмечает снимок, лупа открывает его целиком.
struct MediaTile: View {
    let cleaner: PhotoCleaner
    let item: MediaItem
    var isBest = false
    @State private var isPreviewing = false

    private var isSelected: Bool { cleaner.selection.contains(item.id) }

    var body: some View {
        Button { cleaner.toggle(item.id) } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { Thumbnail(id: item.id) }
                .clipped()
                .overlay { if isSelected { Color.red.opacity(0.25) } }
                .overlay(alignment: .topTrailing) { Checkmark(isOn: isSelected).padding(5) }
                .overlay(alignment: .topLeading) {
                    if isBest { badge("Лучшее", .green) } else if item.isFavorite { badge("♥", .pink) }
                }
                .overlay(alignment: .bottomLeading) {
                    if item.bytes > 0 { badge(item.bytes.asSize, .black.opacity(0.6)) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.kind == .video ? "Видео" : "Фото")
        .accessibilityValue(isSelected ? "Выбрано для удаления" : "Не выбрано")
        .overlay(alignment: .bottomTrailing) {
            Button { isPreviewing = true } label: {
                Image(systemName: item.kind == .video ? "play.fill" : "magnifyingglass")
                    .font(.footnote.bold())
                    .foregroundStyle(.white)
                    .padding(7)
                    .background(.black.opacity(0.6), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(4)
            .accessibilityLabel("Посмотреть")
        }
        .sheet(isPresented: $isPreviewing) { MediaPreview(item: item) }
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(color, in: Capsule())
            .padding(4)
    }
}
