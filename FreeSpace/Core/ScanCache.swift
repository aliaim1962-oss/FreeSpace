import Foundation

/// Что уже известно о снимках. Повторная проверка заново читает только новые и изменённые.
struct ScanCache: Codable, Sendable {
    struct Entry: Codable, Sendable {
        var modifiedAt: Date
        var item: MediaItem
        var digest: String?
        /// В файле хранится как Int64: не каждый формат принимает большие числа без знака.
        private var hashBits: Int64?
        var quality: ShotQuality?

        var hash: UInt64? {
            get { hashBits.map(UInt64.init(bitPattern:)) }
            set { hashBits = newValue.map(Int64.init(bitPattern:)) }
        }

        init(modifiedAt: Date, item: MediaItem) {
            self.modifiedAt = modifiedAt
            self.item = item
        }
    }

    /// Увеличить, если изменился способ измерения: старые записи тогда не используются.
    static let currentVersion = 1
    private var version = currentVersion
    private(set) var entries: [String: Entry] = [:]

    /// Запись годится, только пока снимок не менялся.
    func entry(_ id: String, modifiedAt: Date?) -> Entry? {
        guard let entry = entries[id], let modifiedAt, entry.modifiedAt == modifiedAt else { return nil }
        return entry
    }

    mutating func put(_ item: MediaItem, modifiedAt: Date?) {
        // Неизвестный размер мог не прочитаться случайно, в следующий раз попробуем снова.
        guard let modifiedAt, item.bytes > 0 else {
            entries[item.id] = nil
            return
        }
        if entries[item.id]?.modifiedAt == modifiedAt {
            entries[item.id]?.item = item
        } else {
            entries[item.id] = Entry(modifiedAt: modifiedAt, item: item)
        }
    }

    mutating func setDigest(_ value: String, for id: String) { entries[id]?.digest = value }
    mutating func setHash(_ value: UInt64, for id: String) { entries[id]?.hash = value }
    mutating func setQuality(_ value: ShotQuality, for id: String) { entries[id]?.quality = value }

    mutating func prune(existing: Set<String>) { entries = entries.filter { existing.contains($0.key) } }

    static func load(_ url: URL) -> ScanCache {
        guard let data = try? Data(contentsOf: url),
              let cache = try? PropertyListDecoder().decode(ScanCache.self, from: data),
              cache.version == currentVersion else { return ScanCache() }
        return cache
    }

    func save(_ url: URL) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try? encoder.encode(self).write(to: url, options: .atomic)
    }
}
