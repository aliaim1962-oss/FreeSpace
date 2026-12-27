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

    func summary(_ count: Int) -> String {
        switch self {
        case .similar: Plural.ru(count, "лишний кадр", "лишних кадра", "лишних кадров")
        case .duplicates: Plural.ru(count, "копия", "копии", "копий")
        case .screenshots: Plural.ru(count, "снимок экрана", "снимка экрана", "снимков экрана")
        case .recordings: "\(count) видео"
        case .videos: "\(count) видео больше 100 МБ"
        }
    }

    var tint: Color {
        switch self {
        case .similar: Color(red: 0.7, green: 0.63, blue: 1)
        case .duplicates: Theme.aqua
        case .screenshots: Theme.amber
        case .recordings: Theme.rose
        case .videos: Theme.blue
        }
    }
}

struct PhotosView: View {
    let cleaner: PhotoCleaner
    @Environment(Navigator.self) private var navigator
    @State private var scroll = HeroScroll()
    @State private var isShowingHelp = false
    @State private var storage: DeviceStorage?
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var navigator = navigator
        let parts = cleaner.state == .ready ? cleaner.found : []
        let found: Int64? = cleaner.state == .ready ? parts.reduce(0) { $0 + $1.bytes } : nil
        NavigationStack(path: $navigator.photoPath) {
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    ScrollView {
                        VStack(spacing: 14) {
                            switch cleaner.state {
                            case .idle: intro
                            case .denied: denied
                            case .scanning(let stage, let detail, _): scanning(stage, detail)
                            case .ready: results(found ?? 0, parts)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, HeroLayout.expandedHeight(geo.size.width))
                        .padding(.bottom, 28)
                        .animation(.spring(duration: 0.5), value: cleaner.state == .ready)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("main")).minY } action: { scroll.offset = -$0 }
                    }
                    .scrollIndicators(.hidden)
                    // Под закреплённой шапкой содержимое растворяется, а не просвечивает.
                    .mask {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: HeroLayout.pinnedHeight - 8)
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8)
                            Color.black
                        }
                        .padding(.bottom, -200)
                    }
                    StorageHero(scroll: scroll, width: geo.size.width, scan: scanFraction, extra: found, storage: storage)
                }
                .coordinateSpace(.named("main"))
            }
            .onAppear { storage = .current() }
            .onChange(of: phase) { storage = .current() }
            .onChange(of: found) { storage = .current() }
            .background(Backdrop())
            .screenTitle("FreeSpace")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                if cleaner.state == .ready {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await cleaner.scan() } } label: { Image(systemName: "arrow.clockwise") }
                            .accessibilityLabel("Проверить заново")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isShowingHelp = true } label: { Image(systemName: "questionmark") }
                        .accessibilityLabel("Как это работает")
                }
            }
            .navigationDestination(for: PhotoRoute.self) { route in
                switch route {
                case .category(let category) where category.isGrouped: MediaGroupsView(cleaner: cleaner, category: category)
                case .category(let category): MediaGridView(cleaner: cleaner, category: category)
                case .swipes: SwipeHubView(cleaner: cleaner)
                case .compress: CompressListView(cleaner: cleaner)
                }
            }
        }
        .sheet(isPresented: $isShowingHelp) { OnboardingView { isShowingHelp = false } }
    }

    private var scanFraction: Double? {
        if case .scanning(_, _, let fraction) = cleaner.state { fraction } else { nil }
    }

    private var intro: some View {
        VStack(spacing: 16) {
            Text("Найду лишнее, решаете вы").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Копии, похожие снимки, скриншоты, записи экрана и большие видео. Всё проверяется на iPhone и никуда не отправляется.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.soft)
            Button("Проверить медиатеку") { Task { await cleaner.scan() } }.buttonStyle(MainButtonStyle())
        }
        .panel(padding: 20)
    }

    private var denied: some View {
        VStack(spacing: 14) {
            Text("Нет доступа к фото").font(.title3.bold())
            Text("Откройте настройки и разрешите полный доступ.").foregroundStyle(Theme.soft)
            settingsButton
            Button("Проверить снова") { Task { await cleaner.scan() } }.buttonStyle(MainButtonStyle())
        }
        .panel(padding: 20)
    }

    private func scanning(_ stage: ScanStage, _ detail: String) -> some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(ScanStage.allCases, id: \.self) { item in
                    let isDone = item < stage || scanFraction == 1
                    let isCurrent = item == stage && !isDone
                    HStack(spacing: 12) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "circle.dotted" : "circle"))
                            .font(.title3)
                            .foregroundStyle(isDone ? Theme.mint : (isCurrent ? Theme.aqua : Color.white.opacity(0.3)))
                            .contentTransition(.symbolEffect(.replace))
                        Text(item.title).fontWeight(isCurrent ? .semibold : .regular)
                        Spacer()
                        if isCurrent { Text(detail).font(.subheadline).monospacedDigit().foregroundStyle(Theme.soft) }
                    }
                    .opacity(isDone || isCurrent ? 1 : 0.5)
                }
            }
            .animation(.smooth(duration: 0.4), value: stage)
            .panel(padding: 20)
            Button("Остановить") { cleaner.cancelScan() }.buttonStyle(SoftButtonStyle())
        }
    }

    @ViewBuilder private func results(_ found: Int64, _ parts: [(category: PhotoCleaner.Category, bytes: Int64)]) -> some View {
        let sections = self.sections
        if let storage, cleaner.usage.total > 0 {
            StorageCard(used: storage.used, media: cleaner.usage, extra: parts, isLimited: cleaner.isLimited)
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(found > 0 ? "Можно освободить \(found.asSize)" : "Лишнего не нашлось")
                .font(.title2.bold()).contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            Text("Удалится только то, что вы подтвердите.").font(.callout).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if cleaner.isLimited {
            VStack(alignment: .leading, spacing: 10) {
                Text("Открыт доступ только к части снимков, остальные не проверены.")
                settingsButton
            }
            .panel()
        }
        VStack(spacing: 10) {
            if let first = sections.first, first.bytes > 0 { WideCategoryCard(section: first) }
            let blocks = Array(sections.drop { $0.id == sections[0].id && $0.bytes > 0 })
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: blocks.count, by: 2)), id: \.self) { row in
                    GridRow {
                        ForEach(blocks[row..<min(row + 2, blocks.count)]) { CategoryBlock(section: $0) }
                    }
                }
            }
            swipeCard
            if cleaner.reviewedCount > 0 { reviewedCard }
        }
        heading("Освободить, не удаляя")
        compressCard
        Text("Проверено снимков и видео: \(cleaner.itemCount). Если фото хранятся в iCloud с оптимизацией, на iPhone освободится меньше, чем показано.")
            .font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
    }

    /// Самые большие разделы первыми.
    private var sections: [CategorySection] {
        PhotoCleaner.Category.allCases.map { category in
            let items = cleaner.candidates(category)
            return CategorySection(category: category, count: items.count, bytes: items.reduce(0) { $0 + $1.bytes },
                                   covers: Array(items.prefix(3)))
        }
        .sorted { $0.bytes > $1.bytes }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6).padding(.bottom, -8)
            .accessibilityAddTraits(.isHeader)
    }

    /// Рядом с разделами, потому что просмотренное пропадает именно из них.
    private var reviewedCard: some View {
        Button { withAnimation { cleaner.showReviewedAgain() } } label: {
            HStack(spacing: 14) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.title3)
                    .foregroundStyle(Theme.amber)
                    .frame(width: 48, height: 48)
                    .background(Theme.amber.opacity(0.16), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Вернуть просмотренные").font(.headline)
                    Text("Уже просмотрено: \(cleaner.reviewedCount). Покажу их снова").font(.subheadline).foregroundStyle(Theme.soft)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .panel()
        }
        .buttonStyle(CardPress())
    }

    private var compressCard: some View {
        let saving = cleaner.compressible(.light).reduce(0) { $0 + $1.saving }
        return NavigationLink(value: PhotoRoute.compress) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.title3)
                    .foregroundStyle(Theme.mint)
                    .frame(width: 48, height: 48)
                    .background(Theme.mint.opacity(0.16), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Сжать видео").font(.headline)
                    Text(saving > 0 ? "Освободит около \(saving.asSize)" : "Видео остаются, места занимают меньше")
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.soft)
            }
            .foregroundStyle(.white)
            .panel()
        }
        .buttonStyle(CardPress())
    }

    private var swipeCard: some View {
        NavigationLink(value: PhotoRoute.swipes) {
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

private struct CategorySection: Identifiable {
    let category: PhotoCleaner.Category
    let count: Int
    let bytes: Int64
    let covers: [MediaItem]
    var id: String { category.id }
}

/// Раздел, где можно освободить больше всего.
private struct WideCategoryCard: View {
    let section: CategorySection

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        NavigationLink(value: PhotoRoute.category(section.category)) {
            HStack(spacing: 2) {
                ForEach(section.covers) { item in
                    Color.clear.overlay { Thumbnail(id: item.id) }.clipped()
                }
            }
            .frame(minHeight: 150)
            .overlay {
                LinearGradient(stops: [.init(color: Theme.night.opacity(0), location: 0.25),
                                       .init(color: Theme.night.opacity(0.92), location: 0.72)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(section.category.title).font(.title3.bold())
                        Text(section.category.summary(section.count)).font(.subheadline)
                    }
                    Spacer(minLength: 8)
                    Text(section.bytes.asSize).font(.title2.bold()).contentTransition(.numericText())
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .foregroundStyle(.white)
            .background(Theme.night)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.14)))
            .contentShape(shape)
        }
        .buttonStyle(CardPress())
    }
}

