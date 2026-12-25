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

    private var groups: [MediaGroup] { cleaner.groups[category] ?? [] }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if groups.isEmpty {
                    ContentUnavailableView("Всё разобрано", systemImage: "checkmark.seal.fill",
                                           description: Text("Просмотренные снимки больше не появятся в списке."))
                        .padding(.top, 60)
                } else {
                    Text(category == .similar
                         ? "Лучший кадр выбран по резкости, лицам, открытым глазам и свету. Не согласны? Нажмите на лупу и выберите другой."
                         : "Файлы совпадают полностью, лишние копии уже отмечены.")
                        .font(.footnote).foregroundStyle(.secondary)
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
        .navigationTitle(groups.isEmpty ? category.title : "\(category.title): \(groups.count)")
        .navigationBarTitleDisplayMode(.inline)
        .trashBar(cleaner)
        .sensoryFeedback(.impact, trigger: groups.count)
        .sheet(item: $comparison) { ShotCompareView(cleaner: cleaner, groupID: $0.group, current: $0.item) }
    }

    private func card(_ group: MediaGroup) -> some View {
        let marked = group.items.filter { cleaner.isMarked($0.id) }.count
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let date = group.keeper.createdAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
                }
                if category == .similar, let reason = group.reason {
                    Label(reason.title, systemImage: "sparkles").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.mint)
                }
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(group.items) { item in
                        MediaTile(cleaner: cleaner, item: item, isBest: item.id == group.keeper.id,
                                  onPreview: category == .similar ? { comparison = Comparison(group: group.id, item: item.id) } : nil)
                            .frame(width: 150, height: 150)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: 150)
            HStack(spacing: 8) {
                if marked == 0 {
                    Button("Оставить лучшее") { solve { cleaner.keepBest(group) } }.buttonStyle(SoftButtonStyle())
                    Button("Оставить все") { solve { cleaner.keepAll(group) } }.buttonStyle(SoftButtonStyle(tint: Theme.mint))
                } else {
                    Button("Готово, отмечено \(marked)") { solve { cleaner.finish(group) } }
                        .buttonStyle(SoftButtonStyle(tint: Theme.coral))
                    Button("Оставить все") { solve { cleaner.keepAll(group) } }.buttonStyle(SoftButtonStyle(tint: Theme.mint))
                }
            }
        }
        .panel()
    }

    private func solve(_ action: () -> Void) {
        withAnimation(.spring(duration: 0.45)) { action() }
    }
}
