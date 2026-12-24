import SwiftUI

struct AppsView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Удалить приложение можете только вы").font(.title3.bold())
                        Text("iOS не позволяет одному приложению видеть или удалять другие. Вот самый короткий путь.")
                            .foregroundStyle(.secondary)
                    }
                    .panel(padding: 20)
                    VStack(alignment: .leading, spacing: 16) {
                        step(1, "Откройте «Настройки», затем «Основные» и «Хранилище iPhone».")
                        step(2, "Подождите, пока загрузится список. Сверху самые большие приложения, под названием видно, когда вы открывали их в последний раз.")
                        step(3, "Нажмите на приложение, которым не пользуетесь.")
                        step(4, "«Сгрузить» удалит программу, но сохранит данные. «Удалить» сотрёт и данные.")
                    }
                    .panel(padding: 20)
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Очистить, не удаляя").font(.title3.bold())
                        cache("Telegram", "paperplane.fill", Theme.blue, "Настройки, «Данные и память», «Использование памяти», очистить кэш.")
                        cache("WhatsApp", "phone.fill", Theme.mint, "Настройки, «Данные и хранилище», «Управление хранилищем».")
                        cache("Safari", "safari.fill", Theme.aqua, "Настройки iPhone, Safari, «Очистить историю и данные».")
                        Text("В вашей версии названия пунктов могут немного отличаться.").font(.footnote).foregroundStyle(.secondary)
                    }
                    .panel(padding: 20)
                }
                .padding(16)
            }
            .background(Backdrop())
            .navigationTitle("Приложения")
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(Theme.night)
                .frame(width: 30, height: 30)
                .background(Theme.main, in: Circle())
            Text(text)
        }
    }

    private func cache(_ name: String, _ icon: String, _ tint: Color, _ path: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(path).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
