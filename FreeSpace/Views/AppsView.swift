import SwiftUI

struct AppsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("iOS не позволяет одному приложению видеть или удалять другие. Удалить их можете только вы, вот самый короткий путь.")
                }
                Section("Найти ненужные приложения") {
                    step(1, "Откройте «Настройки», затем «Основные» и «Хранилище iPhone».")
                    step(2, "Подождите, пока загрузится список. Сверху самые большие приложения, под названием видно, когда вы открывали их в последний раз.")
                    step(3, "Нажмите на приложение, которым не пользуетесь.")
                    step(4, "«Сгрузить» удалит программу, но сохранит данные. «Удалить» сотрёт и данные.")
                }
                Section {
                    cache("Telegram", "Настройки, «Данные и память», «Использование памяти», очистить кэш.")
                    cache("WhatsApp", "Настройки, «Данные и хранилище», «Управление хранилищем».")
                    cache("Safari", "Настройки iPhone, Safari, «Очистить историю и данные».")
                } header: {
                    Text("Очистить, не удаляя")
                } footer: {
                    Text("В вашей версии названия пунктов могут немного отличаться.")
                }
            }
            .navigationTitle("Приложения")
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        Label(text, systemImage: "\(number).circle.fill")
    }

    private func cache(_ name: String, _ path: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.headline)
            Text(path).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
