import AVFoundation
import Observation
import Photos
import SwiftUI

/// Проигрывает одно видео по кругу. Звук выключен, пока человек его не включит.
@MainActor
@Observable
final class VideoController {
    private(set) var isPlaying = false
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var isMuted = true
    private var player: AVPlayer?
    private var id: String?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    func player(for id: String) -> AVPlayer? { self.id == id ? player : nil }

    func load(_ id: String) {
        stop()
        self.id = id
        guard let asset = PhotoLibrary.asset(id) else { return }
        duration = asset.duration
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { [weak self] item, _ in
            DispatchQueue.main.async {
                // Пока видео загружалось, человек мог перейти к следующему.
                guard let self, self.id == id, let item else { return }
                self.start(item)
            }
        }
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        player = nil
        id = nil
        isPlaying = false
        time = 0
        duration = 0
    }

    func play() {
        guard let player else { return }
        player.play()
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func toggleSound() {
        isMuted.toggle()
        // Иначе в беззвучном режиме iPhone включённого звука не слышно.
        if !isMuted { try? AVAudioSession.sharedInstance().setCategory(.playback) }
        player?.isMuted = isMuted
    }

    func seek(_ seconds: Double) {
        time = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                     toleranceBefore: CMTime(value: 1, timescale: 10), toleranceAfter: CMTime(value: 1, timescale: 10))
    }

    private func start(_ item: AVPlayerItem) {
        let player = AVPlayer(playerItem: item)
        player.isMuted = isMuted
        player.actionAtItemEnd = .none
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak player] _ in player?.seek(to: .zero) }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 5), queue: .main
        ) { [weak self] now in
            MainActor.assumeIsolated { self?.time = now.seconds }
        }
        self.player = player
        play()
    }
}

struct VideoControls: View {
    let video: VideoController

    var body: some View {
        HStack(spacing: 10) {
            Button { video.isPlaying ? video.pause() : video.play() } label: {
                Image(systemName: video.isPlaying ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel(video.isPlaying ? "Пауза" : "Смотреть")
            Slider(value: Binding(get: { min(video.time, video.duration) }, set: { video.seek($0) }),
                   in: 0...max(video.duration, 0.1))
                .accessibilityLabel("Перемотка")
            Text(Duration.seconds(video.duration).formatted(.time(pattern: .minuteSecond)))
                .font(.subheadline).monospacedDigit().foregroundStyle(Theme.soft)
            Button { video.toggleSound() } label: {
                Image(systemName: video.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel(video.isMuted ? "Включить звук" : "Выключить звук")
        }
        .foregroundStyle(.white)
        .tint(Theme.aqua)
        .padding(.horizontal, 6)
        .background(Theme.panel.opacity(0.85), in: Capsule())
    }
}

struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) { view.playerLayer.player = player }
}

/// Снимок, который можно увеличить щипком или двойным касанием.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    final class ZoomView: UIScrollView, UIScrollViewDelegate {
        let imageView = UIImageView()

        init(_ image: UIImage) {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 6
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            imageView.image = image
            imageView.contentMode = .scaleAspectFit
            addSubview(imageView)
            let tap = UITapGestureRecognizer(target: self, action: #selector(toggle))
            tap.numberOfTapsRequired = 2
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { fatalError("Не используется") }

        override func layoutSubviews() {
            super.layoutSubviews()
            if zoomScale == 1, imageView.frame.size != bounds.size {
                imageView.frame = CGRect(origin: .zero, size: bounds.size)
                contentSize = bounds.size
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc private func toggle() { setZoomScale(zoomScale > 1 ? 1 : 2.5, animated: true) }
    }

    func makeUIView(context: Context) -> ZoomView { ZoomView(image) }
    func updateUIView(_ view: ZoomView, context: Context) { view.imageView.image = image }
}
