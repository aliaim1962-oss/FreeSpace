import SwiftUI

/// Последняя проверка. После кнопки iOS ещё раз спросит разрешение.
struct MediaReviewView: View {
    let cleaner: PhotoCleaner
    @State private var shown: [MediaItem] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Снимите отметку с того, что нужно оставить.").font(.headline)
                        Text("Если включены «Фото iCloud», снимки удалятся на всех ваших устройствах. 30 дней их можно вернуть из альбома «Недавно удалённые».")
                            .font(.footnote).foregroundStyle(.secondary)
                        if cleaner.groupsLosingEverything > 0 {
                            Label("Групп, где не останется ни одного снимка: \(cleaner.groupsLosingEverything)",
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.coral)
                        }
                        if cleaner.seemsStuck {
                            Label("Если окно iOS с подтверждением не появилось, закройте приложение и откройте снова. Так бывает со снимками RAW: их можно удалить в приложении «Фото».",
                                  systemImage: "hourglass")
                                .foregroundStyle(Theme.amber)
                        }
                    }
                    .panel()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 6)], spacing: 6) {
                        ForEach(shown) { MediaTile(cleaner: cleaner, item: $0) }
                    }
                }
                .padding(16)
            }
            .background(Backdrop())
            .navigationTitle("Удалить отмеченное?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Назад") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button(cleaner.isDeleting ? "Жду подтверждения iOS" : "Удалить \(cleaner.markedCount), до \(cleaner.markedBytes.asSize)") {
                    Task {
                        await cleaner.deleteMarked()
                        dismiss()
                    }
                }
                .buttonStyle(MainButtonStyle(danger: true))
                .disabled(cleaner.markedCount == 0 || cleaner.isDeleting)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(cleaner.isDeleting)
        // Список фиксируется при открытии, чтобы снятые с отметки снимки не исчезали из-под пальца.
        .onAppear { if shown.isEmpty { shown = cleaner.markedItems } }
    }
}
