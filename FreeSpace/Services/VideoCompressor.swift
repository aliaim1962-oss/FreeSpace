import AVFoundation
import Photos
import VideoToolbox

/// Сжимает видео во временный файл. Медиатеку не меняет.
enum VideoCompressor {
    struct Failure: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    struct Output: Sendable {
        let original: URL
        let compressed: URL
        let originalBytes: Int64
        let bytes: Int64
    }

    private static let folder = FileManager.default.temporaryDirectory.appending(path: "compress")

    /// Удаляет временные файлы прошлых попыток.
    static func clean() { try? FileManager.default.removeItem(at: folder) }

    static func compress(_ item: MediaItem, plan: VideoPlan, progress: @escaping @Sendable (Double) -> Void) async throws -> Output {
        guard let source = await original(item.id) else {
            throw Failure(text: "Оригинал хранится только в iCloud. Откройте видео в приложении «Фото», дождитесь загрузки и попробуйте снова.")
        }
        guard let track = try await source.loadTracks(withMediaType: .video).first else {
            throw Failure(text: "Не удалось прочитать это видео.")
        }
        let (natural, transform, frameRate, formats) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .formatDescriptions)
        let duration = try await source.load(.duration).seconds
        let format = formats.first
        if let format, isProRes(format) {
            throw Failure(text: "Это видео ProRes. При сжатии оно потеряет запас для монтажа, поэтому приложение его не трогает.")
        }
        if try await !source.loadTracks(withMediaCharacteristic: .containsStereoMultiviewVideo).isEmpty {
            throw Failure(text: "Это пространственное видео. При сжатии пропал бы объём, поэтому приложение его не трогает.")
        }

        let width = Int(abs(natural.width)), height = Int(abs(natural.height))
        let fps = frameRate > 0 ? Double(frameRate) : 30
        let originalBytes = fileSize(source.url)
        let estimate = plan.estimatedBytes(width: width, height: height, fps: fps, duration: duration)
        guard Double(estimate) <= Double(originalBytes) * (1 - VideoPlan.minShare) else {
            throw Failure(text: "Видео уже хорошо сжато, места почти не прибавится. Лучше оставить его как есть.")
        }
        if let free = DeviceStorage.current()?.free, free < estimate + 300_000_000 {
            throw Failure(text: "Для сжатия нужно временно \((estimate + 300_000_000).asSize) свободного места.")
        }

