import Photos
import SwiftUI

/// Разбор свайпами: вправо оставить, влево удалить. В конце человек перепроверяет отмеченное.
struct SwipeDeckView: View {
    let cleaner: PhotoCleaner
    /// Очередь фиксируется при открытии.
    @State var queue: [MediaItem]
    @State private var index = 0
    @State private var isPaused = false
    /// Решения этого захода: true означает «удалить».
    @State private var session: [String: Bool] = [:]
    @State private var drag: CGSize = .zero
    @State private var isFlying = false
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    /// Второй палец превращает движение в увеличение, такой жест не должен ничего решать.
    @State private var dragStart: CGPoint?
    @State private var isDragBlocked = false
    @State private var video = VideoController()
    @GestureState private var isDragging = false
    @GestureState private var isPinching = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let threshold: CGFloat = 110
    private var isShowingSummary: Bool { isPaused || index >= queue.count }
    private var isZoomed: Bool { zoom > 1.01 }

    var body: some View {
        ZStack {
            if isShowingSummary {
                summary.transition(.opacity)
            } else {
                VStack(spacing: 14) {
                    header.zIndex(1)
                    deck
                    if queue[index].kind == .video { VideoControls(video: video) }
                    if index < 2 {
                        Text(isZoomed ? "Двойное касание вернёт обычный размер" : "Двойное касание увеличивает снимок")
                            .font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    basket
                    controls
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Backdrop())
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.impact, trigger: index)
        .onAppear(perform: loadVideo)
        .onChange(of: index) { loadVideo() }
        .onChange(of: isPaused) { if isPaused { video.pause() } }
        .onDisappear { video.stop() }
    }

    // MARK: Части экрана

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Готово") { finish() }.buttonStyle(SoftButtonStyle())
                Spacer()
                VStack(spacing: 0) {
                    Text("\(index + 1) из \(queue.count)").font(.headline)
                    Text("осталось \(queue.count - index)").font(.subheadline).foregroundStyle(Theme.soft)
                }
                .monospacedDigit()
                Spacer()
                Button { undo() } label: { Label("Вернуть", systemImage: "arrow.uturn.backward") }
                    .buttonStyle(SoftButtonStyle(tint: Theme.amber))
                    .disabled(index == 0 || isFlying)
                    .opacity(index == 0 ? 0.35 : 1)
            }
            ProgressView(value: Double(index), total: Double(max(queue.count, 1))).tint(Theme.aqua)
        }
    }

    private var deck: some View {
        GeometryReader { geo in
            let visible = Array(queue[index..<min(index + 3, queue.count)])
            ZStack {
                ForEach(Array(visible.enumerated()).reversed(), id: \.element.id) { depth, item in
                    let isTop = depth == 0
                    DeckCard(item: item, player: isTop ? video.player(for: item.id) : nil,
                             zoom: isTop ? zoom : 1, pan: isTop ? pan : .zero)
                        .overlay { if isTop { stamps } }
                        .scaleEffect(1 - CGFloat(depth) * 0.05)
                        .offset(y: CGFloat(depth) * 14)
                        .offset(isTop ? CGSize(width: drag.width, height: drag.height * 0.3) : .zero)
                        .rotationEffect(.degrees(isTop && !reduceMotion ? Double(drag.width) / 22 : 0), anchor: .bottom)
                        .transition(.identity)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { toggleZoom() }
            .gesture(dragGesture(in: geo.size).simultaneously(with: pinchGesture(in: geo.size)))
        }
        .padding(.top, 12)
        .padding(.bottom, 24)
        // Повёрнутая карточка не заходит на шапку, но по бокам уезжает за край экрана.
        .mask { Rectangle().padding(.horizontal, -40).padding(.bottom, -40) }
        .onChange(of: isDragging) {
            // Сработает и тогда, когда iOS прервала жест.
            if !isDragging, !isFlying { withAnimation(.spring(duration: 0.35, bounce: 0.35)) { drag = .zero } }
        }
    }

    private var stamps: some View {
        let remove = min(1, max(0, -drag.width / threshold)), keep = min(1, max(0, drag.width / threshold))
        return ZStack {
            wash(Theme.coral).opacity(remove)
            wash(Theme.mint).opacity(keep)
            // Метка стоит с той стороны, которая дольше остаётся на экране.
            stamp("В корзину", "trash", Theme.danger, .white)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).opacity(remove)
            stamp("Оставить", "checkmark", Theme.mint, Theme.night)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).opacity(keep)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func wash(_ color: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return shape.fill(color.opacity(0.22)).overlay(shape.strokeBorder(color, lineWidth: 4))
    }

    private func stamp(_ text: String, _ icon: String, _ color: Color, _ textColor: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.title2.bold())
            .foregroundStyle(textColor)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(color, in: Capsule())
            .padding(24)
    }

    private var basket: some View {
        HStack(spacing: 8) {
            Image(systemName: "trash").foregroundStyle(Theme.coral)
            Text("В корзине \(cleaner.markedCount)")
            if cleaner.markedBytes > 0 {
                Text("освободится \(cleaner.markedBytes.asSize)").foregroundStyle(Theme.mint)
            }
        }
        .font(.headline)
        .contentTransition(.numericText())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { fly(delete: true) } label: { Label("В корзину", systemImage: "arrow.left") }
                .buttonStyle(MainButtonStyle(danger: true, height: 68, radius: 26))
            Button { fly(delete: false) } label: {
                HStack(spacing: 8) { Text("Оставить"); Image(systemName: "arrow.right") }
            }
            .buttonStyle(MainButtonStyle(height: 68, radius: 26))
        }
        .disabled(isFlying)
    }

    private var summary: some View {
        let deleted = session.values.filter { $0 }.count
        return VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.seal.fill").font(.system(size: 64)).foregroundStyle(Theme.main)
            Text(index >= queue.count ? "Всё разобрано" : "Разобрано \(index) из \(queue.count)").font(.title.bold())
            HStack(spacing: 12) {
                tally(deleted, "в корзине", Theme.coral)
                tally(session.count - deleted, "оставлено", Theme.mint)
            }
            Text(deleted > 0
                 ? "Пока ничего не удалено. Посмотрите отмеченное ещё раз и подтвердите."
                 : "Просмотренное больше не будет предлагаться.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.soft)
            Spacer()
            if deleted > 0 {
                Button("Открыть корзину") {
                    cleaner.wantsReview = true
                    dismiss()
                }
                .buttonStyle(MainButtonStyle(danger: true))
            }
            if index < queue.count {
                Button("Продолжить разбор") {
                    withAnimation { isPaused = false }
                    video.play()
                }
                .buttonStyle(MainButtonStyle())
            }
            Button(deleted > 0 ? "Проверю позже" : "Готово") { dismiss() }.buttonStyle(SoftButtonStyle())
        }
    }

    private func tally(_ count: Int, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(tint)
            Text(label).font(.subheadline).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity)
        .panel()
        .accessibilityElement(children: .combine)
    }

    // MARK: Жесты

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                if dragStart != value.startLocation {
                    dragStart = value.startLocation
                    isDragBlocked = false
                    basePan = pan
                }
                if isPinching {
                    isDragBlocked = true
                    drag = .zero
                }
                guard !isDragBlocked, !isFlying else { return }
                if isZoomed {
                    pan = clamp(CGSize(width: basePan.width + value.translation.width,
                                       height: basePan.height + value.translation.height), in: size)
                } else {
                    drag = value.translation
                }
            }
            .onEnded { value in
                dragStart = nil
                guard !isDragBlocked, !isFlying, !isZoomed else { return }
                if value.translation.width < -threshold {
                    fly(delete: true)
                } else if value.translation.width > threshold {
                    fly(delete: false)
                }
            }
    }

    private func pinchGesture(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, state, _ in state = true }
            .onChanged { value in
                guard !isFlying else { return }
                zoom = min(6, max(1, baseZoom * value.magnification))
                pan = clamp(pan, in: size)
            }
            .onEnded { _ in
                baseZoom = zoom
                if !isZoomed { resetZoom() }
            }
    }

    private func clamp(_ offset: CGSize, in size: CGSize) -> CGSize {
        let x = size.width * (zoom - 1) / 2, y = size.height * (zoom - 1) / 2
        return CGSize(width: min(x, max(-x, offset.width)), height: min(y, max(-y, offset.height)))
    }

    private func toggleZoom() {
        withAnimation(.spring(duration: 0.35)) {
            if isZoomed {
                resetZoom()
            } else {
                zoom = 2.5
                baseZoom = 2.5
            }
        }
    }

    private func resetZoom() {
        zoom = 1
        baseZoom = 1
        pan = .zero
        basePan = .zero
    }

    // MARK: Решения

    private func fly(delete: Bool) {
        guard !isFlying, index < queue.count else { return }
        isFlying = true
        let id = queue[index].id
        withAnimation(.easeIn(duration: 0.22)) {
            drag = CGSize(width: delete ? -700 : 700, height: drag.height)
        } completion: {
            cleaner.decide(id, delete: delete)
            session[id] = delete
            resetZoom()
            index += 1
            drag = .zero
            isFlying = false
        }
    }

    private func undo() {
        guard index > 0, !isFlying else { return }
        let id = queue[index - 1].id
        cleaner.undo(id)
        session[id] = nil
        resetZoom()
        withAnimation(.spring(duration: 0.35)) { index -= 1 }
    }

    private func finish() {
        if session.isEmpty { dismiss() } else { withAnimation { isPaused = true } }
    }

    private func loadVideo() {
        video.stop()
        if index < queue.count, queue[index].kind == .video { video.load(queue[index].id) }
    }
}