private struct CategoryBlock: View {
    let section: CategorySection

    private var isEmpty: Bool { section.count == 0 }

    var body: some View {
        NavigationLink(value: PhotoRoute.category(section.category)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    covers
                    Spacer(minLength: 6)
                    if !isEmpty {
                        Text(section.bytes.asSize).font(.title3.bold()).foregroundStyle(section.category.tint)
                            .contentTransition(.numericText())
                    }
                }
                Spacer(minLength: 14)
                Text(section.category.title).font(.headline)
                Text(isEmpty ? "Разбирать нечего" : section.category.summary(section.count))
                    .font(.subheadline).foregroundStyle(Theme.soft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(.white)
            .frame(minHeight: 104)
            .panel(padding: 14)
            .opacity(isEmpty ? 0.6 : 1)
        }
        .buttonStyle(CardPress())
        .disabled(isEmpty)
    }

    @ViewBuilder private var covers: some View {
        if isEmpty {
            Image(systemName: section.category.icon).font(.title2).foregroundStyle(section.category.tint)
                .frame(width: 46, height: 46)
        } else {
            HStack(spacing: -20) {
                ForEach(section.covers.prefix(2)) { item in
                    let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                    Thumbnail(id: item.id)
                        .frame(width: 46, height: 46)
                        .clipShape(shape)
                        .background(shape.inset(by: -2).fill(Theme.panel))
                }
            }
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
