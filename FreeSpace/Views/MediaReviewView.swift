import SwiftUI

/// Последняя проверка. После кнопки iOS ещё раз спросит разрешение.
struct MediaReviewView: View {
    let cleaner: PhotoCleaner
    @State private var shown: [MediaItem] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Снимите отметку с того, что нужно оставить.")
                    Text("Если включены «Фото iCloud», снимки удалятся на всех ваших устройствах. 30 дней их можно вернуть из альбома «Недавно удалённые».")
                        .font(.footnote).foregroundStyle(.secondary)
                    if cleaner.groupsLosingEverything > 0 {
                        Label("Групп, где не останется ни одного снимка: \(cleaner.groupsLosingEverything)",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                    if cleaner.seemsStuck {
                        Label("Если окно iOS с подтверждением не появилось, закройте приложение и откройте снова. Так бывает со снимками RAW: их можно удалить в приложении «Фото».",
                              systemImage: "hourglass")
                            .foregroundStyle(.orange)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 4)], spacing: 4) {
                        ForEach(shown) { MediaTile(cleaner: cleaner, item: $0) }
                    }
                }
                .padding()
            }
            .navigationTitle("Удалить выбранное?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Назад") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive) {
                    Task {
                        await cleaner.deleteSelected()
                        dismiss()
                    }
                } label: {
                    Text(cleaner.isDeleting ? "Жду подтверждения iOS" : "Удалить \(cleaner.selection.count), до \(cleaner.selectedBytes.asSize)")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(cleaner.selection.isEmpty || cleaner.isDeleting)
                .padding()
                .background(.bar)
            }
        }
        .interactiveDismissDisabled(cleaner.isDeleting)
        // Список фиксируется при открытии, чтобы снятые с отметки снимки не исчезали из-под пальца.
        .onAppear { shown = cleaner.selectedItems }
    }
}
