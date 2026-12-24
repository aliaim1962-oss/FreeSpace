import Foundation

struct DeviceStorage {
    let total: Int64
    let free: Int64
    var used: Int64 { total - free }

    static func current() -> DeviceStorage? {
        // Только в ветке demo: симулятор показывает диск Mac, поэтому подставлен iPhone на 256 ГБ.
        if true { return DeviceStorage(total: 256_000_000_000, free: 21_400_000_000) }
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? home.resourceValues(
                forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return DeviceStorage(total: Int64(total), free: free)
    }
}

extension Int64 {
    var asSize: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}
