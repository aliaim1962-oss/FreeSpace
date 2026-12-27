import SwiftUI

struct AppsView: View {
    /// Раскрытый совет.
    @State private var opened: String? = "Telegram"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    search
                    HStack(alignment: .top, spacing: 10) {
                        action("Сгрузить", Theme.aqua, "Приложение уйдёт, ваши данные останутся")
                        action("Удалить", Theme.rose, "Сотрётся всё, вместе с данными")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    advice
                }
                .padding(16)
            }
            .background(Backdrop())
            .screenTitle("Приложения")
        }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Найдите то, чем не пользуетесь").font(.title3.bold())
            Text("iPhone разрешает удалять приложения только вам. Откройте по порядку:").font(.callout).foregroundStyle(Theme.soft)
            FlowLayout(spacing: 8) {
                chip("Настройки")
                arrow
                chip("Основные")
                arrow
                chip("Хранилище iPhone")
            }
            .accessibilityElement(children: .combine)
            Text("Сверху самые большие. Под названием видно, когда вы открывали приложение.").font(.callout).foregroundStyle(Theme.soft)
        }
        .panel()
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.callout.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 36)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var arrow: some View {
        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Theme.soft).frame(minHeight: 36).accessibilityHidden(true)
    }

    private func action(_ title: String, _ tint: Color, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(tint)
            Text(text).font(.callout).foregroundStyle(Theme.soft)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .panel(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var advice: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Очистить, не удаляя").font(.title3.bold()).padding(.bottom, 12)
            tip("Telegram", "paperplane.fill", Theme.used, "Кэш фото и видео",
                "Настройки, «Данные и память», «Использование памяти», «Очистить кэш».")
            tip("WhatsApp", "phone.fill", Theme.mint, "Пересланные видео и файлы",
                "Настройки, «Данные и хранилище», «Управление хранилищем».")
            tip("Safari", "safari.fill", Theme.aqua, "История и данные сайтов",
                "Настройки iPhone, Safari, «Очистить историю и данные».")
            Text("В вашей версии названия пунктов могут немного отличаться.").font(.subheadline).foregroundStyle(Theme.soft)
                .padding(.top, 10)
        }
        .panel()
    }

    private func tip(_ name: String, _ icon: String, _ tint: Color, _ what: String, _ path: String) -> some View {
        let isOpen = opened == name
        return VStack(alignment: .leading, spacing: 0) {
            Divider().overlay(Theme.line)
            Button { withAnimation(.snappy) { opened = isOpen ? nil : name } } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                        .frame(width: 42, height: 42)
                        .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.headline)
                        Text(what).font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(Theme.soft)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Раскрыто" : "Свёрнуто")
            if isOpen {
                Text(path).font(.callout).foregroundStyle(Theme.soft).padding(.leading, 54).padding(.bottom, 14)
            }
        }
    }
}
