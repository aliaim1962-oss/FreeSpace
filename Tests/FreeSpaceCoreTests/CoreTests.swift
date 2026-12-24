import XCTest
@testable import FreeSpaceCore

final class MediaTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func photo(_ id: String, at s: TimeInterval = 0, bytes: Int64 = 1000, w: Int = 100) -> MediaItem {
        MediaItem(id: id, kind: .photo, createdAt: t0.addingTimeInterval(s), pixelWidth: w, pixelHeight: 100, bytes: bytes)
    }

    func testDuplicateCandidatesNeedSameSizeAndKnownBytes() {
        let items = [photo("a"), photo("b"), photo("c", bytes: 1001), photo("d", bytes: 0), photo("e", bytes: 0), photo("f", w: 99)]
        let groups = MediaSorter.duplicateCandidates(items)
        XCTAssertEqual(groups.map { Set($0.map(\.id)) }, [["a", "b"]])
    }

    func testDuplicatesNeedSameDigest() {
        let groups = MediaSorter.duplicates([photo("a"), photo("b"), photo("c"), photo("d")],
                                            digests: ["a": "1", "b": "1", "c": "2"])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0].items.map(\.id)), ["a", "b"])
    }

    func testKeeperPrefersFavoriteThenEditedThenResolution() {
        var fav = photo("fav", w: 10); fav.isFavorite = true
        var edited = photo("edited", w: 20); edited.isEdited = true
        let group = MediaGroup([photo("big", w: 500), edited, photo("small", w: 5), fav])!
        XCTAssertEqual(group.items.map(\.id), ["fav", "edited", "big", "small"])
        XCTAssertNil(MediaGroup([photo("one")]))
    }

    func testSafeSelectionNeverTakesKeeperFavoriteEditedOrRaw() {
        var f1 = photo("f1"); f1.isFavorite = true
        var f2 = photo("f2", at: 1); f2.isFavorite = true
        var raw = photo("raw"); raw.isRaw = true
        var ed = photo("ed"); ed.isEdited = true
        let group = MediaGroup([f1, f2, raw, ed, photo("x")])!
        XCTAssertEqual(MediaSorter.safeSelection([group]), ["x"])
    }

    func testFullySelected() {
        let g = MediaGroup([photo("a"), photo("b")])!
        XCTAssertTrue(MediaSorter.fullySelected([g], selection: ["a"]).isEmpty)
        XCTAssertEqual(MediaSorter.fullySelected([g], selection: ["a", "b", "z"]), [g])
    }

    func testSimilarUsesTimeAndHashAndDoesNotChain() {
        let items = [photo("a"), photo("b", at: 5), photo("c", at: 10), photo("late", at: 500), photo("noHash", at: 6)]
        // b отличается от a на 8 бит, c — от a на 16, но от b на 8.
        let hashes: [String: UInt64] = ["a": 0, "b": 0xFF, "c": 0xFFFF, "late": 0]
        let groups = MediaSorter.similar(items, hashes: hashes)
        XCTAssertEqual(groups.map { Set($0.items.map(\.id)) }, [["a", "b"]])
    }

    func testSimilarFindsInterleavedScenes() {
        let items = [photo("a1"), photo("b1", at: 1), photo("a2", at: 2), photo("b2", at: 3)]
        let hashes: [String: UInt64] = ["a1": 0, "a2": 1, "b1": .max, "b2": UInt64.max - 1]
        let groups = MediaSorter.similar(items, hashes: hashes)
        XCTAssertEqual(Set(groups.map { Set($0.items.map(\.id)) }), [["a1", "a2"], ["b1", "b2"]])
    }

    func testSimilarCandidatesSkipLonelyVideosAndScreenshots() {
        var shot = photo("shot", at: 1); shot.isScreenshot = true
        let video = MediaItem(id: "v", kind: .video, createdAt: t0)
        let items = [photo("a"), photo("b", at: 60), photo("lonely", at: 121), shot, video]
        XCTAssertEqual(MediaSorter.similarCandidates(items).map(\.id), ["a", "b"])
    }

    func testSimilarSkipsExactCopies() {
        let items = [photo("a"), photo("copy"), photo("b", at: 1)]
        let groups = MediaSorter.similar(items, hashes: ["a": 0, "copy": 0, "b": 1], excluding: ["copy"])
        XCTAssertEqual(groups.map { Set($0.items.map(\.id)) }, [["a", "b"]])
    }

    func testReviewedGroupsDoNotReturnUntilSomethingNewAppears() {
        let a = photo("a"), b = photo("b"), new = photo("new")
        var state = ReviewState()
        let group = MediaGroup([a, b])!
        XCTAssertEqual(state.pending([group]), [group])
        state.marked = ["b"]
        state.finish(group)
        XCTAssertTrue(state.pending([group]).isEmpty)
        XCTAssertEqual(state.marked, ["b"])
        XCTAssertEqual(state.pending([MediaGroup([a, new])!]).count, 1)
    }

    func testDecideUndoAndPrune() {
        var state = ReviewState()
        state.decide("x", delete: true)
        state.decide("y", delete: false)
        XCTAssertEqual(state.marked, ["x"])
        XCTAssertEqual(state.pending([photo("x"), photo("y"), photo("z")]).map(\.id), ["z"])
        state.undo("x")
        XCTAssertEqual(state, { var s = ReviewState(); s.decided = ["y"]; return s }())
        state.prune(existing: [])
        XCTAssertEqual(state, ReviewState())
    }

    func testReviewStateSurvivesRestart() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/state.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        XCTAssertEqual(ReviewState.load(url), ReviewState())
        var state = ReviewState()
        state.decide("x", delete: true)
        state.notes["x"] = "Билет"
        state.save(url)
        XCTAssertEqual(ReviewState.load(url), state)
    }

    func testAdvisor() {
        func label(_ t: String) -> String? { ScreenshotAdvisor.label(text: t, hasCode: false) }
        XCTAssertEqual(label("Ваш БИЛЕТ на концерт"), "Билет")
        XCTAssertEqual(label("Чек №12"), "Оплата")
        XCTAssertEqual(label("Пароль: 1234"), "Пароль")
        XCTAssertNil(label("пять точек и девочек, кодекс"))
        XCTAssertNil(label(""))
        XCTAssertEqual(ScreenshotAdvisor.label(text: "", hasCode: true), "QR-код")
    }

    func testOlderSkipsFavoritesAndUndated() {
        var fav = photo("fav"); fav.isFavorite = true
        var undated = photo("undated"); undated.createdAt = nil
        let items = [photo("old"), photo("new", at: 100), fav, undated]
        XCTAssertEqual(ScreenshotAdvisor.older(than: t0.addingTimeInterval(50), in: items).map(\.id), ["old"])
    }

    func testMonthsNewestFirstAndUndatedLast() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var undated = photo("undated"); undated.createdAt = nil
        let day: TimeInterval = 86_400
        let months = MediaMonth.split([photo("new", at: 40 * day), undated, photo("b", at: day), photo("a")], calendar: utc)
        XCTAssertEqual(months.map { $0.items.map(\.id) }, [["new"], ["b", "a"], ["undated"]])
        XCTAssertNil(months.last!.start)
    }

    func testScanProgressNeverGoesBack() {
        var last = -1.0
        for stage in ScanStage.allCases {
            for done in 0...10 {
                let value = stage.overall(done, of: 10)
                XCTAssertGreaterThanOrEqual(value, last)
                last = value
            }
        }
        XCTAssertEqual(last, 1)
        XCTAssertEqual(ScanStage.read.overall(0, of: 0), 0)
        XCTAssertEqual(ScanStage.compare.overall(5, of: 0), ScanStage.compare.overall(0, of: 10))
    }

    func testCategories() {
        var rec = MediaItem(id: "rec", kind: .video, bytes: 5); rec.isScreenRecording = true
        let big = MediaItem(id: "big", kind: .video, bytes: 300_000_000)
        let edge = MediaItem(id: "edge", kind: .video, bytes: MediaSorter.largeVideoBytes)
        var shot = photo("s", bytes: 900_000_000); shot.isScreenshot = true
        let all = [rec, edge, big, shot]
        XCTAssertEqual(MediaSorter.largeVideos(all).map(\.id), ["big", "edge"])
        XCTAssertEqual(MediaSorter.screenRecordings(all).map(\.id), ["rec"])
        XCTAssertEqual(MediaSorter.screenshots(all).map(\.id), ["s"])
    }

    func testHash() {
        XCTAssertNil(PerceptualHash.make(gray: [1, 2]))
        XCTAssertEqual(PerceptualHash.make(gray: Array(repeating: 7, count: 72)), 0)
        let falling = (0..<72).map { UInt8(200 - ($0 % 9) * 10) }
        XCTAssertEqual(PerceptualHash.make(gray: falling), .max)
        XCTAssertEqual(PerceptualHash.distance(0, .max), 64)
    }
}

