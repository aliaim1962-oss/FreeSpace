import Observation
import Photos

/// Итог удаления для экрана с результатом.
struct CleanOutcome: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var bytes: Int64 = 0
    /// Место появится позже, после очистки «Недавно удалённых».
    var isPending = false
    var steps: [Step] = []
    var note = ""

    struct Step: Equatable {
        let title: String
        var detail: String?
    }

    static func photoSteps(_ detail: String) -> [Step] {
        [Step(title: "Откройте приложение «Фото»"), Step(title: "Очистите «Недавно удалённые»", detail: detail)]
    }
}

/// Что получилось после отбора скриншотов.
struct PickResult: Equatable {
    var marked = 0
    var important: [String] = []
    var unread = 0
}

@MainActor
@Observable
final class PhotoCleaner {
    enum State: Equatable {
        case idle, denied, ready
        case scanning(stage: ScanStage, detail: String, fraction: Double)
    }

    enum Category: String, CaseIterable, Identifiable {
        case similar, duplicates, screenshots, recordings, videos
        var id: String { rawValue }
        var isGrouped: Bool { self == .similar || self == .duplicates }
    }

    private(set) var state = State.idle
    private(set) var isLimited = false
    private(set) var isDeleting = false
    /// Окно подтверждения iOS долго не отвечает.
    private(set) var seemsStuck = false
    /// Доля прочитанных скриншотов, пока идёт отбор.
    private(set) var pickProgress: Double?
    private(set) var picked: PickResult?
    /// После разбора свайпами сразу открыть проверку отмеченного.
    var wantsReview = false
    var outcome: CleanOutcome?

    /// Только то, по чему человек ещё не принял решение.
    private(set) var groups: [Category: [MediaGroup]] = [:]
    private(set) var items: [Category: [MediaItem]] = [:]

    /// Вся медиатека без просмотренного и отмеченного, новые первыми.
    private(set) var library: [MediaItem] = []

    /// Сколько занимает вся медиатека.
    private(set) var usage = MediaUsage()

    private var allGroups: [Category: [MediaGroup]] = [:]
    private var allItems: [Category: [MediaItem]] = [:]
    private var snapshot = PhotoLibrary.Snapshot()
    private var byID: [String: MediaItem] = [:]
    private var scanTask: Task<PhotoLibrary.Snapshot, Never>?
    private var pickTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private let storeURL = URL.applicationSupportDirectory.appending(path: "review.json")
    private let cacheURL = URL.cachesDirectory.appending(path: "scan.plist")
    private var review: ReviewState

    init() { review = ReviewState.load(storeURL) }

    var itemCount: Int { snapshot.items.count }
    var isScanning: Bool { if case .scanning = state { true } else { false } }
    var reviewedCount: Int { review.decided.count }
    var markedCount: Int { review.marked.count }
    var markedBytes: Int64 { review.marked.reduce(0) { $0 + (byID[$1]?.bytes ?? 0) } }
    var markedItems: [MediaItem] {
        review.marked.compactMap { byID[$0] }.sorted { ($0.bytes, $0.id) > ($1.bytes, $1.id) }
    }
    var groupsLosingEverything: Int {
        let all = allGroups.values.flatMap { $0 }
        return Set(MediaSorter.fullySelected(all, selection: review.marked).map(\.id)).count
    }

    /// Что может уйти в разделе: в группах всё, кроме лучшего снимка.
    func candidates(_ category: Category) -> [MediaItem] {
        category.isGrouped ? (groups[category] ?? []).flatMap(\.extras) : (items[category] ?? [])
    }

    /// Лишнее по разделам, без пустых. Сумма равна всему лишнему.
    var found: [(category: Category, bytes: Int64)] {
        zip(Category.allCases, ExtraParts.bytes(Category.allCases.map(candidates)))
            .filter { $0.1 > 0 }.map { (category: $0.0, bytes: $0.1) }
    }

    // MARK: Проверка

    func scan() async {
        if case .scanning = state { return }
        pickTask?.cancel()
        state = .scanning(stage: .read, detail: "жду разрешения", fraction: 0)
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            state = .denied
            return
        }
        isLimited = status == .limited
        picked = nil

