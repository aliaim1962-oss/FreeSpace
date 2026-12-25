import AVKit
import Photos
import SwiftUI

struct Thumbnail: View {
    let id: String
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?

    var body: some View {
        ZStack {
            Color.gray.opacity(0.2)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .onAppear(perform: load)
        // При быстрой прокрутке картинки, которые уже ушли с экрана, не загружаются.
        .onDisappear {
            if let request { PHImageManager.default().cancelImageRequest(request) }
            request = nil
        }
    }

    private func load() {
        guard request == nil, let asset = PhotoLibrary.knownAsset(id) else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        request = PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 330, height: 330), contentMode: .aspectFill, options: options
        ) { result, _ in
            if let result { image = result }
        }
    }
}

struct MediaPreview: View {
    let item: MediaItem
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let player {
                    VideoPlayer(player: player)
                } else if let image {
                    ZoomableImage(image: image).ignoresSafeArea(edges: .bottom)
                } else if failed {
                    ContentUnavailableView("Не удалось открыть", systemImage: "icloud.slash",
                                           description: Text("Возможно, оригинал в iCloud, а сети нет."))
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar { Button("Готово") { dismiss() } }
        }
        .onAppear(perform: load)
        .onDisappear { player?.pause() }
    }

    private func load() {
        guard let asset = PhotoLibrary.asset(item.id) else {
            failed = true
            return
        }
        if item.kind == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { playerItem, _ in
                DispatchQueue.main.async {
                    if let playerItem { player = AVPlayer(playerItem: playerItem) } else { failed = true }
                }
            }
        } else {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: 3600, height: 3600), contentMode: .aspectFit, options: options
            ) { result, _ in
                if let result { image = result } else { failed = true }
            }
        }
    }
}
