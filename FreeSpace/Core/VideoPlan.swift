import Foundation

/// Расчёт сжатия: какое качество взять и сколько места это даст.
enum VideoPlan: String, CaseIterable, Identifiable, Sendable {
    /// То же разрешение, умеренное сжатие.
    case light
    /// Не больше 1080p и сильнее сжатие.
    case strong

    var id: String { rawValue }

    static let audioBitrate = 200_000.0
    /// Меньше этой доли выигрыш не стоит повторного сжатия.
    static let minShare = 0.25

    /// Стороны кадра после сжатия, всегда чётные.
    func outputSize(width: Int, height: Int) -> (width: Int, height: Int) {
        var scale = 1.0
        if self == .strong {
            let long = Double(max(width, height)), short = Double(min(width, height))
            guard long > 0 else { return (width, height) }
            scale = min(1, 1920 / long, 1080 / short)
            // Вытянутые кадры не должны становиться мельче, чем нужно.
            if short <= 1080 { scale = min(1, 1920 / long) }
        }
        func even(_ side: Int) -> Int { max(2, Int((Double(side) * scale / 2).rounded()) * 2) }
        return (even(width), even(height))
    }

    /// Битрейт видео для HEVC. Чем больше кадр, тем меньше бит нужно на точку.
    func videoBitrate(width: Int, height: Int, fps: Double) -> Double {
        let size = outputSize(width: width, height: height)
        let pixels = Double(size.width * size.height)
        guard pixels > 0 else { return 0 }
        let fullHD = 1920.0 * 1080
        let frames = 30 * pow(max(fps, 1) / 30, 0.6)
        let base = 0.09 * pixels * frames * pow(fullHD / pixels, 0.23)
        return self == .strong ? base * 0.8 : base
    }

    func estimatedBytes(width: Int, height: Int, fps: Double, duration: TimeInterval) -> Int64 {
        Int64((videoBitrate(width: width, height: height, fps: fps) + Self.audioBitrate) * duration / 8)
    }

    /// Сколько освободится, или nil, если выигрыш мал. Частота кадров до открытия видео неизвестна.
    func saving(for item: MediaItem, fps: Double = 30, minBytes: Int64) -> Int64? {
        guard item.kind == .video, item.canCompress, item.bytes > 0, item.duration > 0 else { return nil }
        let after = estimatedBytes(width: item.pixelWidth, height: item.pixelHeight, fps: fps, duration: item.duration)
        let saved = item.bytes - after
        return saved >= minBytes && Double(saved) >= Double(item.bytes) * Self.minShare ? saved : nil
    }
}
