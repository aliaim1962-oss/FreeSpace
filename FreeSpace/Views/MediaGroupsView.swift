import SwiftUI

/// Группы похожих или одинаковых снимков. Решённая группа уезжает и больше не показывается.
struct MediaGroupsView: View {
    let cleaner: PhotoCleaner
    let category: PhotoCleaner.Category
    @State private var comparison: Comparison?

    private struct Comparison: Identifiable {
        let group: String, item: String
        var id: String { item }
    }

    private let rowHeight: CGFloat = 188
    private var groups: [MediaGroup] { cleaner.groups[category] ?? [] }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if groups.isEmpty {
                    ContentUnavailableView("Всё разобрано", systemImage: "checkmark.seal.fill",
                                           description: Text("Просмотренные снимки больше не появятся в списке."))
                        .padding(.top, 60)
                } else {
                    Text(category == .similar
                         ? "Лучший кадр уже выбран. Нажмите на лупу, чтобы сравнить и выбрать другой."
                         : "Файлы совпадают полностью, лишние копии уже в корзине.")
                        .font(.callout).foregroundStyle(Theme.soft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                ForEach(groups) { group in
                    card(group)
                        .transition(.asymmetric(insertion: .opacity,
                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .screenTitle(category.title, groups.isEmpty ? nil : Plural.ru(groups.count, "группа", "группы", "групп"))
        .sensoryFeedback(.impact, trigger: groups.count)
        .sheet(item: $comparison) { ShotCompareView(cleaner: cleaner, groupID: $0.group, current: $0.item) }
    }

    private func card(_ group: MediaGroup) -> some View {
        let marked = group.items.filter { cleaner.isMarked($0.id) }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                if category == .similar, let reason = group.reason {
                    Label(reason.title, systemImage: "sparkles").font(.headline).foregroundStyle(Theme.mint)
                } else {
                    Text(Plural.ru(group.items.count, "кадр", "кадра", "кадров")).font(.headline)
                }
                Spacer(minLength: 8)
                if let date = group.keeper.createdAt { Text(date.asDay).font(.subheadline).foregroundStyle(Theme.soft) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            shots(group)
            HStack(spacing: 8) {
                if marked == 0 {
                    Button("Оставить лучшее") { solve { cleaner.keepBest(group) } }
                        .buttonStyle(MainButtonStyle(height: 46))
                } else {
                    Button("Готово, отмечено \(marked)") { solve { cleaner.finish(group) } }
                        .buttonStyle(MainButtonStyle(height: 46))
                }
                Button("Оставить все") { solve { cleaner.keepAll(group) } }.buttonStyle(QuietButtonStyle())
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .panel(padding: 14)
    }

    /// Лучший кадр крупно, остальные справа по два в столбик. Если их больше двух, ряд листается.
    private func shots(_ group: MediaGroup) -> some View {
        GeometryReader { geo in
            let best = geo.size.width * 0.62
            let side = geo.size.width - best - 8 - (group.items.count > 3 ? 26 : 0)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    tile(group, group.keeper).frame(width: best, height: rowHeight)
                    ForEach(pairs(group.extras), id: \.first!.id) { pair in
                        VStack(spacing: 8) { ForEach(pair) { tile(group, $0) } }.frame(width: side, height: rowHeight)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .frame(height: rowHeight)
    }

    private func tile(_ group: MediaGroup, _ item: MediaItem) -> some View {
        MediaTile(cleaner: cleaner, item: item, isBest: item.id == group.keeper.id, isSquare: false,
                  onPreview: category == .similar ? { comparison = Comparison(group: group.id, item: item.id) } : nil)
    }

    private func pairs(_ items: [MediaItem]) -> [[MediaItem]] {
        stride(from: 0, to: items.count, by: 2).map { Array(items[$0..<min($0 + 2, items.count)]) }
    }

    private func solve(_ action: () -> Void) {
        withAnimation(.spring(duration: 0.45)) { action() }
    }
}
