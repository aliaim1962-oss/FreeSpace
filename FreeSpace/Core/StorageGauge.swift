/// Делит кольцо и полосу памяти на занятое, лишнее и свободное.
struct StorageGauge: Equatable, Sendable {
    static let tickCount = 72
    /// Лишнего обычно меньше одного деления, а увидеть его нужно.
    private static let minExtraTicks = 3

    let usedFraction: Double
    let extraFraction: Double

    init(used: Int64, total: Int64, extra: Int64) {
        guard total > 0 else {
            usedFraction = 0
            extraFraction = 0
            return
        }
        usedFraction = min(1, max(0, Double(used) / Double(total)))
        extraFraction = min(usedFraction, max(0, Double(extra) / Double(total)))
    }

    /// Сколько делений занято вместе с лишним.
    var usedTicks: Int { Self.ticks(usedFraction) }

    /// Последние из занятых делений. Больше занятого не бывает.
    var extraTicks: Int {
        extraFraction > 0 ? min(usedTicks, max(Self.minExtraTicks, Self.ticks(extraFraction))) : 0
    }

    private static func ticks(_ fraction: Double) -> Int {
        fraction > 0 ? max(1, Int((fraction * Double(tickCount)).rounded())) : 0
    }

    struct Bar: Equatable, Sendable {
        let used: Double, extra: Double, free: Double
    }

    /// Ширина частей полосы. Узкие части чуть шире настоящих, чтобы ползунок не закрыл их.
    func bar(width: Double, minExtra: Double = 24, minFree: Double = 30) -> Bar {
        let width = max(0, width)
        let extra = extraFraction > 0 ? min(width / 3, max(minExtra, width * extraFraction)) : 0
        let free = min(width - extra, max(min(minFree, width / 3), width * (1 - usedFraction)))
        return Bar(used: width - extra - free, extra: extra, free: free)
    }
}

/// Где стоит кольцо главного экрана, когда человек листает вниз. Отсчёт от низа заголовка.
struct HeroLayout: Equatable, Sendable {
    static let panelHeight = 100.0
    /// Высота закреплённой шапки вместе с отступом.
    static let pinnedHeight = 110.0
    private static let smallRing = 72.0

    /// 0: большое кольцо, 1: маленькое в панели.
    let progress: Double
    let ring: Double
    let centerX: Double
    let centerY: Double
    let percentSize: Double

    init(width: Double, offset: Double) {
        let big = Self.bigRing(width)
        let p = min(1, max(0, offset / Self.distance(width)))
        progress = p
        ring = big + (Self.smallRing - big) * p
        centerX = width / 2 + (64 - width / 2) * p
        centerY = big / 2 + (Self.panelHeight / 2 - big / 2) * p
        percentSize = big / 4 + (20 - big / 4) * p
    }

    static func bigRing(_ width: Double) -> Double { min(320, max(200, width - 56)) }
    static func expandedHeight(_ width: Double) -> Double { bigRing(width) + 52 }
    /// Столько нужно пролистать, чтобы кольцо стало маленьким.
    static func distance(_ width: Double) -> Double { expandedHeight(width) - pinnedHeight }

    var captionOpacity: Double { fade(from: 0, to: 0.33, reversed: true) }
    var panelOpacity: Double { fade(from: 0.55, to: 0.9) }
    var detailsOpacity: Double { fade(from: 0.6, to: 0.95) }
    var barFill: Double { fade(from: 0.45, to: 1) }

    private func fade(from a: Double, to b: Double, reversed: Bool = false) -> Double {
        let value = min(1, max(0, (progress - a) / (b - a)))
        return reversed ? 1 - value : value
    }
}
