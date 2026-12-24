import Foundation

/// Чтение и удаление файлов в папках, которые выбрал пользователь.
enum FileStore {
    enum DeleteResult: Equatable { case trashed, removed, changed, failed }

    static func list(_ folder: URL) -> [FileItem] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var result: [FileItem] = []
        for case let url as URL in walker {
            if Task.isCancelled { break }
            if let item = read(url) { result.append(item) }
        }
        return result
    }

    /// nil для папок, ссылок и файлов iCloud, которые не скачаны на устройство.
    static func read(_ url: URL) -> FileItem? {
        var url = url
        url.removeAllCachedResourceValues()
        guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
              v.isRegularFile == true else { return nil }
        #if canImport(Darwin)
        if let cloud = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
           cloud.isUbiquitousItem == true, cloud.ubiquitousItemDownloadingStatus == .notDownloaded { return nil }
        #endif
        return FileItem(url: url, bytes: Int64(v.fileSize ?? 0), modifiedAt: v.contentModificationDate)
    }

    /// Удаляет файл, только если он не изменился после проверки.
    static func delete(_ item: FileItem) -> DeleteResult {
        guard let now = read(item.url), now.bytes == item.bytes, now.modifiedAt == item.modifiedAt else {
            return .changed
        }
        #if canImport(Darwin)
        if (try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)) != nil { return .trashed }
        #endif
        do {
            try FileManager.default.removeItem(at: item.url)
            return .removed
        } catch {
            return .failed
        }
    }
}
