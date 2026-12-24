// Проверяет сжатое видео из медиатеки симулятора: кодек, размер кадра, длительность, звук.
import AVFoundation

let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let video = try await asset.loadTracks(withMediaType: .video)
let audio = try await asset.loadTracks(withMediaType: .audio)
let duration = try await asset.load(.duration).seconds
let audioLength = try await audio.first?.load(.timeRange).duration.seconds ?? 0
let (size, formats, rate, fps) = try await video[0].load(.naturalSize, .formatDescriptions, .estimatedDataRate, .nominalFrameRate)
let codec = CMFormatDescriptionGetMediaSubType(formats[0])
let isHEVC = codec == kCMVideoCodecType_HEVC
print("Сжатое видео: HEVC \(isHEVC), кадр \(size), \(duration) c, звук \(audioLength) c, \(Int(rate / 1000)) кбит/с, \(fps) к/с")
precondition(isHEVC && size == CGSize(width: 1920, height: 1080))
precondition(abs(duration - 5) < 0.3 && abs(audioLength - 5) < 0.3 && abs(fps - 30) < 1)
