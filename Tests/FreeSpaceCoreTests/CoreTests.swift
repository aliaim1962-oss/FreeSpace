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

    func shot(_ sharp: Double, light: Double = 1, faces: Int = 0, face: Double = 0, eyes: Double = 0) -> ShotQuality {
        ShotQuality(sharpness: sharp, light: light, faces: faces, faceQuality: face, eyes: eyes)
    }

    func testBestShotIsSharpNotHeavy() {
        let items = [photo("blurred", bytes: 9000), photo("sharp"), photo("soft")]
        let group = MediaGroup(items, quality: ["blurred": shot(3), "sharp": shot(10), "soft": shot(7)])!
        XCTAssertEqual(group.keeper.id, "sharp")
        XCTAssertEqual(group.reason, .sharpness)
        XCTAssertEqual(group.id, "blurred", "id группы не зависит от лучшего кадра")
    }

    func testOpenEyesBeatSlightlySharperShot() {
        let q = ["closed": shot(10, faces: 1, face: 0.5, eyes: 0), "open": shot(9, faces: 1, face: 0.5, eyes: 1)]
        let group = MediaGroup([photo("closed", bytes: 9000), photo("open")], quality: q)!
        XCTAssertEqual(group.keeper.id, "open")
        XCTAssertEqual(group.reason, .eyes)
        // Один из двоих отвернулся.
        let two = ["one": shot(10, faces: 1, face: 0.5, eyes: 1), "both": shot(10, faces: 2, face: 0.5, eyes: 1)]
        XCTAssertEqual(MediaGroup([photo("one", bytes: 9000), photo("both")], quality: two)!.keeper.id, "both")
    }

    func testEqualShotsFallBackToSize() {
        let group = MediaGroup([photo("a"), photo("b", bytes: 2000)], quality: ["a": shot(10), "b": shot(9.9)])!
        XCTAssertEqual(group.keeper.id, "b")
        XCTAssertEqual(group.reason, .alike)
        // Без измерений хотя бы одного кадра приложение ничего не утверждает.
        let unknown = MediaGroup([photo("a"), photo("b", bytes: 2000)], quality: ["a": shot(10)])!
        XCTAssertEqual(unknown.keeper.id, "b")
        XCTAssertNil(unknown.reason)
    }

    func testPersonalChoiceBeatsQuality() {
        var fav = photo("fav"); fav.isFavorite = true
        let q = ["fav": shot(1), "sharp": shot(10)]
        XCTAssertEqual(MediaGroup([fav, photo("sharp")], quality: q)!.reason, .favorite)
        let group = MediaGroup([fav, photo("sharp")], quality: q, chosen: ["sharp"])!
        XCTAssertEqual(group.keeper.id, "sharp")
        XCTAssertEqual(group.reason, .chosen)
        // Из двух избранных берётся более резкий.
        var fav2 = photo("fav2"); fav2.isFavorite = true
        XCTAssertEqual(MediaGroup([fav, fav2], quality: ["fav": shot(1), "fav2": shot(10)])!.keeper.id, "fav2")
    }

    func testSmallCopyNeverWins() {
        let q = ["original": shot(5), "small": shot(10)]
        let group = MediaGroup([photo("original", w: 400), photo("small", w: 100)], quality: q)!
        XCTAssertEqual(group.keeper.id, "original")
        XCTAssertEqual(group.reason, .resolution)
    }

    func testChoosingAnotherBestShot() throws {
        let group = MediaGroup([photo("a"), photo("b"), photo("c")])!
        var state = ReviewState()
        state.marked = ["b", "c"]
        state.choose("a", in: group)
        state.choose("b", in: group)
        XCTAssertEqual(state.chosen, ["b"])
        XCTAssertEqual(state.marked, ["c"])
        let restored = try JSONDecoder().decode(ReviewState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(restored, state)
        state.prune(existing: ["a"])
        XCTAssertTrue(state.chosen.isEmpty)
    }

    func testSharpnessAndLight() {
        let w = 240, h = 240
        func measure(_ pixel: (Int, Int) -> Int) -> (Double, Double) {
            let gray = (0..<(w * h)).map { UInt8(pixel($0 % w, $0 / w)) }
            return gray.withUnsafeBufferPointer {
                (ShotQuality.sharpness(gray: $0, width: w, height: h), ShotQuality.light(gray: $0))
            }
        }
        let crisp = measure { x, _ in (x / 10) % 2 == 0 ? 60 : 180 }
        let blurred = measure { x, _ in let t = x % 20; return 60 + (t < 10 ? t : 20 - t) * 12 }
        let flat = measure { _, _ in 120 }
        // Чёткий предмет на гладком фоне остаётся чётким.
        let portrait = measure { x, y in x > 70 && x < 170 && y > 60 && y < 180 ? ((x / 10) % 2 == 0 ? 60 : 180) : 120 }
        XCTAssertGreaterThan(crisp.0, blurred.0 * 2)
        XCTAssertEqual(flat.0, 0)
        XCTAssertGreaterThan(portrait.0, blurred.0 * 1.5)
        XCTAssertEqual(crisp.1, 1)
        XCTAssertEqual(measure { x, _ in x < 120 ? 255 : 100 }.1, 0.5, accuracy: 0.01)
    }

    func testEyeOpenness() {
        func eye(_ ratio: Double, turned: Double = 0) -> Double {
            ShotQuality.eyeOpenness((0..<16).map { i in
                let a = Double(i) / 16 * 2 * Double.pi
                let x = cos(a) * 10, y = sin(a) * 10 * ratio
                return (x * cos(turned) - y * sin(turned), x * sin(turned) + y * cos(turned))
            })
        }
        XCTAssertEqual(eye(0.05), 0)
        XCTAssertEqual(eye(0.35), 1)
        XCTAssertEqual(eye(0.2, turned: 0.6), eye(0.2), accuracy: 0.01)
        XCTAssertEqual(ShotQuality.eyeOpenness([]), 0)
    }

    func testCacheIsUsedOnlyForUnchangedPhotos() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var cache = ScanCache()
        cache.put(photo("a"), modifiedAt: t0)
        cache.put(photo("unknown", bytes: 0), modifiedAt: t0)
        cache.put(photo("undated"), modifiedAt: nil)
        cache.setDigest("d", for: "a"); cache.setHash(.max, for: "a"); cache.setQuality(shot(3), for: "a")
        cache.setHash(1, for: "missing")
        cache.save(url)
        var loaded = ScanCache.load(url)
        XCTAssertEqual(Set(loaded.entries.keys), ["a"])
        let entry = loaded.entry("a", modifiedAt: t0)!
        XCTAssertEqual(entry.item, photo("a"))
        XCTAssertEqual(entry.digest, "d")
        XCTAssertEqual(entry.hash, .max)
        XCTAssertEqual(entry.quality, shot(3))
        XCTAssertNil(loaded.entry("a", modifiedAt: t0.addingTimeInterval(1)))
        XCTAssertNil(loaded.entry("a", modifiedAt: nil))
        // Снимок изменили: старая контрольная сумма не должна остаться.
        loaded.put(photo("a"), modifiedAt: t0.addingTimeInterval(1))
        XCTAssertNil(loaded.entries["a"]!.digest)
        loaded.prune(existing: [])
        XCTAssertTrue(loaded.entries.isEmpty)
        try? Data("мусор".utf8).write(to: url)
        XCTAssertTrue(ScanCache.load(url).entries.isEmpty)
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
        XCTAssertNil(label("Договорились, выезжаем в 7"))
        XCTAssertEqual(label("Договор аренды"), "Документ")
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

    func video(_ w: Int, _ h: Int, mbps: Double, seconds: Double = 60) -> MediaItem {
        var item = MediaItem(id: "v", kind: .video, pixelWidth: w, pixelHeight: h, duration: seconds,
                             bytes: Int64(mbps * 1_000_000 * seconds / 8))
        item.canCompress = true
        return item
    }

    func testCompressionIsOfferedOnlyWhenWorthIt() {
        let min: Int64 = 20_000_000
        // 4K H.264 с iPhone: выигрыш большой, а в 1080p ещё больше.
        let old4K = video(3840, 2160, mbps: 47)
        XCTAssertGreaterThan(VideoPlan.light.saving(for: old4K, minBytes: min)!, old4K.bytes / 2)
        XCTAssertGreaterThan(VideoPlan.strong.saving(for: old4K, minBytes: min)!, VideoPlan.light.saving(for: old4K, minBytes: min)!)
        // Видео из мессенджера уже сжато.
        XCTAssertNil(VideoPlan.light.saving(for: video(1280, 720, mbps: 1.5), minBytes: min))
        XCTAssertNil(VideoPlan.strong.saving(for: video(1280, 720, mbps: 1.5), minBytes: min))
        // Короткое видео экономит слишком мало.
        XCTAssertNil(VideoPlan.light.saving(for: video(3840, 2160, mbps: 47, seconds: 2), minBytes: min))
        var slow = old4K; slow.canCompress = false
        XCTAssertNil(VideoPlan.light.saving(for: slow, minBytes: min))
        XCTAssertNil(VideoPlan.light.saving(for: video(3840, 2160, mbps: 47, seconds: 0), minBytes: min))
    }

    func testCompressedVideoIsNotOfferedAgain() {
        for plan in VideoPlan.allCases {
            let size = plan.outputSize(width: 3840, height: 2160)
            let bytes = plan.estimatedBytes(width: 3840, height: 2160, fps: 30, duration: 600)
            var done = video(size.width, size.height, mbps: 1, seconds: 600); done.bytes = bytes
            XCTAssertNil(plan.saving(for: done, minBytes: 0))
        }
    }

    func testOutputSize() {
        func size(_ plan: VideoPlan, _ w: Int, _ h: Int) -> [Int] {
            let s = plan.outputSize(width: w, height: h); return [s.width, s.height]
        }
        XCTAssertEqual(size(.light, 3840, 2160), [3840, 2160])
        XCTAssertEqual(size(.strong, 3840, 2160), [1920, 1080])
        XCTAssertEqual(size(.strong, 2160, 3840), [1080, 1920])
        XCTAssertEqual(size(.strong, 1280, 720), [1280, 720])
        XCTAssertEqual(size(.strong, 1920, 1440), [1440, 1080])
        XCTAssertEqual(size(.light, 1081, 607), [1082, 608].map { $0 - $0 % 2 })
    }

    func testDecisionsOfPreviousVersionAreKept() throws {
        let old = Data(#"{"marked":["a"],"decided":["a","b"],"notes":{"c":"Билет"}}"#.utf8)
        let state = try JSONDecoder().decode(ReviewState.self, from: old)
        XCTAssertEqual(state.marked, ["a"])
        XCTAssertEqual(state.decided, ["a", "b"])
        XCTAssertEqual(state.notes, ["c": "Билет"])
        XCTAssertTrue(state.keptOriginals.isEmpty)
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

    func testGaugeShowsSmallExtra() {
        let gauge = StorageGauge(used: 234_600, total: 256_000, extra: 433)
        XCTAssertEqual(gauge.usedTicks, 66)
        XCTAssertEqual(gauge.extraTicks, 3, "Меньше одного деления, но видно")
        let bar = gauge.bar(width: 294)
        XCTAssertEqual(bar.extra, 24)
        XCTAssertEqual(bar.free, 30)
        XCTAssertEqual(bar.used + bar.extra + bar.free, 294, accuracy: 0.001)
    }

    func testUsageSplitsPhotosAndVideos() {
        let usage = MediaUsage([MediaItem(id: "p", kind: .photo, bytes: 30), MediaItem(id: "s", kind: .photo, bytes: 5, isScreenshot: true),
                                MediaItem(id: "v", kind: .video, bytes: 65)])
        XCTAssertEqual([usage.photos, usage.videos, usage.total], [35, 65, 100])
        XCTAssertEqual(usage.rest(used: 240), 140)
        XCTAssertEqual(usage.rest(used: 100), 0)
        XCTAssertNil(usage.rest(used: 99), "Оригиналы в iCloud, остаток посчитать нельзя")
        XCTAssertEqual(MediaUsage().rest(used: 7), 7)
    }

    func testExtraCountsEachItemOnce() {
        let a = MediaItem(id: "a", kind: .photo, bytes: 10), b = MediaItem(id: "b", kind: .photo, bytes: 20)
        let video = MediaItem(id: "v", kind: .video, bytes: 300)
        XCTAssertEqual(ExtraParts.bytes([[a], [a, b], [video], [video], []]), [10, 20, 300, 0, 0])
    }

    func testGaugeLimits() {
        let clean = StorageGauge(used: 100, total: 200, extra: 0)
        XCTAssertEqual([clean.usedTicks, clean.extraTicks], [36, 0])
        XCTAssertEqual(clean.bar(width: 200).extra, 0)
        let tiny = StorageGauge(used: 1, total: 1000, extra: 900)
        XCTAssertEqual([tiny.usedTicks, tiny.extraTicks], [1, 1], "Лишнего не больше занятого")
        let full = StorageGauge(used: 100, total: 100, extra: 100)
        XCTAssertEqual([full.usedTicks, full.extraTicks], [72, 72])
        for gauge in [clean, tiny, full, StorageGauge(used: 5, total: 0, extra: 5)] {
            for width in [0.0, 20, 294] {
                let bar = gauge.bar(width: width)
                XCTAssertTrue(bar.used >= -0.001 && bar.extra >= 0 && bar.free >= 0)
                XCTAssertEqual(bar.used + bar.extra + bar.free, width, accuracy: 0.001)
            }
        }
    }

    func testHeroFollowsDesign() {
        let start = HeroLayout(width: 440, offset: -40), end = HeroLayout(width: 440, offset: 900)
        XCTAssertEqual(HeroLayout.distance(440), 262)
        XCTAssertEqual([start.ring, start.centerX, start.centerY, start.percentSize], [320, 220, 160, 80])
        XCTAssertEqual([end.ring, end.centerX, end.centerY, end.percentSize], [72, 64, 50, 20])
        XCTAssertEqual([start.captionOpacity, start.panelOpacity, start.detailsOpacity], [1, 0, 0])
        XCTAssertEqual([end.captionOpacity, end.panelOpacity, end.detailsOpacity, end.barFill], [0, 1, 1, 1])
        // На узком экране кольцо помещается целиком.
        XCTAssertLessThan(HeroLayout.bigRing(320), 320)
    }

    func testKeptScreenshotsSummary() {
        XCTAssertNil(ScreenshotAdvisor.summary(kept: []))
        XCTAssertEqual(ScreenshotAdvisor.summary(kept: ["Билет"]), "Билет останется")
        XCTAssertEqual(ScreenshotAdvisor.summary(kept: ["Пароль", "Билет"]), "Билет и пароль останутся")
        XCTAssertEqual(ScreenshotAdvisor.summary(kept: ["Билет", "Билет"]), "Похожих на важные останется: 2")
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