final class FileTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sub"), withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    func write(_ name: String, _ text: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    func testListIsRecursiveAndSkipsHiddenAndLinks() throws {
        let a = try write("a.txt", "hello")
        _ = try write("sub/b.txt", "hi")
        _ = try write(".hidden", "x")
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("link.txt"), withDestinationURL: a)
        XCTAssertEqual(Set(FileStore.list(dir).map(\.name)), ["a.txt", "b.txt"])
    }

    func testDeleteOnlyUnchanged() throws {
        let a = try write("a.txt", "hello"), b = try write("b.txt", "hello")
        let itemA = FileStore.read(a)!, itemB = FileStore.read(b)!
        _ = try write("a.txt", "changed content")
        XCTAssertEqual(FileStore.delete(itemA), .changed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: a.path))
        XCTAssertTrue([.removed, .trashed].contains(FileStore.delete(itemB)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: b.path))
        XCTAssertEqual(FileStore.delete(itemB), .changed)
    }

    func testSameFileReachedByTwoPathsIsNotADuplicate() throws {
        let a = try write("sub/a.txt", "hello")
        let link = dir.appendingPathComponent("folderLink")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dir.appendingPathComponent("sub"))
        let direct = FileStore.read(a)!
        let viaLink = FileStore.read(link.appendingPathComponent("a.txt"))!
        XCTAssertNotEqual(direct.id, viaLink.id)
        XCTAssertEqual(FileSorter.unique([direct, viaLink, direct]), [direct])
    }

    func testPlural() {
        let words = [0, 1, 2, 5, 11, 12, 21, 22, 25, 111].map { Plural.ru($0, "файл", "файла", "файлов") }
        XCTAssertEqual(words, ["0 файлов", "1 файл", "2 файла", "5 файлов", "11 файлов", "12 файлов",
                               "21 файл", "22 файла", "25 файлов", "111 файлов"])
    }

    func testSorting() {
        func f(_ n: String, _ b: Int64, _ d: TimeInterval) -> FileItem {
            FileItem(url: URL(fileURLWithPath: "/x/\(n)"), bytes: b, modifiedAt: Date(timeIntervalSince1970: d))
        }
        let old = f("a.pdf", 10, 1), copy = f("a (1).pdf", 10, 2), other = f("c.pdf", 10, 3)
        let zip = f("z.ZIP", 60_000_000, 1), empty1 = f("e1", 0, 1), empty2 = f("e2", 0, 1)
        let all = [copy, old, other, zip, empty1, empty2]
        XCTAssertEqual(Set(FileSorter.duplicateCandidates(all)), [old, copy, other])
        let groups = FileSorter.duplicates(all, digests: [old.id: "1", copy.id: "1", other.id: "2"])
        XCTAssertEqual(groups.map(\.items), [[old, copy]])
        XCTAssertEqual(FileSorter.safeSelection(groups), [copy.id])
        XCTAssertEqual(FileSorter.fullySelected(groups, selection: [old.id, copy.id]).count, 1)
        XCTAssertEqual(FileSorter.large(all), [zip])
        XCTAssertEqual(FileSorter.archives(all), [zip])
    }
}
