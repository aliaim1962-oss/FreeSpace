import SwiftUI

/// Скриншоты, записи экрана и видео: автоматический отбор, разбор свайпами или выбор вручную.
struct MediaGridView: View {
    let cleaner: PhotoCleaner
    let category: PhotoCleaner.Category
    @Environment(Navigator.self) private var navigator
    @State private var isSwiping = false
    @State private var agePicked: String?

    private var items: [MediaItem] { cleaner.items[category] ?? [] }
    private var allMarked: Bool { !items.isEmpty && items.allSatisfy { cleaner.isMarked($0.id) } }

    /// Скриншоты с билетами, чеками и другим важным.
    private var important: [MediaItem] { items.filter { cleaner.note($0.id) != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if items.isEmpty {
                    ContentUnavailableView("Всё разобрано", systemImage: "checkmark.seal.fill",
                                           description: Text("Просмотренное больше не появится в списке."))
                        .padding(.top, 60)
                } else {
                    tools
                    if important.isEmpty {
                        grid(items)
                    } else {
                        Text("Похожи на важные").font(.headline)
                        grid(important)
                        let rest = items.filter { cleaner.note($0.id) == nil }
                        if !rest.isEmpty {
                            Text("Можно удалить").font(.headline)
                            grid(rest)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .screenTitle(category.title, items.isEmpty ? nil : subtitle)
        .fullScreenCover(isPresented: $isSwiping, onDismiss: { navigator.openTrashIfWanted(cleaner) }) {
            SwipeDeckView(cleaner: cleaner, queue: items.filter { !cleaner.isMarked($0.id) })
        }
        .onDisappear { agePicked = nil }
    }

    private var subtitle: String {
        let count = category == .screenshots ? Plural.ru(items.count, "снимок", "снимка", "снимков") : "\(items.count) видео"
        return "\(count), \(items.reduce(0) { $0 + $1.bytes }.asSize)"
    }

    private func grid(_ items: [MediaItem]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 8)], spacing: 8) {
            ForEach(items) { MediaTile(cleaner: cleaner, item: $0) }
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            if category == .screenshots { screenshotPicker }
            FlowLayout(spacing: 8) {
                Button { isSwiping = true } label: { Label("Свайпами", systemImage: "hand.draw") }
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
                Button { cleaner.mark(items.map(\.id), !allMarked) } label: {
                    Label(allMarked ? "Снять всё" : "Все", systemImage: allMarked ? "xmark" : "checkmark")
                }
                .buttonStyle(SoftButtonStyle(tint: .white))
            }
            if category == .videos {
                NavigationLink(value: PhotoRoute.compress) {
                    Label("Сжать вместо удаления", systemImage: "arrow.down.right.and.arrow.up.left")
                }
                .buttonStyle(SoftButtonStyle(tint: Theme.mint))
            }
            if let agePicked { Text(agePicked).font(.subheadline).foregroundStyle(Theme.soft) }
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
        } else if let picked = cleaner.picked {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.title3.bold())
                    .foregroundStyle(Theme.mint)
                    .frame(width: 46, height: 46)
                    .background(Theme.mint.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(picked)).font(.headline)
                    if let kept = ScreenshotAdvisor.summary(kept: picked.important) {
                        Text(kept).font(.callout).foregroundStyle(Theme.soft)
                    }
                    if picked.unread > 0 {
                        Text("Не удалось прочитать, не отмечены: \(picked.unread)").font(.subheadline).foregroundStyle(Theme.amber)
                    }
                }
            }
        } else {
            Text("Отметить ненужные за меня").font(.title3.bold())
            Text("Приложение прочитает скриншоты старше месяца и отметит обычные. Билеты, чеки, пароли, документы и QR-коды останутся.")
                .font(.callout).foregroundStyle(Theme.soft)
            Button { cleaner.pickScreenshots() } label: { Label("Подобрать", systemImage: "wand.and.stars") }
                .buttonStyle(MainButtonStyle())
        }
    }

    private func title(_ picked: PickResult) -> String {
        if picked == PickResult() { return "Скриншотов старше месяца нет" }
        return picked.marked == 0 ? "Ненужных не нашлось"
            : "Отмечено \(Plural.ru(picked.marked, "ненужный", "ненужных", "ненужных"))"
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
    /// Красная заливка отмеченного, только в корзине.
    var isTinted = false
    /// false: плитка занимает всё отведённое место.
    var isSquare = true
    /// Вместо обычного просмотра, например для сравнения кадров.
    var onPreview: (() -> Void)?
    @State private var isPreviewing = false

    private var isMarked: Bool { cleaner.isMarked(item.id) }

    var body: some View {
        Button(action: tap) {
            shape
                .overlay { Thumbnail(id: item.id) }
                .overlay { if isMarked, isTinted { Theme.coral.opacity(0.32) } }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(border, lineWidth: 3)
                }
                .overlay(alignment: .topTrailing) {
                    if isMarked || !isBest { Checkmark(isOn: isMarked).padding(6) }
                }
                .overlay(alignment: .topLeading) {
                    if isBest {
                        if !isMarked { badge("Останется", Theme.mint, Theme.night) }
                    } else if let note = cleaner.note(item.id) {
                        badge(note, Theme.amber, .black)
                    } else if item.isFavorite {
                        badge("♥", Theme.coral, .white)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if item.bytes > 0 { badge(item.bytes.asSize, .black.opacity(0.6), .white) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.kind == .video ? "Видео" : "Фото")
        .accessibilityValue(isMarked ? "Выбрано для удаления" : (isBest ? "Останется" : "Не выбрано"))
        .overlay(alignment: .bottomTrailing) {
            Button(action: preview) {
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

    @ViewBuilder private var shape: some View {
        if isSquare { Color.clear.aspectRatio(1, contentMode: .fit) } else { Color.clear }
    }

    private var border: Color {
        if isMarked { return Theme.coral }
        if isBest { return Theme.mint }
        return cleaner.note(item.id) == nil ? .clear : Theme.amber
    }

    /// Лучший кадр от случайного нажатия не отмечается, а открывается крупно.
    private func tap() {
        if isBest, !isMarked { return preview() }
        withAnimation(.spring(duration: 0.3)) { cleaner.toggle(item.id) }
    }

    private func preview() {
        if let onPreview { onPreview() } else { isPreviewing = true }
    }

    private func badge(_ text: String, _ color: Color, _ textColor: Color) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(textColor)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color, in: Capsule())
            .padding(6)
    }
}
