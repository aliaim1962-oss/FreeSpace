/// Сколько места занимают фото и видео медиатеки, если считать по оригиналам.
struct MediaUsage: Equatable, Sendable {
    var photos: Int64 = 0
    var videos: Int64 = 0
    var total: Int64 { photos + videos }

    init(_ items: [MediaItem] = []) {
        for item in items {
            if item.kind == .video { videos += item.bytes } else { photos += item.bytes }
        }
    }

    /// Всё остальное на iPhone: iOS не говорит приложению, что это.
    /// nil: оригиналы больше занятого места, значит, часть их лежит только в iCloud.
    func rest(used: Int64) -> Int64? { total <= used ? used - total : nil }
}

enum ExtraParts {
    /// Размер каждого раздела. Снимок из нескольких разделов считается один раз, в первом из них.
    static func bytes(_ sections: [[MediaItem]]) -> [Int64] {
        var seen = Set<String>()
        return sections.map { items in
            items.reduce(0) { seen.insert($1.id).inserted ? $0 + $1.bytes : $0 }
        }
    }
}
