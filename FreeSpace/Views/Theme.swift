import SwiftUI

enum Theme {
    static let night = Color(red: 0.035, green: 0.05, blue: 0.12)
    static let panel = Color(red: 0.08, green: 0.1, blue: 0.2)
    static let line = Color.white.opacity(0.1)
    static let blue = Color(red: 0.25, green: 0.45, blue: 1)
    static let aqua = Color(red: 0.24, green: 0.86, blue: 0.86)
    static let coral = Color(red: 1, green: 0.36, blue: 0.45)
    static let mint = Color(red: 0.3, green: 0.88, blue: 0.6)
    static let amber = Color(red: 1, green: 0.74, blue: 0.3)
    static let violet = Color(red: 0.6, green: 0.45, blue: 1)
    /// Второстепенный текст: светлее системного, чтобы читался на тёмном фоне.
    static let soft = Color(red: 0.765, green: 0.796, blue: 0.878)
    static let rose = Color(red: 1, green: 0.54, blue: 0.61)
    static let sky = Color(red: 0.24, green: 0.75, blue: 0.94)
    static let used = Color(red: 0.5, green: 0.7, blue: 1)
    static let idle = Color(red: 0.31, green: 0.35, blue: 0.52)
    static let chip = Color(red: 0.14, green: 0.19, blue: 0.34)
    static let danger = Color(red: 0.91, green: 0.25, blue: 0.35)
    static let main = LinearGradient(colors: [Color(red: 0.36, green: 0.54, blue: 1), aqua], startPoint: .topLeading, endPoint: .bottomTrailing)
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
    var height: CGFloat = 54
    /// nil: полностью скруглённая кнопка.
    var radius: CGFloat?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(danger ? Color.white : Theme.night)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(danger ? AnyShapeStyle(Theme.danger) : AnyShapeStyle(Theme.main),
                        in: RoundedRectangle(cornerRadius: radius ?? height / 2, style: .continuous))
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
            .font(.title2.weight(isOn ? .bold : .regular))
            .symbolRenderingMode(.palette)
            .foregroundStyle(isOn ? Theme.night : .white, isOn ? Theme.coral : Color.black.opacity(0.35))
            .background { if !isOn { Circle().fill(Theme.night.opacity(0.45)) } }
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Второстепенная кнопка рядом с главной.
struct QuietButtonStyle: ButtonStyle {
    var height: CGFloat = 46

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: height)
            .background(Theme.chip, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// Ставит элементы в ряд и переносит те, что не поместились, например при крупном шрифте.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let places = arrange(subviews, width: bounds.width).frames
        for (view, frame) in zip(subviews, places) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width {
                x = 0
                y += row + spacing
                row = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + row), frames)
    }
}

extension View {
    /// Заголовок с пояснением второй строкой.
    func screenTitle(_ title: String, _ detail: String? = nil) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(title).font(.headline)
                        if let detail { Text(detail).font(.subheadline).foregroundStyle(Theme.soft) }
                    }
                    .lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            }
    }
}

extension Date {
    /// «5 сентября», а для прошлых лет «5 сентября 2025 г.».
    var asDay: String {
        let style = Date.FormatStyle.dateTime.day().month(.wide)
        return Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) ? formatted(style) : formatted(style.year())
    }
}

/// Итог очистки: что удалено и как освободить место сразу.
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
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: isSuccess ? "checkmark" : "hand.raised.fill")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(Theme.night)
                        .frame(width: 92, height: 92)
                        .background(isSuccess ? AnyShapeStyle(Theme.main) : AnyShapeStyle(Theme.amber), in: Circle())
                        .scaleEffect(popped ? 1 : 0.3)
                        .padding(.top, 110)
                        .accessibilityHidden(true)
                    Text(outcome.title).font(.title.bold()).multilineTextAlignment(.center).padding(.top, 10)
                    if isSuccess {
                        HStack(spacing: 6) {
                            Text(outcome.isPending ? "Освободится до" : "Освободилось").foregroundStyle(Theme.soft)
                            Text(bytes.asSize).bold().foregroundStyle(Theme.mint)
                                .contentTransition(.numericText(value: Double(bytes)))
                        }
                        .font(.title3)
                    }
                    if !outcome.steps.isEmpty { steps.padding(.top, 14) }
                    if !outcome.note.isEmpty {
                        Text(outcome.note).font(.callout).multilineTextAlignment(.center).foregroundStyle(Theme.soft)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                Button("Понятно") { dismiss() }.buttonStyle(MainButtonStyle()).padding(.horizontal, 24).padding(.bottom, 12)
            }
        }
        .foregroundStyle(.white)
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: popped) { _, new in new && isSuccess }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.45)) { popped = true }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.1)) { bytes = outcome.bytes }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Чтобы место освободилось сразу").font(.title3.bold())
            ForEach(Array(outcome.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)").font(.headline).foregroundStyle(Theme.night)
                        .frame(width: 32, height: 32).background(Theme.main, in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(step.title).font(.headline)
                        if let detail = step.detail { Text(detail).font(.callout).foregroundStyle(Theme.soft) }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .panel(padding: 18)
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
                    let y = size.height * 0.24 - (150 + 260 * b) * t + 420 * t * t
                    var piece = context
                    piece.opacity = max(0, 1 - t / 3.5)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(t * (2 + 6 * b)))
                    piece.fill(Path(roundedRect: CGRect(x: -5, y: -3, width: 10, height: 6), cornerRadius: 2),
                               with: .color(colors[i % colors.count]))
                }
            }
        }
        // На текст итога конфетти не заходит.
        .mask {
            LinearGradient(stops: [.init(color: .black, location: 0.24), .init(color: .clear, location: 0.3)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
