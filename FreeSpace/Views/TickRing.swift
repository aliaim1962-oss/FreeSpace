import SwiftUI

/// Кольцо из одинаковых делений. На 100% замыкается без шва: деления стоят через равный угол,
/// а цвет меняется зеркально слева и справа.
struct TickRing: View, Animatable {
    var progress: Double
    /// Во время проверки по зажжённым делениям бежит мягкая волна.
    var isActive = false

    private static let count = 72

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
        let length = outer * 0.15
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
            let top = outer * 0.88 + outer * 0.12 * grow * lit
            var tick = context
            tick.translateBy(x: size.width / 2, y: size.height / 2)
            tick.rotate(by: .degrees(Double(i) * 360 / Double(Self.count)))
            let shape = Path(roundedRect: CGRect(x: -1.75, y: -top, width: 3.5, height: length + (top - outer * 0.88)),
                             cornerRadius: 1.75)
            tick.fill(shape, with: .color(.white.opacity(0.13)))
            if lit > 0 { tick.fill(shape, with: .color(color(i).opacity(lit))) }
        }
    }

    /// Синий сверху, мятный снизу, одинаково с обеих сторон.
    private func color(_ i: Int) -> Color {
        let mix = (1 - cos(Double(i) * 2 * .pi / Double(Self.count))) / 2
        return Color(red: 0.25 + 0.05 * mix, green: 0.5 + 0.4 * mix, blue: 1 - 0.32 * mix)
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
        Text("\(Int((min(1, max(0, value)) * 100).rounded(.down)))%").monospacedDigit()
    }
}

/// Кольцо памяти. Во время проверки показывает её ход.
struct StorageRing: View {
    /// nil: показать занятое место.
    let scan: Double?
    @State private var storage: DeviceStorage?
    @State private var used = 0.0
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TickRing(progress: scan ?? used, isActive: scan != nil && !reduceMotion)
            VStack(spacing: 2) {
                if let scan {
                    RollingPercent(value: scan).font(.system(size: 52, weight: .bold, design: .rounded))
                    Text("проверяю").foregroundStyle(.secondary)
                } else if let storage {
                    Text(storage.free.asSize).font(.system(size: 34, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("свободно из \(storage.total.asSize)").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 260, height: 260)
        // Новая цель подхватывает движение, поэтому шкала течёт без рывков.
        .animation(reduceMotion ? nil : .smooth(duration: 0.9), value: scan)
        .onAppear(perform: update)
        .onChange(of: phase) { update() }
        .onChange(of: scan == nil) { update() }
        .accessibilityElement(children: .combine)
    }

    private func update() {
        storage = .current()
        guard let storage, storage.total > 0 else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 1.2)) {
            used = Double(storage.used) / Double(storage.total)
        }
    }
}
