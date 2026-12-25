import SwiftUI

/// Всё отмеченное в одном месте. Фото и файлы удаляются отдельно и только после подтверждения.
struct TrashView: View {
    let photos: PhotoCleaner
    let files: FileCleaner
    @Environment(Navigator.self) private var navigator
    @State private var shownPhotos: [MediaItem] = []
    @State private var shownFiles: [FileItem] = []
    @State private var outcome: CleanOutcome?
    @State private var isConfirming = false

    private var isEmpty: Bool {
        photos.markedCount == 0 && files.selection.isEmpty && shownPhotos.isEmpty && shownFiles.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if isEmpty {
                        empty
                    } else {
                        switcher
                        switch navigator.trashPart {
                        case .photos: photoPart
                        case .files: filePart
                        }
                    }
                }
                .padding(16)
            }
            .background(Backdrop())
            .screenTitle("Корзина")
            .safeAreaInset(edge: .bottom) { if !isEmpty { deleteBar } }
        }
        // Список фиксируется при открытии, чтобы снятое с отметки не исчезало из-под пальца.
        .onAppear(perform: refresh)
        .onChange(of: photos.state == .ready) { refresh() }
        .fullScreenCover(item: $outcome) { OutcomeView(outcome: $0) }
        .alert("Удалить \(Plural.ru(files.selection.count, "файл", "файла", "файлов"))?", isPresented: $isConfirming) {
            Button("Да, удалить", role: .destructive) {
                Task {
                    await files.deleteSelected()
                    outcome = files.outcome
                    files.outcome = nil
                    refresh()
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет удалено \(files.selectedBytes.asSize). Вернуть файлы может не получиться.")
        }
    }

    private func refresh() {
        shownPhotos = photos.markedItems
        shownFiles = files.selectedItems
        // Открываем ту часть, где что-то есть.
        if photos.markedCount == 0, !shownFiles.isEmpty { navigator.trashPart = .files }
        if shownFiles.isEmpty, photos.markedCount > 0 { navigator.trashPart = .photos }
    }

    // MARK: Переключатель

    private var switcher: some View {
        HStack(spacing: 0) {
            part(.photos, "Фото и видео", photos.markedCount)
            part(.files, "Файлы", files.selection.count)
        }
        .padding(3)
        .background(Theme.panel, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line))
    }

    private func part(_ part: TrashPart, _ title: String, _ count: Int) -> some View {
        let isOn = navigator.trashPart == part
        return Button { withAnimation(.snappy) { navigator.trashPart = part } } label: {
            HStack(spacing: 5) {
                Text(title).foregroundStyle(isOn ? .white : Theme.soft)
                Text("\(count)").bold().foregroundStyle(isOn ? Theme.rose : Theme.soft).contentTransition(.numericText())
            }
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isOn ? Color(red: 0.2, green: 0.26, blue: 0.48) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Фото

    @ViewBuilder private var photoPart: some View {
        if photos.itemCount == 0, photos.markedCount > 0 {
            VStack(alignment: .leading, spacing: 12) {
                Text("Отмечено раньше: \(photos.markedCount)").font(.title3.bold())
                Text("Чтобы показать эти снимки и проверить, что у каждого останется копия, приложению нужно ещё раз просмотреть медиатеку.")
                    .foregroundStyle(Theme.soft)
                if photos.isScanning {
                    HStack(spacing: 10) { ProgressView(); Text("Проверяю медиатеку") }
                } else {
                    Button("Проверить медиатеку") {
                        navigator.tab = .photos
                        Task { await photos.scan() }
                    }
                    .buttonStyle(MainButtonStyle())
                }
            }
            .panel(padding: 20)
        } else if shownPhotos.isEmpty {
            nothing("Отмеченных фото и видео нет")
        } else {
            Label("Вернуть можно 30 дней из «Недавно удалённых». С «Фото iCloud» удалится на всех устройствах.", systemImage: "clock")
                .font(.callout).foregroundStyle(Theme.soft)
            if photos.groupsLosingEverything > 0 {
                warning("Групп, где не останется ни одного снимка: \(photos.groupsLosingEverything)")
            }
            if photos.seemsStuck {
                Label("Если окно iOS с подтверждением не появилось, закройте приложение и откройте снова. Так бывает со снимками RAW: их можно удалить в приложении «Фото».",
                      systemImage: "hourglass")
                    .font(.callout).foregroundStyle(Theme.amber)
            }
            Text("Снимите галочку с того, что оставляете").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 8)], spacing: 8) {
                ForEach(shownPhotos) { MediaTile(cleaner: photos, item: $0, isTinted: true) }
            }
        }
    }

    // MARK: Файлы

    @ViewBuilder private var filePart: some View {
        if shownFiles.isEmpty {
            nothing("Отмеченных файлов нет")
        } else {
            Label("Файлы могут удалиться сразу и навсегда. Проверьте список ещё раз.", systemImage: "exclamationmark.triangle")
                .font(.callout)
                .labelStyle(WarningLabelStyle())
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.amber.opacity(0.5)))
            if files.groupsLosingEverything > 0 {
                warning("Групп, где не останется ни одной копии: \(files.groupsLosingEverything)")
            }
            LazyVStack(spacing: 10) {
                ForEach(shownFiles) { item in
                    let isOn = files.selection.contains(item.id)
                    let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                    FileRow(cleaner: files, item: item, neighbours: shownFiles)
                        .padding(12)
                        .background(isOn ? Theme.coral.opacity(0.18) : Theme.panel, in: shape)
                        .overlay(shape.strokeBorder(isOn ? Theme.coral.opacity(0.8) : Theme.line))
                }
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").font(.callout.weight(.semibold)).foregroundStyle(Theme.rose)
    }

    private func nothing(_ text: String) -> some View {
        Text(text).font(.headline).foregroundStyle(Theme.soft).frame(maxWidth: .infinity).padding(.top, 60)
    }

    // MARK: Удаление

    @ViewBuilder private var deleteBar: some View {
        Group {
            switch navigator.trashPart {
            case .photos where !shownPhotos.isEmpty:
                Button(photoButtonTitle) {
                    Task {
                        await photos.deleteMarked()
                        outcome = photos.outcome
                        photos.outcome = nil
                        refresh()
                    }
                }
                .disabled(photos.markedCount == 0 || photos.isDeleting || photos.isScanning)
            case .files where !shownFiles.isEmpty:
                Button("Удалить \(Plural.ru(files.selection.count, "файл", "файла", "файлов")), \(files.selectedBytes.asSize)") {
                    isConfirming = true
                }
                .disabled(files.selection.isEmpty || files.isBusy)
            default:
                EmptyView()
            }
        }
        .buttonStyle(MainButtonStyle(danger: true, height: 52))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var photoButtonTitle: String {
        if photos.isDeleting { return "Жду подтверждения iOS" }
        if photos.isScanning { return "Идёт проверка медиатеки" }
        return "Удалить \(photos.markedCount), до \(photos.markedBytes.asSize)"
    }

    // MARK: Пусто

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "trash")
                .font(.system(size: 50))
                .foregroundStyle(Theme.aqua)
                .frame(width: 134, height: 134)
                .background(Theme.aqua.opacity(0.12), in: Circle())
                .overlay(Circle().strokeBorder(Theme.aqua.opacity(0.4)))
                .accessibilityHidden(true)
            Text("Корзина пуста").font(.title.bold()).padding(.top, 14)
            Text("Здесь появятся фото и файлы, которые вы отметите. Без вашего подтверждения ничего не удалится.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.soft)
            Button(photos.state == .ready ? "Разобрать свайпами" : "Перейти к фото") { navigator.openSwipes(photos) }
                .buttonStyle(MainButtonStyle())
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 100)
    }
}

/// Жёлтый значок, обычный текст.
private struct WarningLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon.foregroundStyle(Theme.amber)
            configuration.title
        }
    }
}
