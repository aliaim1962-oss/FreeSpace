import Foundation

/// Решения человека. Хранятся на iPhone и переживают повторную проверку и перезапуск.
struct ReviewState: Codable, Equatable, Sendable {
    /// Отмечено для удаления.
    var marked: Set<String> = []
    /// Уже просмотрено: такие снимки больше не предлагаются.
    var decided: Set<String> = []
    /// Что нашлось на скриншоте. Пустая строка: ничего важного.
    var notes: [String: String] = [:]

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

    mutating func finish(_ group: MediaGroup) { decided.formUnion(group.items.map(\.id)) }

    /// Убирает записи о снимках, которых больше нет.
    mutating func prune(existing: Set<String>) {
        marked.formIntersection(existing)
        decided.formIntersection(existing)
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
