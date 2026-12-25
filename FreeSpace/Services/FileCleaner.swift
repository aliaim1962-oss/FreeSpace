import CryptoKit
import Foundation
import Observation

@MainActor
@Observable
final class FileCleaner {
    private(set) var folders: [URL] = []
    private(set) var step: String?
    private(set) var hasScanned = false
    private(set) var isDeleting = false
    var message: String?
    var outcome: CleanOutcome?

    private(set) var duplicates: [FileGroup] = []
    private(set) var large: [FileItem] = []
    private(set) var archives: [FileItem] = []
    var selection: Set<String> = []

    private var items: [FileItem] = []
    private var digests: [String: String] = [:]
    private var byID: [String: FileItem] = [:]

    var itemCount: Int { items.count }
    var isBusy: Bool { step != nil || isDeleting }
    var selectedItems: [FileItem] {
        selection.compactMap { byID[$0] }.sorted { ($0.bytes, $0.id) > ($1.bytes, $1.id) }
    }
    var selectedBytes: Int64 { selection.reduce(0) { $0 + (byID[$1]?.bytes ?? 0) } }
    var groupsLosingEverything: Int { FileSorter.fullySelected(duplicates, selection: selection).count }

    #if DEBUG
    /// Папка для автоматического теста на симуляторе.
    func addTestFolderIfNeeded() async {
        guard folders.isEmpty, let path = ProcessInfo.processInfo.environment["UITEST_FOLDER"] else { return }
        folders.append(URL(fileURLWithPath: path))
        await scan()
    }
    #endif

    /// Доступ к папке действует, пока приложение открыто.
    func add(_ url: URL) async {
        guard !folders.contains(url) else { return }
        guard url.startAccessingSecurityScopedResource() else {
            message = "iOS не дала доступ к этой папке. Выберите другую."
            return
        }
        folders.append(url)
        await scan()
    }

    func remove(_ url: URL) async {
        folders.removeAll { $0 == url }
        url.stopAccessingSecurityScopedResource()
        await scan()
    }

    func scan() async {
        guard !isBusy else { return }
        let folders = folders
        step = "Читаю папки"
        let found = await Task.detached(priority: .userInitiated) {
            FileSorter.unique(folders.flatMap { FileStore.list($0) })
        }.value
        step = "Сверяю копии"
        let sums = await Task.detached(priority: .userInitiated) {
            var sums: [String: String] = [:]
            for item in FileSorter.duplicateCandidates(found) { sums[item.id] = Self.digest(item.url) }
            return sums
        }.value
        items = found
        digests = sums
        sort()
        selection = FileSorter.safeSelection(duplicates)
        hasScanned = true
        step = nil
    }

    func toggle(_ id: String) {
        if selection.remove(id) == nil { selection.insert(id) }
    }

    func deleteSelected() async {
        let chosen = selectedItems
        guard !chosen.isEmpty, !isBusy else { return }
        isDeleting = true
        let results = await Task.detached(priority: .userInitiated) {
            chosen.map { ($0, FileStore.delete($0)) }
        }.value
        isDeleting = false

        let gone = Set(results.filter { $0.1 == .removed || $0.1 == .trashed }.map(\.0.id))
        let bytes = gone.reduce(0) { $0 + (byID[$1]?.bytes ?? 0) }
        let trashed = results.filter { $0.1 == .trashed }.count
        let changed = results.filter { $0.1 == .changed }.count
        let failed = results.filter { $0.1 == .failed }.count
        items.removeAll { gone.contains($0.id) }
        selection.subtract(gone)
        sort()

        var lines: [String] = []
        if changed > 0 { lines.append("Пропущено, потому что файлы изменились после проверки: \(changed).") }
        if failed > 0 { lines.append("Не удалось удалить: \(failed).") }
        outcome = CleanOutcome(
            title: gone.isEmpty ? "Ничего не удалено" : "Удалено: \(Plural.ru(gone.count, "файл", "файла", "файлов"))",
            bytes: bytes, isPending: trashed > 0,
            steps: trashed == 0 ? [] : [
                CleanOutcome.Step(title: "Откройте приложение «Файлы»"),
                CleanOutcome.Step(title: "Очистите «Недавно удалённые»",
                                  detail: "Там файлов: \(trashed). Пока папка не очищена, их можно вернуть.")
            ],
            note: lines.joined(separator: "\n\n")
        )
    }

    private func sort() {
        byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        duplicates = FileSorter.duplicates(items, digests: digests)
        large = FileSorter.large(items)
        archives = FileSorter.archives(items)
    }

    /// Читает файл частями, чтобы большие видео не заняли всю память.
    nonisolated private static func digest(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var sha = SHA256()
        do {
            while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty { sha.update(data: data) }
        } catch {
            return nil
        }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
