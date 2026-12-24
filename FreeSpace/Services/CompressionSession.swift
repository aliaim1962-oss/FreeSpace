import AVFoundation
import Observation
import Photos
import UIKit

/// Сжатие одного видео: работа, сравнение, замена.
@MainActor
@Observable
final class CompressionSession {
    enum State {
        case working(Double)
        case ready(VideoCompressor.Output)
        case failed(String)
    }

    let item: MediaItem
    let plan: VideoPlan
    private(set) var state = State.working(0)
    private(set) var isReplacing = false
    var showsCompressed = true { didSet { switchPlayers() } }
    /// Например, если человек отменил замену в окне iOS.
    private(set) var note: String?

    @ObservationIgnored private(set) var original = AVPlayer()
    @ObservationIgnored private(set) var compressed = AVPlayer()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var loops: [NSObjectProtocol] = []

    init(item: MediaItem, plan: VideoPlan) {
        self.item = item
        self.plan = plan
    }

    func start() {
        guard task == nil else { return }
        state = .working(0)
        // Если экран погаснет, iOS остановит сжатие.
        UIApplication.shared.isIdleTimerDisabled = true
        let item = item, plan = plan
        task = Task { [weak self] in
            do {
                let output = try await VideoCompressor.compress(item, plan: plan) { value in
                    Task { @MainActor [weak self] in self?.report(value) }
                }
                self?.finish(output)
            } catch {
                self?.fail(error)
            }
        }
    }

    func stop() {
        task?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        original.pause()
        compressed.pause()
        loops.forEach(NotificationCenter.default.removeObserver)
        loops = []
        if case .ready = state { VideoCompressor.clean() }
    }

    /// Возвращает id нового видео, если замена состоялась.
    func replace() async -> String? {
        guard case .ready(let output) = state, !isReplacing else { return nil }
        isReplacing = true
        note = nil
        defer { isReplacing = false }
        do {
            return try await PhotoLibrary.replaceVideo(item.id, with: output.compressed)
        } catch let error as PHPhotosError where error.code == .userCancelled {
            note = "Вы отменили замену. Оригинал остался, ничего не изменилось."
        } catch {
            note = "Не получилось заменить: \(error.localizedDescription) Оригинал остался."
        }
        return nil
    }

    private func report(_ value: Double) {
        if case .working(let old) = state, value > old { state = .working(value) }
    }

    private func finish(_ output: VideoCompressor.Output) {
        guard task?.isCancelled == false else { return }
        UIApplication.shared.isIdleTimerDisabled = false
        original.replaceCurrentItem(with: AVPlayerItem(url: output.original))
        compressed.replaceCurrentItem(with: AVPlayerItem(url: output.compressed))
        for player in [original, compressed] {
            player.actionAtItemEnd = .none
            loops.append(NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
            ) { [weak player] _ in player?.seek(to: .zero) })
        }
        state = .ready(output)
        switchPlayers()
    }

    private func fail(_ error: Error) {
        UIApplication.shared.isIdleTimerDisabled = false
        guard !(error is CancellationError), task?.isCancelled == false else { return }
        state = .failed((error as? VideoCompressor.Failure)?.text ?? "Не получилось сжать: \(error.localizedDescription)")
    }

    /// Второе видео продолжает с того же кадра, иначе сравнивать нечего.
    private func switchPlayers() {
        let (on, off) = showsCompressed ? (compressed, original) : (original, compressed)
        let time = off.currentTime()
        off.pause()
        off.isMuted = true
        on.isMuted = false
        on.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        on.play()
    }
}
