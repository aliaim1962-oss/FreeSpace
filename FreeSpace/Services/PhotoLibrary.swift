import CryptoKit
import Photos
import UIKit
import UniformTypeIdentifiers
import Vision

/// Вся работа с медиатекой. Функции не привязаны к главному потоку.
enum PhotoLibrary {
    struct Snapshot: Sendable {
        var items: [MediaItem] = []
        var digests: [String: String] = [:]
        var hashes: [String: UInt64] = [:]
        var quality: [String: ShotQuality] = [:]
    }

    typealias Progress = @Sendable (_ stage: ScanStage, _ detail: String, _ fraction: Double) -> Void

    // MARK: Проверка

    static func scan(cacheURL: URL, progress: @escaping Progress) async -> Snapshot {
        var snapshot = Snapshot()
        var cache = ScanCache.load(cacheURL)
        // Прерванная проверка тоже не пропадает: следующая продолжит с этого места.
        defer { cache.save(cacheURL) }

        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary]
        let assets = PHAsset.fetchAssets(with: options)
        known.replace(with: assets)
        let total = assets.count

        // Имя и размер файла iOS отдаёт медленно, поэтому читаем их пачками и только у новых снимков.
        let batches = stride(from: 0, to: total, by: 100).map { $0..<min($0 + 100, total) }
        let old = cache
        let read = await parallel(batches, workers: 4) { done in
            progress(.read, "\(min(done * 100, total)) из \(total)", ScanStage.read.overall(done, of: batches.count))
        } work: { range in
            await onQueue { () -> [(item: MediaItem, modifiedAt: Date?)] in
                known.assets(range).compactMap { asset in
                    guard asset.canPerform(.delete) else { return nil }
                    if var item = old.entry(asset.localIdentifier, modifiedAt: asset.modificationDate)?.item {
                        item.isFavorite = asset.isFavorite
                        return (item, asset.modificationDate)
                    }
                    return describe(asset).map { ($0, asset.modificationDate) }
                }
            }
        }
        for (item, modifiedAt) in read.values.flatMap({ $0 }) {
            snapshot.items.append(item)
            cache.put(item, modifiedAt: modifiedAt)
        }
        if Task.isCancelled { return snapshot }
        cache.prune(existing: Set(snapshot.items.map(\.id)))

        let candidates = MediaSorter.duplicateCandidates(snapshot.items).flatMap { $0 }
        let digests = await measure(candidates, .compare, workers: 2, progress, saved: { cache.entries[$0]?.digest }) { asset in
            await digest(asset)
        }
        snapshot.digests = digests
        for (id, value) in digests { cache.setDigest(value, for: id) }
        if Task.isCancelled { return snapshot }

        let photos = MediaSorter.similarCandidates(snapshot.items)
        let hashes = await measure(photos, .similar, workers: 4, progress, saved: { cache.entries[$0]?.hash }) { asset in
            await onQueue { perceptualHash(asset) }
        }
        snapshot.hashes = hashes
        for (id, value) in hashes { cache.setHash(value, for: id) }
        if Task.isCancelled { return snapshot }

