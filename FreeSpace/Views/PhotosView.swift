import SwiftUI

extension ScanStage {
    var title: String {
        switch self {
        case .read: "Читаю медиатеку"
        case .compare: "Сверяю копии"
        case .similar: "Ищу похожие снимки"
        case .best: "Выбираю лучшие кадры"
        }
    }
}

extension PhotoCleaner.Category {
    var title: String {
        switch self {
        case .similar: "Похожие снимки"
        case .duplicates: "Точные копии"
        case .screenshots: "Скриншоты"
        case .recordings: "Записи экрана"
        case .videos: "Большие видео"
        }
    }

    var icon: String {
        switch self {
        case .similar: "photo.stack.fill"
        case .duplicates: "square.on.square.fill"
        case .screenshots: "camera.viewfinder"
        case .recordings: "record.circle"
        case .videos: "video.fill"
        }
    }

    var hint: String {
        switch self {
        case .similar: "Почти одинаковые кадры"
        case .duplicates: "Один и тот же файл"
        case .screenshots: "Снимки экрана"
        case .recordings: "Видео с экрана"
        case .videos: "Больше 100 МБ"
        }
    }

    var tint: Color {
        switch self {
        case .similar: Theme.violet
        case .duplicates: Theme.aqua
        case .screenshots: Theme.amber
        case .recordings: Theme.coral
        case .videos: Theme.blue
        }
    }
}

struct PhotosView: View {
    @Bindable var cleaner: PhotoCleaner
    @State private var outcome: CleanOutcome?
    @State private var isShowingHelp = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    StorageRing(scan: scanFraction)
                    switch cleaner.state {
                    case .idle: intro
                    case .denied: denied
                    case .scanning(let stage, let detail, let fraction): scanning(stage, detail, fraction)
                    case .ready: results
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .animation(.spring(duration: 0.5), value: cleaner.state == .ready)
            }
            .background(Backdrop())
            .navigationTitle("FreeSpace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                Button { isShowingHelp = true } label: { Image(systemName: "questionmark") }
                    .accessibilityLabel("Как это работает")
            }
            .trashBar(cleaner)
            .navigationDestination(for: PhotoCleaner.Category.self) { category in
                if category.isGrouped {
                    MediaGroupsView(cleaner: cleaner, category: category)
                } else {
                    MediaGridView(cleaner: cleaner, category: category)
                }
            }
        }
        .sheet(isPresented: $cleaner.isReviewing) {
            outcome = cleaner.outcome
            cleaner.outcome = nil
        } content: {
            MediaReviewView(cleaner: cleaner)
        }
        .sheet(isPresented: $isShowingHelp) { OnboardingView { isShowingHelp = false } }
        .fullScreenCover(item: $outcome) { OutcomeView(outcome: $0) }
    }

    private var scanFraction: Double? {
        if case .scanning(_, _, let fraction) = cleaner.state { fraction } else { nil }
    }

    private var intro: some View {
        VStack(spacing: 16) {
            Text("Найду лишнее, решаете вы").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Копии, похожие снимки, скриншоты, записи экрана и большие видео. Всё проверяется на iPhone и никуда не отправляется.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Проверить медиатеку") { Task { await cleaner.scan() } }.buttonStyle(MainButtonStyle())
        }
        .panel(padding: 20)
    }

    private var denied: some View {
        VStack(spacing: 14) {
            Text("Нет доступа к фото").font(.title3.bold())
            Text("Откройте настройки и разрешите полный доступ.").foregroundStyle(.secondary)
            settingsButton
            Button("Проверить снова") { Task { await cleaner.scan() } }.buttonStyle(MainButtonStyle())
        }
        .panel(padding: 20)
    }

    private func scanning(_ stage: ScanStage, _ detail: String, _ fraction: Double) -> some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(ScanStage.allCases, id: \.self) { item in
                    let isDone = item < stage || fraction >= 1
                    let isCurrent = item == stage && !isDone
                    HStack(spacing: 12) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "circle.dotted" : "circle"))
                            .font(.title3)
                            .foregroundStyle(isDone ? Theme.mint : (isCurrent ? Theme.aqua : Color.white.opacity(0.3)))
                            .contentTransition(.symbolEffect(.replace))
                        Text(item.title).fontWeight(isCurrent ? .semibold : .regular)
                        Spacer()
                        if isCurrent { Text(detail).font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
                    }
                    .opacity(isDone || isCurrent ? 1 : 0.5)
                }
            }
            .animation(.smooth(duration: 0.4), value: stage)
            .panel(padding: 20)
            Button("Остановить") { cleaner.cancelScan() }.buttonStyle(SoftButtonStyle())
        }
    }

    @ViewBuilder private var results: some View {
        VStack(spacing: 4) {
            Text("Найдено на \(cleaner.foundBytes.asSize)")
                .font(.title.bold()).contentTransition(.numericText())
            Text("Проверено снимков и видео: \(cleaner.itemCount). Удалится только то, что вы подтвердите в корзине.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        if cleaner.isLimited {
            VStack(alignment: .leading, spacing: 10) {
                Text("Открыт доступ только к части снимков, остальные не проверены.")
                settingsButton
            }
            .panel()
        }
        heading("Просмотреть всё самому")
        swipeCard
        heading("Приложение нашло")
        CategoryCard(cleaner: cleaner, category: .similar, isWide: true)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach([PhotoCleaner.Category.duplicates, .screenshots, .recordings, .videos]) {
                CategoryCard(cleaner: cleaner, category: $0)
            }
        }
        heading("Освободить, не удаляя")
        compressCard
        HStack {
            Button("Проверить заново") { Task { await cleaner.scan() } }.buttonStyle(SoftButtonStyle())
            if cleaner.hasReviewed {
                Button("Вернуть просмотренные") { withAnimation { cleaner.showReviewedAgain() } }
                    .buttonStyle(SoftButtonStyle(tint: Theme.amber))
            }
        }
        Text("Если фото хранятся в iCloud с оптимизацией, на iPhone освободится меньше, чем показано.")
            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6).padding(.bottom, -8)
            .accessibilityAddTraits(.isHeader)
    }

    private var compressCard: some View {
        let saving = cleaner.compressible(.light).reduce(0) { $0 + $1.saving }
        return NavigationLink {
            CompressListView(cleaner: cleaner)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.title3)
                    .foregroundStyle(Theme.mint)
                    .frame(width: 48, height: 48)
                    .background(Theme.mint.opacity(0.16), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Сжать видео").font(.headline)
                    Text(saving > 0 ? "Освободит около \(saving.asSize) почти без потерь" : "Видео остаются, места занимают меньше")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .foregroundStyle(.white)
            .panel()
        }
        .buttonStyle(CardPress())
    }

    private var swipeCard: some View {
        NavigationLink {
            SwipeHubView(cleaner: cleaner)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "hand.draw.fill").font(.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Разобрать свайпами").font(.title3.bold())
                    Text(cleaner.library.isEmpty ? "Всё разобрано" : "Осталось фото и видео: \(cleaner.library.count)")
                        .font(.subheadline).opacity(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.headline)
            }
            .foregroundStyle(Theme.night)
            .padding(18)
            .background(Theme.main, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(CardPress())
    }

    private var settingsButton: some View {
        Button("Открыть настройки") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(SoftButtonStyle())
    }
}

