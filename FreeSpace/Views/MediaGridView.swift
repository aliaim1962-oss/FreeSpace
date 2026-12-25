import SwiftUI

/// Скриншоты, записи экрана и видео: автоматический отбор, разбор свайпами или выбор вручную.
struct MediaGridView: View {
    let cleaner: PhotoCleaner
    let category: PhotoCleaner.Category
    @State private var isSwiping = false
    @State private var agePicked: String?

    private var items: [MediaItem] { cleaner.items[category] ?? [] }
    private var allMarked: Bool { !items.isEmpty && items.allSatisfy { cleaner.isMarked($0.id) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if items.isEmpty {
                    ContentUnavailableView("Всё разобрано", systemImage: "checkmark.seal.fill",
                                           description: Text("Просмотренное больше не появится в списке."))
                        .padding(.top, 60)
                } else {
                    tools
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
                        ForEach(items) { MediaTile(cleaner: cleaner, item: $0) }
                    }
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                Button(allMarked ? "Снять всё" : "Выбрать всё") { cleaner.mark(items.map(\.id), !allMarked) }
            }
        }
        .trashBar(cleaner)
        .fullScreenCover(isPresented: $isSwiping, onDismiss: cleaner.reviewIfWanted) {
            SwipeDeckView(cleaner: cleaner, queue: items.filter { !cleaner.isMarked($0.id) })
        }
        .onDisappear { agePicked = nil }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            if category == .screenshots { screenshotPicker }
            HStack(spacing: 8) {
                Button { isSwiping = true } label: { Label("Разобрать свайпами", systemImage: "hand.draw.fill") }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(allMarked)
                Menu {
                    older("Старше месяца", 1)
                    older("Старше полугода", 6)
                    older("Старше года", 12)
                } label: {
                    Label("По дате", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.amber)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.amber.opacity(0.15), in: Capsule())
                }
            }
            if category == .videos {
                NavigationLink { CompressListView(cleaner: cleaner) } label: {
                    Label("Сжать вместо удаления", systemImage: "arrow.down.right.and.arrow.up.left")
                }
                .buttonStyle(SoftButtonStyle(tint: Theme.mint))
            }
            if let agePicked { Text(agePicked).font(.footnote).foregroundStyle(.secondary) }
        }
        .panel()
    }

    @ViewBuilder private var screenshotPicker: some View {
        if let progress = cleaner.pickProgress {
            VStack(alignment: .leading, spacing: 8) {
                Text("Читаю скриншоты: \(Int(progress * 100))%").monospacedDigit()
                ProgressView(value: progress).tint(Theme.aqua)
                Button("Остановить") { cleaner.cancelPick() }.buttonStyle(SoftButtonStyle())
            }
        } else {
            Text("Отметить ненужные за меня").font(.title3.bold())
            Text("Приложение прочитает скриншоты старше месяца и отметит обычные. Билеты, чеки, пароли, документы и QR-коды останутся.")
                .font(.footnote).foregroundStyle(.secondary)
            Button { cleaner.pickScreenshots() } label: { Label("Подобрать", systemImage: "wand.and.stars") }
                .buttonStyle(MainButtonStyle())
            if let text = cleaner.pickMessage { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.mint) }
        }
    }

    private func older(_ title: String, _ months: Int) -> some View {
        Button(title) {
            let count = cleaner.markOlder(than: months, in: category)
            agePicked = count == 0 ? "\(title): ничего не нашлось." : "\(title): отмечено \(count). Избранное не отмечается."
        }
    }
}

/// Нажатие отмечает снимок, лупа открывает его целиком.
struct MediaTile: View {
    let cleaner: PhotoCleaner
    let item: MediaItem
    var isBest = false
    /// Вместо обычного просмотра, например для сравнения кадров.
    var onPreview: (() -> Void)?
    @State private var isPreviewing = false

    private var isMarked: Bool { cleaner.isMarked(item.id) }

    var body: some View {
        Button { withAnimation(.spring(duration: 0.3)) { cleaner.toggle(item.id) } } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { Thumbnail(id: item.id) }
                .overlay { if isMarked { Theme.coral.opacity(0.3) } }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isMarked ? Theme.coral : (isBest ? Theme.mint : .clear), lineWidth: 2.5)
                }
                .overlay(alignment: .topTrailing) { Checkmark(isOn: isMarked).padding(6) }
                .overlay(alignment: .topLeading) {
                    if isBest {
                        badge("Лучшее", Theme.mint, .black)
                    } else if let note = cleaner.note(item.id) {
                        badge(note, Theme.amber, .black)
                    } else if item.isFavorite {
                        badge("♥", Theme.coral, .white)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if item.bytes > 0 { badge(item.bytes.asSize, .black.opacity(0.6), .white) }
                }
                .scaleEffect(isMarked ? 0.94 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.kind == .video ? "Видео" : "Фото")
        .accessibilityValue(isMarked ? "Выбрано для удаления" : "Не выбрано")
        .overlay(alignment: .bottomTrailing) {
            Button { if let onPreview { onPreview() } else { isPreviewing = true } } label: {
                Image(systemName: item.kind == .video ? "play.fill" : "magnifyingglass")
                    .font(.footnote.bold())
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.6), in: Circle())
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Посмотреть")
        }
        .sheet(isPresented: $isPreviewing) { MediaPreview(item: item) }
    }

    private func badge(_ text: String, _ color: Color, _ textColor: Color) -> some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(textColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(color, in: Capsule())
            .padding(6)
    }
}
