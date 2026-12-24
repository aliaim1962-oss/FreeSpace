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
    }

    typealias Progress = @Sendable (_ stage: ScanStage, _ detail: String, _ fraction: Double) -> Void

    // MARK: Проверка

    static func scan(progress: @escaping Progress) async -> Snapshot {
        var snapshot = Snapshot()

        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary]
        let assets = PHAsset.fetchAssets(with: options)
        let total = assets.count
        snapshot.items.reserveCapacity(total)
        for i in 0..<total {
            if Task.isCancelled { return snapshot }
            if i % 100 == 0 { progress(.read, "\(i) из \(total)", ScanStage.read.overall(i, of: total)) }
            autoreleasepool {
                let asset = assets.object(at: i)
                if asset.canPerform(.delete), let item = describe(asset) { snapshot.items.append(item) }
            }
        }

        let candidates = MediaSorter.duplicateCandidates(snapshot.items).flatMap { $0 }
        for (i, item) in candidates.enumerated() {
            if Task.isCancelled { return snapshot }
            progress(.compare, "\(i) из \(candidates.count)", ScanStage.compare.overall(i, of: candidates.count))
            if let asset = asset(item.id) { snapshot.digests[item.id] = await digest(asset) }
        }

        let photos = MediaSorter.similarCandidates(snapshot.items)
        for (i, item) in photos.enumerated() {
            if Task.isCancelled { return snapshot }
            if i % 20 == 0 { progress(.similar, "\(i) из \(photos.count)", ScanStage.similar.overall(i, of: photos.count)) }
            autoreleasepool {
                if let asset = asset(item.id) { snapshot.hashes[item.id] = perceptualHash(asset) }
            }
        }
        return snapshot
    }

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
