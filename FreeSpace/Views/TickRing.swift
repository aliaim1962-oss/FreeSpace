import SwiftUI

/// Кольцо из одинаковых делений. На 100% замыкается без шва: деления стоят через равный угол,
/// а цвет меняется зеркально слева и справа.
struct TickRing: View, Animatable {
    var progress: Double
    /// Сколько последних зажжённых делений показать зелёными: это лишнее.
    var extra = 0
    /// Во время проверки по зажжённым делениям бежит мягкая волна.
    var isActive = false

    private static let count = StorageGauge.tickCount

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        TimelineView(.animation(paused: !isActive)) { timeline in
            Canvas { context, size in
                draw(context, size, time: isActive ? timeline.date.timeIntervalSinceReferenceDate : nil)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize, time: Double?) {
        let outer = min(size.width, size.height) / 2
        let length = outer * 0.18, thickness = outer * 0.038
        let head = progress * Double(Self.count)
        for i in 0..<Self.count {
            // Деление разгорается постепенно, а не щёлкает.
            let lit = min(1, max(0, head - Double(i)))
            var grow = 0.0
            if let time {
                // Последние зажжённые деления чуть длиннее. К 100% эффект исчезает, и кольцо ровное.
                let behind = head - Double(i)
                if behind > 0 { grow = max(0, 1 - behind / 9) * min(1, (1 - progress) * 8) }
                grow += 0.18 * (0.5 + 0.5 * sin(Double(i) * 2 * .pi * 3 / Double(Self.count) - time * 3))
            }
            var tick = context
            tick.translateBy(x: size.width / 2, y: size.height / 2)
            tick.rotate(by: .degrees(Double(i) * 360 / Double(Self.count)))
            let shape = Path(roundedRect: CGRect(x: -thickness / 2, y: -outer, width: thickness,
                                                 height: length + outer * 0.1 * grow * lit),
                             cornerRadius: thickness / 2)
            tick.fill(shape, with: .color(.white.opacity(0.18)))
            guard lit > 0 else { continue }
            let isExtra = i >= Int(head.rounded()) - extra
            tick.fill(shape, with: .color((isExtra ? Theme.mint : color(i)).opacity(lit)))
        }
    }

    /// Синий сверху, бирюзовый снизу, одинаково с обеих сторон.
    private func color(_ i: Int) -> Color {
        let mix = (1 - cos(Double(i) * 2 * .pi / Double(Self.count))) / 2
        return Color(red: 0.25 + 0.05 * mix, green: 0.5 + 0.4 * mix, blue: 1 - 0.14 * mix)
    }
}

/// Число, которое плавно докручивается до нового значения.
struct RollingPercent: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int((min(1, max(0, value)) * 100).rounded()))%").monospacedDigit()
    }
}
