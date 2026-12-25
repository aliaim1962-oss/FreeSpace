import Observation
import SwiftUI

/// Прокрутка главного экрана. Отдельно от экрана, чтобы на каждый кадр перерисовывалась только шапка.
@MainActor
@Observable
final class HeroScroll { var offset = 0.0 }

/// Большое кольцо памяти, которое при прокрутке сжимается в панель с полосой.
struct StorageHero: View {
    let scroll: HeroScroll
    let width: Double
    /// Ход проверки. nil: показать память.
    let scan: Double?
    /// Сколько можно освободить. nil: ещё не проверяли.
    let extra: Int64?
    @State private var storage: DeviceStorage?
    @State private var used = 0.0
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gauge: StorageGauge {
        StorageGauge(used: storage?.used ?? 0, total: storage?.total ?? 0, extra: extra ?? 0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if reduceMotion {
                // Без перелёта: большое кольцо уходит вместе со страницей, потом появляется панель.
                let isPinned = scroll.offset > HeroLayout.distance(width) * 0.75
                stage(HeroLayout(width: width, offset: 0))
                    .offset(y: -max(0, scroll.offset))
                    .opacity(1 - min(1, max(0, scroll.offset / (HeroLayout.distance(width) * 0.6))))
                stage(HeroLayout(width: width, offset: .infinity))
                    .opacity(isPinned ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: isPinned)
            } else {
                stage(HeroLayout(width: width, offset: scroll.offset))
            }
        }
        .frame(width: width, height: HeroLayout.expandedHeight(width), alignment: .top)
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(reduceMotion ? nil : .smooth(duration: 0.9), value: scan)
        .onAppear(perform: update)
        .onChange(of: phase) { update() }
        .onChange(of: scan == nil) { update() }
        .onChange(of: extra) { update() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .allowsHitTesting(false)
    }

    private func stage(_ layout: HeroLayout) -> some View {
        ZStack(alignment: .topLeading) {
            panel(layout).opacity(layout.panelOpacity)
            legend
                .frame(width: width)
                .offset(y: HeroLayout.expandedHeight(width) - 34 - layout.progress * HeroLayout.distance(width))
                .opacity(layout.captionOpacity)
            ring(layout)
                .frame(width: layout.ring, height: layout.ring)
                .position(x: layout.centerX, y: layout.centerY)
        }
        .frame(width: width, height: HeroLayout.expandedHeight(width), alignment: .topLeading)
    }

    // MARK: Кольцо

    private func ring(_ layout: HeroLayout) -> some View {
        ZStack {
            TickRing(progress: scan ?? used, extra: scan == nil ? gauge.extraTicks : 0,
                     isActive: scan != nil && !reduceMotion)
            percent
                .font(.system(size: layout.percentSize, weight: .bold))
                .offset(y: -layout.ring * 0.09 * (1 - layout.progress))
            VStack(spacing: 0) {
                if scan != nil {
                    Text("проверяю").font(.title3).foregroundStyle(Theme.soft)
                } else if let storage {
                    Text("\(storage.used.asSize) занято").font(.title2.weight(.semibold))
                    Text("из \(storage.total.asSize)").font(.body).foregroundStyle(Theme.soft)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: HeroLayout.bigRing(width) * 0.62)
            .offset(y: HeroLayout.bigRing(width) * 0.15)
            .opacity(layout.captionOpacity)
        }
    }

    @ViewBuilder private var percent: some View {
        if let scan {
            RollingPercent(value: scan)
        } else if storage != nil {
            RollingPercent(value: gauge.usedFraction)
        }
    }

    private var legend: some View {
        HStack(spacing: 24) {
            if scan == nil, let storage {
                if let extra, extra > 0 { mark("Лишнее \(extra.asSize)", Theme.mint, Theme.mint) }
                mark("Свободно \(storage.free.asSize)", Theme.idle, Theme.soft)
            }
        }
        .font(.callout.weight(.medium))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 16)
    }

    private func mark(_ text: String, _ dot: Color, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(dot).frame(width: 10, height: 10)
            Text(text).foregroundStyle(color)
        }
    }

    // MARK: Панель

    private func panel(_ layout: HeroLayout) -> some View {
        let full = width - 32
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack(alignment: .topLeading) {
            shape.fill(Theme.panel)
            details(width: full - 114, fill: layout.barFill)
                .offset(x: layout.centerX + layout.ring / 2 - 2, y: 15)
                .opacity(layout.detailsOpacity)
        }
        .frame(width: full, height: HeroLayout.panelHeight, alignment: .topLeading)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.line))
        .padding(.leading, 16)
    }

    @ViewBuilder private func details(width: Double, fill: Double) -> some View {
        if let scan {
            VStack(alignment: .leading, spacing: 10) {
                Text("Проверяю медиатеку").font(.headline)
                ProgressView(value: min(1, max(0, scan))).tint(Theme.aqua)
            }
            .frame(width: width, height: HeroLayout.panelHeight - 30)
        } else if let storage {
            VStack(alignment: .leading, spacing: 12) {
                bar(gauge.bar(width: width * fill))
                HStack(spacing: 6) {
                    column("Занято", storage.used, Theme.used, .leading)
                    Spacer(minLength: 0)
                    if let extra, extra > 0 {
                        column("Лишнее", extra, Theme.mint, .center)
                        Spacer(minLength: 0)
                    }
                    column("Свободно", storage.free, Theme.soft, .trailing)
                }
            }
            .frame(width: width, alignment: .leading)
        }
    }

    /// Ползунок только показывает границу свободного места, двигать его нельзя.
    private func bar(_ parts: StorageGauge.Bar) -> some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [Theme.blue, Theme.sky], startPoint: .leading, endPoint: .trailing)
                .frame(width: parts.used)
            Theme.mint.frame(width: parts.extra)
                .overlay(alignment: .leading) { Theme.panel.frame(width: 2) }
            Theme.idle.frame(width: parts.free)
        }
        .frame(height: 14)
        .clipShape(Capsule())
        .overlay(alignment: .leading) {
            Circle()
                .fill(.white)
                .overlay(Circle().strokeBorder(Theme.sky, lineWidth: 5))
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                .offset(x: max(0, parts.used + parts.extra - 11))
        }
        .frame(height: 22)
    }

    private func column(_ title: String, _ bytes: Int64, _ tint: Color, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(tint)
            Text(bytes.asSize).font(.system(size: 15, weight: .bold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    // MARK: Данные

    private var spoken: String {
        if let scan { return "Проверка медиатеки, \(Int(scan * 100)) процентов" }
        guard let storage else { return "Память iPhone" }
        var parts = ["Занято \(storage.used.asSize) из \(storage.total.asSize)"]
        if let extra, extra > 0 { parts.append("лишнее \(extra.asSize)") }
        parts.append("свободно \(storage.free.asSize)")
        return parts.joined(separator: ", ")
    }

    private func update() {
        storage = .current()
        withAnimation(reduceMotion ? nil : .smooth(duration: 1.2)) {
            used = Double(gauge.usedTicks) / Double(StorageGauge.tickCount)
        }
    }
}
