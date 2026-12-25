import Foundation

/// Описание одного фото или видео без привязки к PhotoKit.
struct MediaItem: Identifiable, Hashable, Codable, Sendable {
    enum Kind: String, Codable, Sendable { case photo, video }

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
    /// Почему советует именно его. nil, если качество кадров измерить не удалось.
    let reason: ShotQuality.Reason?
    /// Не зависит от того, какой кадр сейчас лучший.
    let id: String

    var keeper: MediaItem { items[0] }
    var extras: [MediaItem] { Array(items.dropFirst()) }

    /// Возвращает nil, если сравнивать нечего. `chosen`: кадры, которые лучшими назвал человек.
    init?(_ items: [MediaItem], quality: [String: ShotQuality] = [:], chosen: Set<String> = []) {
        guard items.count > 1 else { return nil }
        let sorted = items.sorted(by: MediaGroup.isBetter)
        let (keeper, reason) = MediaGroup.best(sorted, quality, chosen)
        self.items = [keeper] + sorted.filter { $0.id != keeper.id }
        self.reason = reason
        id = items.map(\.id).min()!
    }

    /// Выбор человека важнее оценки: сначала его лучший кадр, потом избранное и отредактированное.
    private static func best(
        _ sorted: [MediaItem], _ quality: [String: ShotQuality], _ chosen: Set<String>
    ) -> (MediaItem, ShotQuality.Reason?) {
        if let own = sorted.first(where: { chosen.contains($0.id) }) { return (own, .chosen) }
        var rivals = sorted
        for (reason, isPreferred) in [(ShotQuality.Reason.favorite, \MediaItem.isFavorite), (.edited, \.isEdited)] {
            let preferred = rivals.filter { $0[keyPath: isPreferred] }
            if preferred.count == 1 { return (preferred[0], reason) }
            if !preferred.isEmpty { rivals = preferred }
        }
        // Уменьшенная копия из мессенджера не должна победить оригинал.
        let largest = rivals.map(\.pixels).max() ?? 0
        let full = rivals.filter { $0.pixels * 10 >= largest * 6 }
        if full.count == 1 { return (full[0], .resolution) }
        rivals = full

        let shots = rivals.compactMap { quality[$0.id] }
        guard shots.count == rivals.count else { return (rivals[0], nil) }
        let parts = ShotQuality.parts(shots)
        let scores = parts.map { $0.values.reduce(0, +) }
        let top = scores.max()!
        // Среди равных решают размер кадра и файла, как и раньше.
        let winner = scores.firstIndex { $0 >= top - ShotQuality.margin }!
        let others = parts.indices.filter { $0 != winner }
        let gains = parts[winner].map { part, value in
            (part, value - others.reduce(0) { $0 + (parts[$1][part] ?? 0) } / Double(others.count))
        }
        let main = gains.max { $0.1 < $1.1 }!
        return (rivals[winner], main.1 >= ShotQuality.margin ? main.0 : .alike)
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