private struct DeckCard: View {
    let item: MediaItem
    let player: AVPlayer?
    let zoom: CGFloat
    let pan: CGSize
    @State private var image: UIImage?
    @State private var isSharp = false

    var body: some View {
        ZStack {
            ZStack {
                if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() }
                if let player { PlayerLayer(player: player) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(zoom)
            .offset(pan)
        }
        .background(Theme.panel)
        .overlay(alignment: .bottomLeading) {
            if zoom <= 1.01 {
                Text(caption)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(14)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
        .onAppear { load(CGSize(width: 1200, height: 1800)) }
        .onChange(of: zoom > 1.01) {
            // При увеличении нужен более чёткий снимок.
            guard zoom > 1.01, !isSharp, item.kind == .photo else { return }
            isSharp = true
            load(CGSize(width: 3600, height: 3600))
        }
    }

    private var caption: String {
        var parts: [String] = []
        if let date = item.createdAt { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
        if item.bytes > 0 { parts.append(item.bytes.asSize) }
        if item.isFavorite { parts.append("избранное") }
        return parts.joined(separator: ", ")
    }

    private func load(_ size: CGSize) {
        guard let asset = PhotoLibrary.knownAsset(item.id) else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = image == nil ? .opportunistic : .highQualityFormat
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { result, _ in
            guard let result else { return }
            // Поздний ответ с мелкой картинкой не должен заменить чёткую.
            if let image, image.size.width * image.scale > result.size.width * result.scale { return }
            image = result
        }
    }
}
