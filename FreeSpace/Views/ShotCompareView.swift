import Photos
import SwiftUI

extension ShotQuality.Reason {
    var title: String {
        switch self {
        case .chosen: "Лучший выбрали вы"
        case .favorite: "Он в избранном"
        case .edited: "Вы его редактировали"
        case .resolution: "Самый большой размер"
        case .eyes: "Глаза открыты"
        case .face: "Удачнее лицо"
        case .sharpness: "Самый резкий"
        case .light: "Удачнее свет"
        case .alike: "Кадры почти одинаковы"
        }
    }
}

/// Похожие кадры крупно, один за другим. Здесь можно назвать лучшим другой кадр.
struct ShotCompareView: View {
    let cleaner: PhotoCleaner
    let groupID: String
    @State var current: String
    @Environment(\.dismiss) private var dismiss

    private var group: MediaGroup? { cleaner.groups[.similar]?.first { $0.id == groupID } }

    var body: some View {
        NavigationStack {
            if let group {
                // Порядок съёмки не меняется, когда человек выбирает другой кадр.
                let shots = group.items.sorted { ($0.createdAt ?? .distantPast, $0.id) < ($1.createdAt ?? .distantPast, $1.id) }
                let isBest = current == group.keeper.id
                VStack(spacing: 14) {
                    TabView(selection: $current) {
                        ForEach(shots) { ShotPage(item: $0).tag($0.id) }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    VStack(spacing: 12) {
                        Text(isBest ? group.reason?.title ?? "Лучший кадр" : "Листайте, чтобы сравнить")
                            .font(.headline).foregroundStyle(isBest ? Theme.mint : Theme.soft)
                        if isBest {
                            Label("Этот кадр останется", systemImage: "checkmark.circle.fill")
                                .font(.headline).foregroundStyle(Theme.soft).frame(minHeight: 54)
                        } else {
                            Button("Сделать лучшим") {
                                withAnimation { cleaner.chooseBest(current, in: group) }
                            }
                            .buttonStyle(MainButtonStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .navigationTitle("\((shots.firstIndex { $0.id == current } ?? 0) + 1) из \(shots.count)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Готово") { dismiss() } }
                .background(Backdrop())
                .sensoryFeedback(.selection, trigger: group.keeper.id)
            }
        }
        .preferredColorScheme(.dark)
        .fontDesign(.rounded)
    }
}

/// Держит в памяти только кадры рядом с открытым.
private struct ShotPage: View {
    let item: MediaItem
    @State private var image: UIImage?
    @State private var failed = false
    @State private var request: PHImageRequestID?

    var body: some View {
        Group {
            if let image {
                ZoomableImage(image: image)
            } else if failed {
                ContentUnavailableView("Не удалось открыть", systemImage: "icloud.slash",
                                       description: Text("Возможно, оригинал в iCloud, а сети нет."))
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: load)
        .onDisappear {
            if let request { PHImageManager.default().cancelImageRequest(request) }
            request = nil
            image = nil
        }
    }

    private func load() {
        guard request == nil else { return }
        guard let asset = PhotoLibrary.knownAsset(item.id) else {
            failed = true
            return
        }
        failed = false
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        request = PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 2400, height: 2400), contentMode: .aspectFit, options: options
        ) { result, info in
            if info?[PHImageCancelledKey] as? Bool == true { return }
            if let result { image = result } else { failed = true }
        }
    }
}
