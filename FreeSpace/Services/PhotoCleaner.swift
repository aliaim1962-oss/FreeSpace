import Observation
import Photos

@MainActor
@Observable
final class PhotoCleaner {
    enum State: Equatable {
        case idle, denied, ready
        case scanning(step: String, fraction: Double)
    }

    private(set) var state = State.idle
    private(set) var isLimited = false
    private(set) var isDeleting = false
    /// Окно подтверждения iOS долго не отвечает.
    private(set) var seemsStuck = false
    var message: String?

    private(set) var duplicates: [MediaGroup] = []
    private(set) var similar: [MediaGroup] = []
    private(set) var screenshots: [MediaItem] = []
    private(set) var screenRecordings: [MediaItem] = []
    private(set) var largeVideos: [MediaItem] = []
    var selection: Set<String> = []

    private var snapshot = PhotoLibrary.Snapshot()
    private var byID: [String: MediaItem] = [:]
    private var scanTask: Task<PhotoLibrary.Snapshot, Never>?

    var itemCount: Int { snapshot.items.count }
    var selectedItems: [MediaItem] {
        selection.compactMap { byID[$0] }.sorted { ($0.bytes, $0.id) > ($1.bytes, $1.id) }
    }
    var selectedBytes: Int64 { selection.reduce(0) { $0 + (byID[$1]?.bytes ?? 0) } }
    var groupsLosingEverything: Int {
        Set((MediaSorter.fullySelected(duplicates, selection: selection)
            + MediaSorter.fullySelected(similar, selection: selection)).map(\.id)).count
    }

    func scan() async {
        if case .scanning = state { return }
        state = .scanning(step: "Жду разрешения на доступ к фото", fraction: 0)
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            state = .denied
            return
        }
        isLimited = status == .limited
        selection = []

        let progress: PhotoLibrary.Progress = { [weak self] step, fraction in
            Task { @MainActor [weak self] in self?.report(step, fraction) }
        }
        let task = Task.detached(priority: .userInitiated) {
            await PhotoLibrary.scan(progress: progress)
        }
        scanTask = task
        let result = await task.value
        scanTask = nil
        guard !task.isCancelled else {
            state = snapshot.items.isEmpty ? .idle : .ready
            return
        }
        snapshot = result
        sort()
        selection = MediaSorter.safeSelection(duplicates)
        state = .ready
    }

    func cancelScan() { scanTask?.cancel() }

    func toggle(_ id: String) {
        if selection.remove(id) == nil { selection.insert(id) }
    }

    func deleteSelected() async {
        let ids = selection
        guard !ids.isEmpty, !isDeleting else { return }
        isDeleting = true
        let watchdog = Task {
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { seemsStuck = true }
        }
        defer {
            watchdog.cancel()
            isDeleting = false
            seemsStuck = false
        }
        do {
            let gone = try await PhotoLibrary.delete(ids)
            let bytes = gone.reduce(0) { $0 + (byID[$1]?.bytes ?? 0) }
            snapshot.items.removeAll { gone.contains($0.id) }
            selection.subtract(gone)
            sort()
            message = "Удалено: \(Plural.ru(gone.count, "объект", "объекта", "объектов")), \(bytes.asSize).\n\n"
                + "Место освободится, когда вы очистите альбом «Недавно удалённые» в приложении «Фото». "
                + "До этого всё можно вернуть."
        } catch let error as PHPhotosError where error.code == .userCancelled {
            message = "Вы отменили удаление. Ничего не удалено."
        } catch {
            message = "Не получилось удалить: \(error.localizedDescription)"
        }
    }

    private func report(_ step: String, _ fraction: Double) {
        if case .scanning = state { state = .scanning(step: step, fraction: fraction) }
    }

    private func sort() {
        let items = snapshot.items
        byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        duplicates = MediaSorter.duplicates(items, digests: snapshot.digests)
        similar = MediaSorter.similar(items, hashes: snapshot.hashes)
        screenshots = MediaSorter.screenshots(items)
        screenRecordings = MediaSorter.screenRecordings(items)
        largeVideos = MediaSorter.largeVideos(items)
    }
}
