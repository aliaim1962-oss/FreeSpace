import Foundation

/// Раскладывает медиатеку по категориям. Ничего не удаляет.
enum MediaSorter {
    static let largeVideoBytes: Int64 = 100_000_000
    static let similarWindow: TimeInterval = 60
    static let similarDistance = 8

    /// Кандидаты в точные копии: совпали тип, размер кадра и размер файла.
    /// Окончательно копии подтверждает контрольная сумма.
    static func duplicateCandidates(_ items: [MediaItem]) -> [[MediaItem]] {
        struct Key: Hashable { let kind: MediaItem.Kind; let w: Int; let h: Int; let bytes: Int64 }
        let known = items.filter { $0.bytes > 0 }
        return Dictionary(grouping: known) {
            Key(kind: $0.kind, w: $0.pixelWidth, h: $0.pixelHeight, bytes: $0.bytes)
        }
        .values.filter { $0.count > 1 }
    }

    static func duplicates(_ items: [MediaItem], digests: [String: String]) -> [MediaGroup] {
        let known = items.filter { digests[$0.id] != nil }
        return Dictionary(grouping: known) { digests[$0.id]! }
            .values.compactMap { MediaGroup($0) }
            .sorted(by: biggestFirst)
    }

    /// Фото, у которых есть сосед по времени. Только для них нужно считать отпечаток.
    static func similarCandidates(_ items: [MediaItem]) -> [MediaItem] {
        let photos = datedPhotos(items)
        return photos.indices.filter { i in
            let date = photos[i].createdAt!
            let nearPrev = i > 0 && date.timeIntervalSince(photos[i - 1].createdAt!) <= similarWindow
            let nearNext = i + 1 < photos.count
                && photos[i + 1].createdAt!.timeIntervalSince(date) <= similarWindow
            return nearPrev || nearNext
        }
        .map { photos[$0] }
    }

    /// Каждое фото сравнивается с первым фото группы, поэтому группа не «расползается».
    /// `excluding`: лишние точные копии, их уже показывает другой раздел.
    static func similar(
        _ items: [MediaItem], hashes: [String: UInt64], excluding: Set<String> = [],
        quality: [String: ShotQuality] = [:], chosen: Set<String> = []
    ) -> [MediaGroup] {
        var closed: [[MediaItem]] = []
        var open: [[MediaItem]] = []
        for photo in datedPhotos(items) {
            guard !excluding.contains(photo.id), let hash = hashes[photo.id] else { continue }
            let date = photo.createdAt!
            closed += open.filter { date.timeIntervalSince($0[0].createdAt!) > similarWindow }
            open.removeAll { date.timeIntervalSince($0[0].createdAt!) > similarWindow }
            if let i = open.firstIndex(where: {
                PerceptualHash.distance(hashes[$0[0].id]!, hash) <= similarDistance
            }) {
                open[i].append(photo)
            } else {
                open.append([photo])
            }
        }
        return (closed + open).compactMap { MediaGroup($0, quality: quality, chosen: chosen) }.sorted(by: biggestFirst)
    }

    static func screenshots(_ items: [MediaItem]) -> [MediaItem] {
        items.filter { $0.isScreenshot }
            .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    static func screenRecordings(_ items: [MediaItem]) -> [MediaItem] {
        items.filter { $0.isScreenRecording }.sorted { $0.bytes > $1.bytes }
    }

    static func largeVideos(_ items: [MediaItem]) -> [MediaItem] {
        items.filter { $0.kind == .video && $0.bytes >= largeVideoBytes }.sorted { $0.bytes > $1.bytes }
    }

    /// Что отметить заранее: только лишние точные копии.
    /// Избранное, изменённые фото и RAW человек отмечает сам.
    static func safeSelection(_ groups: [MediaGroup]) -> Set<String> {
        Set(groups.flatMap(\.extras).filter { !$0.isFavorite && !$0.isEdited && !$0.isRaw }.map(\.id))
    }

    /// Группы, в которых отмечено всё и не останется ни одного снимка.
    static func fullySelected(_ groups: [MediaGroup], selection: Set<String>) -> [MediaGroup] {
        groups.filter { $0.items.allSatisfy { selection.contains($0.id) } }
    }

    private static func datedPhotos(_ items: [MediaItem]) -> [MediaItem] {
        items.filter { $0.kind == .photo && !$0.isScreenshot && $0.createdAt != nil }
            .sorted { ($0.createdAt!, $0.id) < ($1.createdAt!, $1.id) }
    }

    private static func biggestFirst(_ a: MediaGroup, _ b: MediaGroup) -> Bool {
        let sa = a.extras.reduce(0) { $0 + $1.bytes }, sb = b.extras.reduce(0) { $0 + $1.bytes }
        return sa != sb ? sa > sb : a.id < b.id
    }
}