        clean()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: UUID().uuidString + ".mov")
        let color = Color(format)
        let settings = videoSettings(plan: plan, width: width, height: height, fps: fps, color: color)
        try await write(source, track, to: url, settings: settings, transform: transform, color: color,
                        duration: duration, progress: progress)
        try Task.checkCancellation()
        try await verify(url, duration: duration, color: color)

        let bytes = fileSize(url)
        guard bytes > 0, Double(bytes) <= Double(originalBytes) * 0.9 else {
            throw Failure(text: "Видео почти не стало меньше. Лучше оставить его как есть.")
        }
        return Output(original: source.url, compressed: url, originalBytes: originalBytes, bytes: bytes)
    }

    // MARK: Чтение и запись

    private static func original(_ id: String) async -> AVURLAsset? {
        guard let asset = PhotoLibrary.asset(id) else { return nil }
        let options = PHVideoRequestOptions()
        options.version = .original
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = false
        return await withCheckedContinuation { done in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { result, _, _ in
                done.resume(returning: result as? AVURLAsset)
            }
        }
    }

    private static func write(
        _ source: AVAsset, _ track: AVAssetTrack, to url: URL, settings: [String: Any], transform: CGAffineTransform,
        color: Color, duration: Double, progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let reader = try AVAssetReader(asset: source)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Место съёмки, модель камеры и прочие сведения из файла.
        writer.metadata = try await source.load(.metadata)

        let pixelFormat = color.isHDR ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let videoOutput = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat])
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput), writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw Failure(text: "Этот формат видео приложение сжать не умеет.")
        }
        reader.add(videoOutput)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = transform
        writer.add(videoInput)

        // Звук копируется без изменений.
        var audio: (AVAssetReaderTrackOutput, AVAssetWriterInput)?
        if let audioTrack = try await source.loadTracks(withMediaType: .audio).first {
            let hint = try await audioTrack.load(.formatDescriptions).first
            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: hint)
            input.expectsMediaDataInRealTime = false
            guard reader.canAdd(output), writer.canAdd(input) else {
                throw Failure(text: "Не удалось сохранить звук этого видео, поэтому оно не сжато.")
            }
            reader.add(output)
            writer.add(input)
            audio = (output, input)
        }

        guard reader.startReading() else { throw reader.error ?? Failure(text: "Не удалось прочитать это видео.") }
        guard writer.startWriting() else { throw writer.error ?? Failure(text: "Не удалось начать сжатие.") }
        writer.startSession(atSourceTime: .zero)

        await withTaskCancellationHandler {
            async let video: Void = pump(videoOutput, videoInput) { time in
                if duration > 0 { progress(min(1, max(0, time / duration))) }
            }
            if let audio { await pump(audio.0, audio.1) { _ in } }
            await video
        } onCancel: {
            reader.cancelReading()
        }

        if Task.isCancelled {
            writer.cancelWriting()
            throw CancellationError()
        }
        guard reader.status == .completed else {
            writer.cancelWriting()
            throw reader.error ?? Failure(text: "Сжатие прервалось. Не сворачивайте приложение и попробуйте снова.")
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? Failure(text: "Сжатие прервалось. Не сворачивайте приложение и попробуйте снова.")
        }
    }

    /// Переливает кадры или звук, пока они не кончатся.
    private static func pump(_ output: AVAssetReaderOutput, _ input: AVAssetWriterInput, onTime: @escaping @Sendable (Double) -> Void) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var finished = false
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "compress.\(input.mediaType.rawValue)")) {
                while !finished, input.isReadyForMoreMediaData {
                    if let sample = output.copyNextSampleBuffer(), input.append(sample) {
                        onTime(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
                    } else {
                        finished = true
                        input.markAsFinished()
                        done.resume()
                    }
                }
            }
        }
    }

    // MARK: Настройки

    /// Цвет исходного видео. Без него HDR после сжатия выглядел бы блёклым.
    struct Color: Equatable {
        var primaries: String?
        var transfer: String?
        var matrix: String?

        init(_ format: CMFormatDescription?) {
            guard let format else { return }
            func value(_ key: CFString) -> String? { CMFormatDescriptionGetExtension(format, extensionKey: key) as? String }
            primaries = value(kCMFormatDescriptionExtension_ColorPrimaries)
            transfer = value(kCMFormatDescriptionExtension_TransferFunction)
            matrix = value(kCMFormatDescriptionExtension_YCbCrMatrix)
        }

        var isHDR: Bool {
            transfer == AVVideoTransferFunction_ITU_R_2100_HLG || transfer == AVVideoTransferFunction_SMPTE_ST_2084_PQ
        }

        /// Только сочетания, которые AVFoundation точно принимает: на другие оно отвечает сбоем.
        var settings: [String: String]? {
            guard let primaries, let transfer, let matrix else { return nil }
            let isPlain = transfer == AVVideoTransferFunction_ITU_R_709_2 && matrix == AVVideoYCbCrMatrix_ITU_R_709_2
                && (primaries == AVVideoColorPrimaries_ITU_R_709_2 || primaries == AVVideoColorPrimaries_P3_D65)
            let isWide = isHDR && primaries == AVVideoColorPrimaries_ITU_R_2020 && matrix == AVVideoYCbCrMatrix_ITU_R_2020
            guard isPlain || isWide else { return nil }
            return [AVVideoColorPrimariesKey: primaries, AVVideoTransferFunctionKey: transfer, AVVideoYCbCrMatrixKey: matrix]
        }
    }

    private static func videoSettings(plan: VideoPlan, width: Int, height: Int, fps: Double, color: Color) -> [String: Any] {
        let size = plan.outputSize(width: width, height: height)
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(plan.videoBitrate(width: width, height: height, fps: fps)),
                AVVideoExpectedSourceFrameRateKey: Int(fps.rounded()),
                AVVideoProfileLevelKey: (color.isHDR ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String
            ] as [String: Any]
        ]
        if let color = color.settings { settings[AVVideoColorPropertiesKey] = color }
        return settings
    }

    private static func isProRes(_ format: CMFormatDescription) -> Bool {
        // Коды всех вариантов ProRes начинаются с «ap».
        CMFormatDescriptionGetMediaSubType(format) >> 16 == 0x6170
    }

    // MARK: Проверка результата

    /// Сжатый файл должен быть целым: та же длительность, тот же цвет, кадры открываются.
    private static func verify(_ url: URL, duration: Double, color: Color) async throws {
        let result = AVURLAsset(url: url)
        let length = try await result.load(.duration).seconds
        guard abs(length - duration) <= max(0.5, duration * 0.01),
              let track = try await result.loadTracks(withMediaType: .video).first else {
            throw Failure(text: "Сжатое видео получилось неполным, поэтому оно удалено. Оригинал не тронут.")
        }
        if color.isHDR, Color(try await track.load(.formatDescriptions).first).transfer != color.transfer {
            throw Failure(text: "Не удалось сохранить HDR этого видео. Оригинал не тронут.")
        }
        let generator = AVAssetImageGenerator(asset: result)
        for part in [0.1, 0.5, 0.9] {
            _ = try await generator.image(at: CMTime(seconds: length * part, preferredTimescale: 600))
        }
    }

    private static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }
}