        let progress: PhotoLibrary.Progress = { [weak self] stage, detail, fraction in
            Task { @MainActor [weak self] in self?.report(stage, detail, fraction) }
        }
        let task = Task.detached(priority: .userInitiated) { [cacheURL] in
            await PhotoLibrary.scan(cacheURL: cacheURL, progress: progress)
        }
        scanTask = task
        let result = await task.value
        scanTask = nil
        guard !task.isCancelled else {
            state = snapshot.items.isEmpty ? .idle : .ready
            return
        }
        // Шкала плавно доходит до 100% и только потом сменяется результатом.
        state = .scanning(stage: .best, detail: "готово", fraction: 1)
        try? await Task.sleep(for: .seconds(1.6))
        snapshot = result
        // При доступе к части снимков остальные не видны, но решения по ним терять нельзя.
        if isLimited {
            review.marked.formIntersection(result.items.map(\.id))
        } else {
            review.prune(existing: Set(result.items.map(\.id)))
        }
        sort()
        review.marked.formUnion(MediaSorter.safeSelection(groups[.duplicates] ?? []))
        refresh()
        save()
        state = .ready
    }

    func cancelScan() { scanTask?.cancel() }

    // MARK: Решения

    func isMarked(_ id: String) -> Bool { review.marked.contains(id) }
    func note(_ id: String) -> String? { review.notes[id].flatMap { $0.isEmpty ? nil : $0 } }

    func toggle(_ id: String) {
        if review.marked.remove(id) == nil { review.marked.insert(id) }
        refresh()
        save()
    }

    func mark(_ ids: [String], _ on: Bool) {
        if on { review.marked.formUnion(ids) } else { review.marked.subtract(ids) }
        refresh()
        save()
    }

    /// Человек не согласен с выбором приложения.
    func chooseBest(_ id: String, in group: MediaGroup) {
        review.choose(id, in: group)
        // Группа остаётся на своём месте, меняется только лучший кадр.
        allGroups[.similar] = allGroups[.similar]?.map {
            $0.id == group.id ? MediaGroup($0.items, quality: snapshot.quality, chosen: review.chosen) ?? $0 : $0
        }
        refresh()
        save()
    }

    func keepBest(_ group: MediaGroup) {
        review.marked.formUnion(group.extras.map(\.id))
        review.marked.remove(group.keeper.id)
        finish(group)
    }

    func keepAll(_ group: MediaGroup) {
        review.marked.subtract(group.items.map(\.id))
        finish(group)
    }

    /// Группа просмотрена: отмеченное ждёт удаления, остальное больше не показываем.
    func finish(_ group: MediaGroup) {
        review.finish(group)
        refresh()
        save()
    }

    func decide(_ id: String, delete: Bool) {
        review.decide(id, delete: delete)
        refresh()
        save()
    }

    func undo(_ id: String) {
        review.undo(id)
        refresh()
        save()
    }

    func showReviewedAgain() {
        review.decided = []
        refresh()
        save()
    }

    @discardableResult
    func markOlder(than months: Int, in category: Category) -> Int {
        let cutoff = Calendar.current.date(byAdding: .month, value: -months, to: .now) ?? .distantPast
        let old = ScreenshotAdvisor.older(than: cutoff, in: items[category] ?? []).filter { note($0.id) == nil }
        mark(old.map(\.id), true)
        return old.count
    }

    /// Читает скриншоты старше месяца и отмечает те, где нет ничего важного.
    func pickScreenshots() {
        guard pickProgress == nil else { return }
        let cutoff = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .distantPast
        let old = ScreenshotAdvisor.older(than: cutoff, in: items[.screenshots] ?? [])
        guard !old.isEmpty else {
            picked = PickResult()
            return
        }
        pickProgress = 0
        pickTask = Task {
            var chosen: [String] = []
            var result = PickResult()
            for (i, item) in old.enumerated() {
                if Task.isCancelled { break }
                if review.notes[item.id] == nil {
                    let id = item.id
                    review.notes[id] = await Task.detached(priority: .userInitiated) {
                        autoreleasepool { PhotoLibrary.screenshotNote(id) }
                    }.value
                }
                switch review.notes[item.id] {
                case "": chosen.append(item.id)
                case nil: result.unread += 1
                case let note?: result.important.append(note)
                }
                pickProgress = Double(i + 1) / Double(old.count)
            }
            mark(chosen, true)
            pickProgress = nil
            result.marked = chosen.count
            picked = result
        }
    }

    // MARK: Сжатие видео

    #if DEBUG
    private static let minCompressionSaving: Int64 = 1_000_000
    #else
    private static let minCompressionSaving: Int64 = 20_000_000
    #endif

    /// Видео с заметным выигрышем, самые выгодные первыми.
    func compressible(_ plan: VideoPlan) -> [(item: MediaItem, saving: Int64)] {
        snapshot.items.compactMap { item in
            guard !review.marked.contains(item.id), !review.keptOriginals.contains(item.id),
                  let saving = plan.saving(for: item, minBytes: Self.minCompressionSaving) else { return nil }
            return (item, saving)
        }
        .sorted { ($0.saving, $0.item.id) > ($1.saving, $1.item.id) }
    }

    func skipCompression(_ id: String) {
        review.keptOriginals.insert(id)
        save()
    }

    func finishCompression(of old: MediaItem, newID: String, saved: Int64) {
        snapshot.items.removeAll { $0.id == old.id }
        if review.decided.remove(old.id) != nil { review.decided.insert(newID) }
        review.marked.remove(old.id)
        review.keptOriginals.insert(newID)
        if let asset = PhotoLibrary.asset(newID), let item = PhotoLibrary.describe(asset) { snapshot.items.append(item) }
        sort()
        save()
        outcome = CleanOutcome(
            title: "Видео сжато", bytes: saved, isPending: true,
            steps: CleanOutcome.photoSteps("Пока альбом не очищен, оригинал можно вернуть."),
            note: "Ничего не делать тоже можно: примерно через 30 дней iPhone очистит альбом сам."
        )
    }

    func cancelPick() { pickTask?.cancel() }

    // MARK: Удаление

    func deleteMarked() async {
        let ids = review.marked
        guard !ids.isEmpty, !isDeleting, !isScanning else { return }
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
            let hasVideo = gone.contains { byID[$0]?.kind == .video }
            snapshot.items.removeAll { gone.contains($0.id) }
            review.marked.subtract(gone)
            review.decided.subtract(gone)
            gone.forEach { review.notes[$0] = nil }
            sort()
            save()
            outcome = CleanOutcome(
                title: hasVideo ? "Удалено фото и видео: \(gone.count)" : "Удалено снимков: \(gone.count)",
                bytes: bytes, isPending: true,
                steps: CleanOutcome.photoSteps("Пока альбом не очищен, всё можно вернуть."),
                note: "Ничего не делать тоже можно: примерно через 30 дней iPhone очистит альбом сам."
            )
        } catch let error as PHPhotosError where error.code == .userCancelled {
            outcome = CleanOutcome(title: "Ничего не удалено", note: "Вы отменили удаление. Отметки сохранились.")
        } catch {
            outcome = CleanOutcome(title: "Не получилось удалить", note: error.localizedDescription)
        }
    }

    // MARK: Внутреннее

    private func report(_ stage: ScanStage, _ detail: String, _ fraction: Double) {
        // Сообщения могут прийти не по порядку, а шкала назад идти не должна.
        guard case .scanning(let oldStage, _, let old) = state, old < 1, stage >= oldStage, fraction >= old else { return }
        state = .scanning(stage: stage, detail: detail, fraction: fraction)
    }

    private func sort() {
        snapshot.items.sort { ($0.createdAt ?? .distantPast, $0.id) > ($1.createdAt ?? .distantPast, $1.id) }
        let media = snapshot.items
        byID = Dictionary(uniqueKeysWithValues: media.map { ($0.id, $0) })
        usage = MediaUsage(media)
        let duplicates = MediaSorter.duplicates(media, digests: snapshot.digests)
        let copies = Set(duplicates.flatMap(\.extras).map(\.id))
        allGroups = [
            .duplicates: duplicates,
            .similar: MediaSorter.similar(media, hashes: snapshot.hashes, excluding: copies,
                                          quality: snapshot.quality, chosen: review.chosen)
        ]
        allItems = [
            .screenshots: MediaSorter.screenshots(media),
            .recordings: MediaSorter.screenRecordings(media),
            .videos: MediaSorter.largeVideos(media)
        ]
        refresh()
    }

    private func refresh() {
        groups = allGroups.mapValues { review.pending($0) }
        items = allItems.mapValues { review.pending($0) }
        // Вызывается на каждый свайп, поэтому вся медиатека просматривается один раз.
        library = snapshot.items.filter { !review.decided.contains($0.id) && !review.marked.contains($0.id) }
    }

    private func save() {
        saveTask?.cancel()
        let state = review, url = storeURL
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { state.save(url) }
        }
    }
}
