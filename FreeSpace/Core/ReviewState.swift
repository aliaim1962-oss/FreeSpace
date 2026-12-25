import Foundation

/// Решения человека. Хранятся на iPhone и переживают повторную проверку и перезапуск.
struct ReviewState: Codable, Equatable, Sendable {
    /// Отмечено для удаления.
    var marked: Set<String> = []
    /// Уже просмотрено: такие снимки больше не предлагаются.
    var decided: Set<String> = []
    /// Что нашлось на скриншоте. Пустая строка: ничего важного.
    var notes: [String: String] = [:]
    /// Видео, которые человек решил не сжимать.
    var keptOriginals: Set<String> = []
    /// Кадры, которые человек сам назвал лучшими среди похожих.
    var chosen: Set<String> = []

    init() {}

    /// Файл прошлой версии может не содержать новых полей, терять из-за этого решения нельзя.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        marked = try box.decodeIfPresent(Set<String>.self, forKey: .marked) ?? []
        decided = try box.decodeIfPresent(Set<String>.self, forKey: .decided) ?? []
        notes = try box.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
        keptOriginals = try box.decodeIfPresent(Set<String>.self, forKey: .keptOriginals) ?? []
        chosen = try box.decodeIfPresent(Set<String>.self, forKey: .chosen) ?? []
    }

    /// Группа ждёт решения, пока в ней есть хотя бы один непросмотренный снимок.
    func pending(_ groups: [MediaGroup]) -> [MediaGroup] {
        groups.filter { !$0.items.allSatisfy { decided.contains($0.id) } }
    }

    func pending(_ items: [MediaItem]) -> [MediaItem] {
        items.filter { !decided.contains($0.id) }
    }

    mutating func decide(_ id: String, delete: Bool) {
        decided.insert(id)
        if delete { marked.insert(id) } else { marked.remove(id) }
    }

    mutating func undo(_ id: String) {
        decided.remove(id)
        marked.remove(id)
    }

    /// Человек выбрал другой лучший кадр. В группе он один и удаляться не должен.
    mutating func choose(_ id: String, in group: MediaGroup) {
        chosen.subtract(group.items.map(\.id))
        chosen.insert(id)
        marked.remove(id)
    }

    mutating func finish(_ group: MediaGroup) { decided.formUnion(group.items.map(\.id)) }

    /// Убирает записи о снимках, которых больше нет.
    mutating func prune(existing: Set<String>) {
        marked.formIntersection(existing)
        decided.formIntersection(existing)
        keptOriginals.formIntersection(existing)
        chosen.formIntersection(existing)
        notes = notes.filter { existing.contains($0.key) }
    }

    static func load(_ url: URL) -> ReviewState {
        guard let data = try? Data(contentsOf: url) else { return ReviewState() }
        return (try? JSONDecoder().decode(ReviewState.self, from: data)) ?? ReviewState()
    }

    func save(_ url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
