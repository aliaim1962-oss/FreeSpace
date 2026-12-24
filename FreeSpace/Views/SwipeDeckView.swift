import AVFoundation
import Photos
import SwiftUI

/// Быстрый разбор: влево удалить, вправо оставить. Решения запоминаются.
struct SwipeDeckView: View {
    let cleaner: PhotoCleaner
    let title: String
    /// Очередь фиксируется при открытии.
    @State var queue: [MediaItem]
    @State private var index = 0
    @State private var drag: CGSize = .zero
    @State private var isFlying = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let threshold: CGFloat = 110

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 18) {
                header
                if index < queue.count { deck } else { finished }
                if index < queue.count { controls }
            }
            .padding(16)
        }
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.impact, trigger: index)
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Закрыть") { dismiss() }.buttonStyle(SoftButtonStyle())
                Spacer()
                Text("\(min(index + 1, queue.count)) из \(queue.count)").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button("Отменить") { undo() }
                    .buttonStyle(SoftButtonStyle(tint: Theme.amber))
                    .disabled(index == 0 || isFlying)
                    .opacity(index == 0 ? 0.35 : 1)
            }
            ProgressView(value: Double(index), total: Double(max(queue.count, 1))).tint(Theme.aqua)
        }
    }

    private var deck: some View {
        let visible = Array(queue[index..<min(index + 3, queue.count)])
        return ZStack {
            ForEach(Array(visible.enumerated()).reversed(), id: \.element.id) { depth, item in
                DeckCard(item: item, isTop: depth == 0)
                    .overlay { if depth == 0 { stamps } }
                    .scaleEffect(1 - CGFloat(depth) * 0.05)
                    .offset(y: CGFloat(depth) * 16)
                    .offset(depth == 0 ? drag : .zero)
                    .rotationEffect(.degrees(depth == 0 && !reduceMotion ? Double(drag.width) / 22 : 0), anchor: .bottom)
                    .transition(.identity)
                    .allowsHitTesting(depth == 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gesture(
            DragGesture()
                .onChanged { if !isFlying { drag = $0.translation } }
                .onEnded { value in
                    guard !isFlying else { return }
                    if value.translation.width < -threshold {
                        fly(delete: true)
                    } else if value.translation.width > threshold {
                        fly(delete: false)
                    } else {
                        withAnimation(.spring(duration: 0.35, bounce: 0.35)) { drag = .zero }
                    }
                }
        )
    }

    private var stamps: some View {
        ZStack {
            stamp("Удалить", Theme.coral).opacity(min(1, max(0, -drag.width / threshold)))
            stamp("Оставить", Theme.mint).opacity(min(1, max(0, drag.width / threshold)))
        }
        .accessibilityHidden(true)
    }

    private func stamp(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.largeTitle.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(color, in: Capsule())
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { fly(delete: true) } label: { Label("Удалить", systemImage: "xmark") }
                .buttonStyle(MainButtonStyle(danger: true))
            Button { fly(delete: false) } label: { Label("Оставить", systemImage: "heart.fill") }
                .buttonStyle(MainButtonStyle())
        }
        .disabled(isFlying)
    }

    private var finished: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.seal.fill").font(.system(size: 64)).foregroundStyle(Theme.main)
            Text("Всё разобрано").font(.title.bold())
            Text("Отмеченное ждёт в корзине. Удалится оно только после вашего подтверждения.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button("Готово") { dismiss() }.buttonStyle(MainButtonStyle())
        }
    }

    private func fly(delete: Bool) {
        guard !isFlying, index < queue.count else { return }
        isFlying = true
        let id = queue[index].id
        withAnimation(.easeIn(duration: 0.22)) {
            drag = CGSize(width: delete ? -700 : 700, height: drag.height)
        } completion: {
            cleaner.decide(id, delete: delete)
            index += 1
            drag = .zero
            isFlying = false
        }
    }

    private func undo() {
        guard index > 0, !isFlying else { return }
        cleaner.undo(queue[index - 1].id)
        withAnimation(.spring(duration: 0.35)) { index -= 1 }
    }
}

private struct DeckCard: View {
    let item: MediaItem
    let isTop: Bool
    @State private var image: UIImage?
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            Theme.panel
            if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() }
            if let player { PlayerLayer(player: player) }
        }
        .overlay(alignment: .bottomLeading) {
            Text(caption)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.6), in: Capsule())
                .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
        .onAppear {
            loadImage()
            if isTop { loadVideo() }
        }
        .onChange(of: isTop) { if isTop { loadVideo() } }
        .onDisappear { player?.pause() }
    }

    private var caption: String {
        var parts: [String] = []
        if let date = item.createdAt { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
        if item.bytes > 0 { parts.append(item.bytes.asSize) }
        if item.kind == .video {
            parts.append(Duration.seconds(item.duration).formatted(.time(pattern: .minuteSecond)))
        }
        return parts.joined(separator: ", ")
    }

    private func loadImage() {
        guard image == nil, let asset = PhotoLibrary.asset(item.id) else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 1200, height: 1800), contentMode: .aspectFit, options: options
        ) { result, _ in
            if let result { image = result }
        }
    }

    private func loadVideo() {
        guard item.kind == .video, player == nil, let asset = PhotoLibrary.asset(item.id) else { return }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { playerItem, _ in
            DispatchQueue.main.async {
                guard let playerItem else { return }
                let queue = AVQueuePlayer()
                queue.isMuted = true
                looper = AVPlayerLooper(player: queue, templateItem: playerItem)
                player = queue
                queue.play()
            }
        }
    }
}

private struct PlayerLayer: UIViewRepresentable {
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
