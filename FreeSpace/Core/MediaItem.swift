import Foundation

/// Описание одного фото или видео без привязки к PhotoKit.
struct MediaItem: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case photo, video }

    let id: String
    let kind: Kind
    var createdAt: Date?
    var pixelWidth = 0
    var pixelHeight = 0
    var duration: TimeInterval = 0
    /// 0 означает, что размер узнать не удалось.
    var bytes: Int64 = 0
    var isFavorite = false
    var isEdited = false
    var isRaw = false
    var isScreenshot = false
    var isScreenRecording = false
    /// false для замедленных, отредактированных и других видео, которые при сжатии теряют свои свойства.
    var canCompress = false

    var pixels: Int { pixelWidth * pixelHeight }
}

/// Снимки одного месяца, новые месяцы первыми.
struct MediaMonth: Identifiable, Equatable, Sendable {
    let start: Date?
    let items: [MediaItem]
    var id: Date { start ?? .distantPast }

    /// Порядок снимков внутри месяца сохраняется.
    static func split(_ items: [MediaItem], calendar: Calendar = .current) -> [MediaMonth] {
        Dictionary(grouping: items) { item in item.createdAt.flatMap { calendar.dateInterval(of: .month, for: $0)?.start } }
            .map { MediaMonth(start: $0.key, items: $0.value) }
            .sorted { $0.id > $1.id }
    }
}

struct MediaGroup: Identifiable, Hashable, Sendable {
    /// Первый элемент — тот, который приложение советует оставить.
    let items: [MediaItem]

    var id: String { items[0].id }
    var keeper: MediaItem { items[0] }
    var extras: [MediaItem] { Array(items.dropFirst()) }

    /// Возвращает nil, если сравнивать нечего.
    init?(_ items: [MediaItem]) {
        guard items.count > 1 else { return nil }
        self.items = items.sorted(by: MediaGroup.isBetter)
    }

    private static func isBetter(_ a: MediaItem, _ b: MediaItem) -> Bool {
        if a.isFavorite != b.isFavorite { return a.isFavorite }
        if a.isEdited != b.isEdited { return a.isEdited }
        if a.pixels != b.pixels { return a.pixels > b.pixels }
        if a.bytes != b.bytes { return a.bytes > b.bytes }
        let da = a.createdAt ?? .distantFuture, db = b.createdAt ?? .distantFuture
        if da != db { return da < db }
        return a.id < b.id
    }
}