        // Качество нужно только там, где есть из чего выбирать.
        let copies = Set(MediaSorter.duplicates(snapshot.items, digests: digests).flatMap(\.extras).map(\.id))
        let rivals = MediaSorter.similar(snapshot.items, hashes: hashes, excluding: copies).flatMap(\.items)
        let quality = await measure(rivals, .best, workers: 2, progress, saved: { cache.entries[$0]?.quality }) { asset in
            await onQueue { shotQuality(asset) }
        }
        snapshot.quality = quality
        for (id, value) in quality { cache.setQuality(value, for: id) }
        return snapshot
    }

    /// Берёт готовые измерения, остальные делает параллельно. Непрочитанные снимки в ответ не попадают.
    private static func measure<Value: Sendable>(
        _ items: [MediaItem], _ stage: ScanStage, workers: Int, _ progress: @escaping Progress,
        saved: (String) -> Value?, work: @escaping @Sendable (PHAsset) async -> Value?
    ) async -> [String: Value] {
        var result: [String: Value] = [:]
        var fresh: [String] = []
        for item in items {
            if let value = saved(item.id) { result[item.id] = value } else { fresh.append(item.id) }
        }
        let total = fresh.count
        let found = await parallel(fresh, workers: workers) { done in
            progress(stage, "\(done) из \(total)", stage.overall(done, of: total))
        } work: { id -> Value? in
            guard let asset = known.asset(id) else { return nil }
            return await work(asset)
        }
        for (i, value) in found { if let value { result[fresh[i]] = value } }
        return result
    }

    /// Выполняет не больше `workers` работ одновременно, чтобы не занять всю память. Ответы по номерам входа.
    private static func parallel<Input: Sendable, Output: Sendable>(
        _ input: [Input], workers: Int, step: (Int) -> Void, work: @escaping @Sendable (Input) async -> Output
    ) async -> [Int: Output] {
        await withTaskGroup(of: (Int, Output).self) { group in
            var result: [Int: Output] = [:]
            var next = 0
            step(0)
            while next < min(workers, input.count) {
                let i = next, value = input[i]
                group.addTask { (i, await work(value)) }
                next += 1
            }
            while let (i, output) = await group.next() {
                result[i] = output
                if result.count % 5 == 0 || result.count == input.count { step(result.count) }
                if next < input.count, !Task.isCancelled {
                    let i = next, value = input[i]
                    group.addTask { (i, await work(value)) }
                    next += 1
                }
            }
            return result
        }
    }

    private static let queue = DispatchQueue(label: "scan", qos: .userInitiated, attributes: .concurrent)

    /// PhotoKit и Vision ждут ответа, не освобождая поток, поэтому работают на отдельной очереди.
    private static func onQueue<Value>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { done in
            queue.async { done.resume(returning: autoreleasepool(invoking: work)) }
        }
    }

    // MARK: Снимки

    /// Список последней проверки. Снимок по нему находится сразу, без нового запроса к медиатеке.
    private final class Known: @unchecked Sendable {
        private let lock = NSLock()
        private var list: PHFetchResult<PHAsset>?
        private var index: [String: Int] = [:]

        func replace(with new: PHFetchResult<PHAsset>) {
            lock.withLock { list = new; index = [:] }
        }

        func assets(_ range: Range<Int>) -> [PHAsset] {
            lock.withLock {
                let found = list?.objects(at: IndexSet(integersIn: range)) ?? []
                for (i, asset) in zip(range, found) { index[asset.localIdentifier] = i }
                return found
            }
        }

        func asset(_ id: String) -> PHAsset? {
            lock.withLock { index[id].flatMap { list?.object(at: $0) } }
        }
    }

    private static let known = Known()

    /// Для показа картинок: быстрее, чем `asset`, но не замечает изменений после проверки.
    static func knownAsset(_ id: String) -> PHAsset? { known.asset(id) ?? asset(id) }

    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    static func describe(_ asset: PHAsset) -> MediaItem? {
        let kind: MediaItem.Kind
        switch asset.mediaType {
        case .image: kind = .photo
        case .video: kind = .video
        default: return nil
        }
        let resources = PHAssetResource.assetResources(for: asset)
        let name = resources.first?.originalFilename.lowercased() ?? ""
        return MediaItem(
            id: asset.localIdentifier,
            kind: kind,
            createdAt: asset.creationDate,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            duration: asset.duration,
            bytes: resources.reduce(0) { $0 + size(of: $1) },
            isFavorite: asset.isFavorite,
            isEdited: resources.contains { $0.type == .adjustmentData },
            isRaw: resources.contains { UTType($0.uniformTypeIdentifier)?.conforms(to: .rawImage) == true },
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot) || isTestScreenshot(name),
            isScreenRecording: kind == .video && (name.hasPrefix("rpreplay") || name.hasPrefix("screenrecording")),
            canCompress: kind == .video
                && asset.mediaSubtypes.isDisjoint(with: [.videoHighFrameRate, .videoCinematic])
                && !resources.contains { $0.type == .adjustmentData }
        )
    }

    /// На симуляторе настоящий скриншот в медиатеку не добавить, поэтому тест узнаёт его по имени.
    private static func isTestScreenshot(_ name: String) -> Bool {
        #if DEBUG
        name.hasPrefix("uitest-screenshot")
        #else
        false
        #endif
    }

    /// В PhotoKit нет открытого свойства с размером, поэтому читаем его по имени.
    /// Если свойство исчезнет, размер будет 0, то есть «неизвестен».
    private static func size(of resource: PHAssetResource) -> Int64 {
        guard resource.responds(to: NSSelectorFromString("fileSize")) else { return 0 }
        return (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
    }

    private final class Hasher: @unchecked Sendable {
        var sha = SHA256()
    }

    /// Контрольная сумма всех частей снимка. nil, если оригинал лежит только в iCloud.
    private static func digest(_ asset: PHAsset) async -> String? {
        let hasher = Hasher()
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false
        let resources = PHAssetResource.assetResources(for: asset).sorted { $0.type.rawValue < $1.type.rawValue }
        guard !resources.isEmpty else { return nil }
        for resource in resources {
            let ok: Bool = await withCheckedContinuation { done in
                PHAssetResourceManager.default().requestData(for: resource, options: options) { data in
                    hasher.sha.update(data: data)
                } completionHandler: { error in
                    done.resume(returning: error == nil)
                }
            }
            if !ok { return nil }
        }
        return hasher.sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func perceptualHash(_ asset: PHAsset) -> UInt64? {
        // Быстрой миниатюры может не быть, тогда берём обычную.
        guard let image = smallImage(asset, .fastFormat) ?? smallImage(asset, .highQualityFormat) else { return nil }

        let w = PerceptualHash.width, h = PerceptualHash.height
        var gray = [UInt8](repeating: 0, count: w * h)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            // UIImage.draw работает и тогда, когда у снимка нет готового CGImage.
            UIGraphicsPushContext(context)
            image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            UIGraphicsPopContext()
            return true
        }
        return drawn ? PerceptualHash.make(gray: gray) : nil
    }

    /// nil, если на iPhone нет снимка в хорошем качестве: по размытой миниатюре судить нельзя.
    private static func shotQuality(_ asset: PHAsset) -> ShotQuality? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = false
        let side = 1600.0, scale = min(1, side / Double(max(asset.pixelWidth, asset.pixelHeight, 1)))
        let size = CGSize(width: (Double(asset.pixelWidth) * scale).rounded(), height: (Double(asset.pixelHeight) * scale).rounded())
        var image: UIImage?
        PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { result, info in
            if info?[PHImageResultIsDegradedKey] as? Bool != true { image = result }
        }
        guard let image else { return nil }
        // Рисуем заново: так поворот учтён, а кадры одной группы получаются одного размера.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let flat = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return flat.cgImage.flatMap(ShotAnalyzer.measure)
    }

    private static func smallImage(_ asset: PHAsset, _ mode: PHImageRequestOptionsDeliveryMode) -> UIImage? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = mode
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        var image: UIImage?
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 64, height: 64), contentMode: .aspectFill, options: options
        ) { result, _ in image = result }
        return image
    }

    // MARK: Скриншоты

    /// Читает текст и QR-коды прямо на iPhone. nil, если снимок не удалось прочитать.
    static func screenshotNote(_ id: String) -> String? {
        guard let asset = asset(id) else { return nil }
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        var image: CGImage?
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 1000, height: 1600), contentMode: .aspectFit, options: options
        ) { result, _ in image = result?.cgImage }
        guard let image else { return nil }

        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.recognitionLanguages = ["ru-RU", "en-US"]
        text.usesLanguageCorrection = false
        let codes = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([text])) != nil else { return nil }
        let hasCode = (try? handler.perform([codes])) != nil && !(codes.results ?? []).isEmpty
        let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return ScreenshotAdvisor.label(text: lines.joined(separator: " "), hasCode: hasCode) ?? ""
    }

    // MARK: Замена видео

    private final class NewID: @unchecked Sendable { var value: String? }

    /// Сохраняет сжатое видео и удаляет оригинал одним изменением: если человек откажет,
    /// не произойдёт ни того, ни другого. Дата, место, избранное и альбомы переносятся.
    static func replaceVideo(_ id: String, with url: URL) async throws -> String? {
        guard let old = asset(id) else { return nil }
        let albums = PHAssetCollection.fetchAssetCollectionsContaining(old, with: .album, options: nil)
        let name = PHAssetResource.assetResources(for: old).first?.originalFilename ?? "video.mov"
        let newID = NewID()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = (name as NSString).deletingPathExtension + ".mov"
            request.addResource(with: .video, fileURL: url, options: options)
            request.creationDate = old.creationDate
            request.location = old.location
            request.isFavorite = old.isFavorite
            if let created = request.placeholderForCreatedAsset {
                newID.value = created.localIdentifier
                albums.enumerateObjects { album, _, _ in
                    guard album.canPerform(.addContent) else { return }
                    PHAssetCollectionChangeRequest(for: album)?.addAssets([created] as NSArray)
                }
            }
            PHAssetChangeRequest.deleteAssets([old] as NSArray)
        }
        return newID.value
    }

    // MARK: Удаление

    /// Перед удалением iOS сама показывает окно подтверждения. Возвращает id, которых больше нет.
    static func delete(_ ids: Set<String>) async throws -> Set<String> {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(result)
        }
        var left = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
            .enumerateObjects { asset, _, _ in left.insert(asset.localIdentifier) }
        return ids.subtracting(left)
    }
}
