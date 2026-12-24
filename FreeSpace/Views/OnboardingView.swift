import SwiftUI

/// Знакомство при первом запуске: что делает приложение, как свайпать, почему это безопасно.
struct OnboardingView: View {
    let done: () -> Void
    @State private var page = 0

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()
                Button("Пропустить", action: done).buttonStyle(SoftButtonStyle()).opacity(page == 2 ? 0 : 1)
            }
            TabView(selection: $page) {
                slide("Освободите место на iPhone",
                      "Приложение найдёт копии, похожие снимки, скриншоты и большие видео.") { RingDemo() }
                    .tag(0)
                slide("Решайте одним движением",
                      "Вправо оставить, влево удалить. Ошиблись? Последнее решение можно отменить.") { SwipeDemo() }
                    .tag(1)
                slide("Само ничего не удалится",
                      "Фото не покидают iPhone. После удаления их ещё 30 дней можно вернуть.") { SafetyDemo() }
                    .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(i == page ? Theme.aqua : Color.white.opacity(0.2))
                        .frame(width: i == page ? 26 : 8, height: 8)
                }
            }
            .accessibilityHidden(true)
            Button(page == 2 ? "Начать" : "Дальше") {
                if page == 2 { done() } else { withAnimation { page += 1 } }
            }
            .buttonStyle(MainButtonStyle())
        }
        .animation(.spring(duration: 0.4), value: page)
        .padding(20)
        .background(Backdrop())
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
    }

    private func slide<Demo: View>(_ title: String, _ text: String, @ViewBuilder demo: () -> Demo) -> some View {
        VStack(spacing: 14) {
            Spacer()
            demo().frame(height: 280).accessibilityHidden(true)
            Spacer()
            Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text(text).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .padding(.bottom, 12)
    }
}

private struct RingDemo: View {
    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TickRing(progress: progress, isActive: !reduceMotion)
            Image(systemName: "sparkles").font(.system(size: 72)).foregroundStyle(Theme.main)
        }
        .frame(width: 250, height: 250)
        .onAppear { withAnimation(reduceMotion ? nil : .smooth(duration: 2.4)) { progress = 1 } }
    }
}

private struct SwipeDemo: View {
    private enum Step: CaseIterable { case rest, keep, back, remove }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            card(.rest)
        } else {
            PhaseAnimator(Step.allCases) { card($0) } animation: { _ in .spring(duration: 0.8, bounce: 0.2).delay(0.5) }
        }
    }

    private func card(_ step: Step) -> some View {
        let x: CGFloat = step == .keep ? 70 : (step == .remove ? -70 : 0)
        return ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.panel)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.line))
                .frame(width: 180, height: 230).offset(y: 16).scaleEffect(0.93)
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.violet, Theme.blue], startPoint: .top, endPoint: .bottom))
                Image(systemName: "photo.fill").font(.system(size: 60)).foregroundStyle(.white.opacity(step == .keep || step == .remove ? 0 : 0.85))
                label("Оставить", Theme.mint).opacity(step == .keep ? 1 : 0)
                label("Удалить", Theme.coral).opacity(step == .remove ? 1 : 0)
            }
            .frame(width: 190, height: 240)
            .rotationEffect(.degrees(x / 8), anchor: .bottom)
            .offset(x: x)
        }
        .frame(maxWidth: .infinity)
    }

    private func label(_ text: String, _ color: Color) -> some View {
        Text(text).font(.title2.bold()).foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 8).background(color, in: Capsule())
    }
}

private struct SafetyDemo: View {
    private let steps: [(icon: String, text: String, tint: Color)] = [
        ("hand.draw.fill", "Вы отмечаете лишнее", Theme.aqua),
        ("trash.fill", "Проверяете корзину", Theme.amber),
        ("checkmark.shield.fill", "Подтверждаете удаление", Theme.mint)
    ]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(steps, id: \.icon) { step in
                HStack(spacing: 14) {
                    Image(systemName: step.icon).font(.title2).foregroundStyle(step.tint)
                        .frame(width: 52, height: 52)
                        .background(step.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text(step.text).font(.title3.weight(.semibold))
                }
                .panel(padding: 14)
            }
        }
    }
}