extension View {
    func trashBar(_ cleaner: PhotoCleaner) -> some View {
        safeAreaInset(edge: .bottom) {
            TrashBar(count: cleaner.markedCount, bytes: cleaner.markedBytes) { cleaner.isReviewing = true }
                .animation(.spring(duration: 0.4), value: cleaner.markedCount)
        }
    }
}

/// Карточка раздела с веером из настоящих снимков.
private struct CategoryCard: View {
    let cleaner: PhotoCleaner
    let category: PhotoCleaner.Category
    var isWide = false

    var body: some View {
        let found = cleaner.candidates(category)
        NavigationLink(value: category) {
            Group {
                if isWide {
                    HStack {
                        texts(found)
                        Spacer(minLength: 8)
                        fan(found, size: 84)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        fan(found, size: 58)
                        texts(found)
                    }
                    .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
                }
            }
            .panel()
            .overlay(alignment: .topTrailing) {
                Circle().fill(category.tint).frame(width: 8, height: 8).padding(16).opacity(found.isEmpty || isWide ? 0 : 1)
            }
            .opacity(found.isEmpty ? 0.55 : 1)
        }
        .buttonStyle(CardPress())
        .disabled(found.isEmpty)
    }

    private func texts(_ found: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(category.title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            Text(category.hint).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            if found.isEmpty {
                Text("Разбирать нечего").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("\(found.count)").font(.title.bold()).foregroundStyle(category.tint)
                    .contentTransition(.numericText())
                Text(found.reduce(0) { $0 + $1.bytes }.asSize).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder private func fan(_ found: [MediaItem], size: CGFloat) -> some View {
        if found.isEmpty {
            Image(systemName: category.icon).font(.system(size: size * 0.45)).foregroundStyle(category.tint)
                .frame(width: size, height: size)
        } else {
            let top = Array(found.prefix(3))
            ZStack {
                ForEach(Array(top.enumerated()).reversed(), id: \.element.id) { i, item in
                    Thumbnail(id: item.id)
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous).strokeBorder(.white.opacity(0.25)))
                        .rotationEffect(.degrees(Double(i) * 9))
                        .offset(x: CGFloat(i) * size * 0.28)
                }
            }
            .padding(.trailing, CGFloat(top.count - 1) * size * 0.28 + 6)
        }
    }
}

private struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}
