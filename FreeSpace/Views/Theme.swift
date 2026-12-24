import SwiftUI

enum Theme {
    static let night = Color(red: 0.035, green: 0.05, blue: 0.12)
    static let panel = Color(red: 0.085, green: 0.11, blue: 0.21)
    static let line = Color.white.opacity(0.08)
    static let blue = Color(red: 0.25, green: 0.45, blue: 1)
    static let aqua = Color(red: 0.24, green: 0.86, blue: 0.86)
    static let coral = Color(red: 1, green: 0.36, blue: 0.45)
    static let mint = Color(red: 0.3, green: 0.88, blue: 0.6)
    static let amber = Color(red: 1, green: 0.74, blue: 0.3)
    static let violet = Color(red: 0.6, green: 0.45, blue: 1)
    static let main = LinearGradient(colors: [blue, aqua], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Тёмный фон с двумя медленно плывущими пятнами света.
struct Backdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.night
                glow(Theme.blue, geo.size.width * 1.3)
                    .offset(x: drift ? -geo.size.width * 0.35 : geo.size.width * 0.15, y: -geo.size.height * 0.38)
                glow(Theme.violet, geo.size.width)
                    .offset(x: drift ? geo.size.width * 0.4 : geo.size.width * 0.1, y: geo.size.height * (drift ? 0.25 : 0.4))
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    private func glow(_ color: Color, _ size: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(0.38), .clear], center: .center, startRadius: 0, endRadius: size / 2)
            .frame(width: size, height: size)
    }
}

struct Panel: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel.opacity(0.85), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.line))
    }
}

extension View {
    func panel(padding: CGFloat = 16) -> some View { modifier(Panel(padding: padding)) }
}

/// Крупная кнопка, которая слегка сжимается при нажатии.
struct MainButtonStyle: ButtonStyle {
    var danger = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(danger ? Color.white : Theme.night)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(danger ? AnyShapeStyle(Theme.coral) : AnyShapeStyle(Theme.main), in: Capsule())
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var tint = Theme.aqua

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(tint.opacity(0.15), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct Checkmark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, isOn ? Theme.coral : Color.black.opacity(0.35))
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Кольцо памяти. Во время проверки показывает её ход.
struct StorageRing: View {
    /// nil: показать занятое место.
    let scan: Double?
    @State private var storage: DeviceStorage?
    @State private var shown = 0.0
    @State private var spin = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.07), lineWidth: 20)
            Circle()
                .trim(from: 0, to: max(0.01, scan ?? shown))
                .stroke(AngularGradient(colors: [Theme.blue, Theme.aqua, Theme.mint], center: .center,
                                        startAngle: .degrees(-15), endAngle: .degrees(345)),
                        style: StrokeStyle(lineWidth: 20, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.aqua.opacity(0.45), radius: 14)
            if scan != nil, !reduceMotion {
                Circle()
                    .trim(from: 0, to: 0.12)
                    .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .padding(-18)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .onAppear { withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { spin = true } }
                    .onDisappear { spin = false }
            }
            VStack(spacing: 2) {
                if let scan {
                    Text("\(Int(scan * 100))%").font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("проверяю").foregroundStyle(.secondary)
                } else if let storage {
                    Text(storage.free.asSize).font(.system(size: 34, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("свободно из \(storage.total.asSize)").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(28)
        .frame(width: 250, height: 250)
        .animation(.easeOut(duration: 0.3), value: scan)
        .onAppear(perform: update)
        .onChange(of: phase) { update() }
        .accessibilityElement(children: .combine)
    }

    private func update() {
        storage = .current()
        guard let storage, storage.total > 0 else { return }
        withAnimation(reduceMotion ? nil : .spring(duration: 1.2, bounce: 0.15)) {
            shown = Double(storage.used) / Double(storage.total)
        }
    }
}

/// Плавающая кнопка с отмеченным.
struct TrashBar: View {
    let count: Int
    let bytes: Int64
    let action: () -> Void

    var body: some View {
        if count > 0 {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: "trash.fill").symbolEffect(.bounce, value: count)
                    Text("Проверить: \(count), \(bytes.asSize)").contentTransition(.numericText())
                }
            }
            .buttonStyle(MainButtonStyle(danger: true))
            .shadow(color: Theme.coral.opacity(0.4), radius: 16, y: 6)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .sensoryFeedback(.selection, trigger: count)
        }
    }
}

/// Итог очистки: счётчик и конфетти.
struct OutcomeView: View {
    let outcome: CleanOutcome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bytes: Int64 = 0
    @State private var popped = false

    private var isSuccess: Bool { outcome.bytes > 0 }

    var body: some View {
        ZStack {
            Backdrop()
            if isSuccess, !reduceMotion { Confetti() }
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: isSuccess ? "sparkles" : "hand.raised.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(isSuccess ? AnyShapeStyle(Theme.main) : AnyShapeStyle(Theme.amber))
                    .scaleEffect(popped ? 1 : 0.3)
                if isSuccess {
                    Text(bytes.asSize)
                        .font(.system(size: 60, weight: .bold, design: .rounded))
                        .contentTransition(.numericText(value: Double(bytes)))
                        .minimumScaleFactor(0.5).lineLimit(1)
                }
                Text(outcome.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(outcome.note).multilineTextAlignment(.center).foregroundStyle(.secondary)
                Spacer()
                Button("Понятно") { dismiss() }.buttonStyle(MainButtonStyle())
            }
            .padding(24)
        }
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: popped) { _, new in new && isSuccess }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.45)) { popped = true }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.1)) { bytes = outcome.bytes }
        }
    }
}

private struct Confetti: View {
    @State private var start = Date.now
    private let colors = [Theme.blue, Theme.aqua, Theme.mint, Theme.amber, Theme.coral, Theme.violet]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t < 4 else { return }
                for i in 0..<70 {
                    // Псевдослучайные, но постоянные параметры каждой частицы.
                    let a = Double((i * 73) % 100) / 100, b = Double((i * 37 + 11) % 100) / 100
                    let x = size.width * (0.5 + (a - 0.5) * min(1, t * 1.6) * 1.5)
                    let y = size.height * 0.35 - (250 + 350 * b) * t + 480 * t * t
                    var piece = context
                    piece.opacity = max(0, 1 - t / 3.5)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(t * (2 + 6 * b)))
                    piece.fill(Path(roundedRect: CGRect(x: -5, y: -3, width: 10, height: 6), cornerRadius: 2),
                               with: .color(colors[i % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
