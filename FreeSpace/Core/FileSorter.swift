import Foundation

struct FileItem: Identifiable, Hashable, Sendable {
    let url: URL
    let bytes: Int64
    let modifiedAt: Date?

    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

struct FileGroup: Identifiable, Hashable, Sendable {
    /// Первый файл — тот, который приложение советует оставить.
    let items: [FileItem]
    var id: String { items[0].id }
    var extras: [FileItem] { Array(items.dropFirst()) }

    init?(_ items: [FileItem]) {
        guard items.count > 1 else { return nil }
        // Оставляем самый старый файл: обычно это оригинал, а не «копия (1)».
        self.items = items.sorted {
            let a = $0.modifiedAt ?? .distantFuture, b = $1.modifiedAt ?? .distantFuture
            return a != b ? a < b : ($0.id.count, $0.id) < ($1.id.count, $1.id)
        }
    }
}

/// Раскладывает файлы по категориям. Ничего не удаляет.
enum FileSorter {
    static let largeBytes: Int64 = 50_000_000
    static let archiveExtensions: Set<String> = ["zip", "rar", "7z", "tar", "gz", "ipa", "dmg", "pkg", "apk", "exe", "iso"]

    /// Убирает повторы одного и того же файла, если выбранные папки вложены друг в друга.
    /// Без этого файл мог бы оказаться «копией» самого себя.
    static func unique(_ items: [FileItem]) -> [FileItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.url.resolvingSymlinksInPath().path).inserted }
    }

    static func duplicateCandidates(_ items: [FileItem]) -> [FileItem] {
        Dictionary(grouping: items.filter { $0.bytes > 0 }, by: \.bytes)
            .values.filter { $0.count > 1 }.flatMap { $0 }
    }

    static func duplicates(_ items: [FileItem], digests: [String: String]) -> [FileGroup] {
        Dictionary(grouping: items.filter { digests[$0.id] != nil }) { digests[$0.id]! }
            .values.compactMap { FileGroup($0) }
            .sorted { ($1.items[0].bytes, $0.id) < ($0.items[0].bytes, $1.id) }
    }

    static func large(_ items: [FileItem]) -> [FileItem] {
        items.filter { $0.bytes >= largeBytes }.sorted { $0.bytes > $1.bytes }
    }

    static func archives(_ items: [FileItem]) -> [FileItem] {
        items.filter { archiveExtensions.contains($0.url.pathExtension.lowercased()) }
            .sorted { $0.bytes > $1.bytes }
    }

    static func safeSelection(_ groups: [FileGroup]) -> Set<String> {
        Set(groups.flatMap(\.extras).map(\.id))
    }

    static func fullySelected(_ groups: [FileGroup], selection: Set<String>) -> [FileGroup] {
        groups.filter { $0.items.allSatisfy { selection.contains($0.id) } }
    }
}
