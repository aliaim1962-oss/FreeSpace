import QuickLook
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct FilesView: View {
    @Bindable var cleaner: FileCleaner
    @State private var isPicking = false

    private enum Kind: String, CaseIterable, Identifiable {
        case duplicates, large, archives
        var id: String { rawValue }
        var title: String {
            switch self {
            case .duplicates: "Точные копии"
            case .large: "Больше 50 МБ"
            case .archives: "Архивы и установщики"
            }
        }
        var icon: String {
            switch self {
            case .duplicates: "doc.on.doc.fill"
            case .large: "externaldrive.fill"
            case .archives: "archivebox.fill"
            }
        }
        var tint: Color {
            switch self {
            case .duplicates: Theme.aqua
            case .large: Theme.violet
            case .archives: Theme.amber
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    foldersPanel
                    if let step = cleaner.step {
                        HStack(spacing: 12) { ProgressView(); Text(step) }.panel()
                    } else if cleaner.hasScanned && !cleaner.folders.isEmpty {
                        ForEach(Kind.allCases) { row($0) }
                        Text("Проверено файлов: \(cleaner.itemCount). Лишние копии уже отмечены. Файлы, которые есть только в iCloud, пропущены.")
                            .font(.subheadline).foregroundStyle(Theme.soft)
                    }
                }
                .padding(16)
            }
            .background(Backdrop())
            .screenTitle("Файлы")
            .navigationDestination(for: String.self) { id in
                if let kind = Kind(rawValue: id) { list(kind) }
            }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url): Task { await cleaner.add(url) }
            case .failure(let error): cleaner.message = error.localizedDescription
            }
        }
        .alert("Папка", isPresented: Binding(
            get: { cleaner.message != nil }, set: { if !$0 { cleaner.message = nil } }
        )) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(cleaner.message ?? "")
        }
        #if DEBUG
        .task { await cleaner.addTestFolderIfNeeded() }
        #endif
    }

    private var foldersPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if cleaner.folders.isEmpty {
                Text("Какую папку проверить?").font(.title2.bold())
                Text("iOS показывает приложению только те папки, которые вы выбрали. Начните с «Загрузок».")
                    .foregroundStyle(Theme.soft)
                Button("Выбрать папку") { isPicking = true }.buttonStyle(MainButtonStyle())
            } else {
                ForEach(cleaner.folders, id: \.self) { folder in
                    HStack {
                        Label(folder.lastPathComponent, systemImage: "folder.fill")
                        Spacer()
                        Button { Task { await cleaner.remove(folder) } } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.soft)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Убрать папку из проверки")
                    }
                }
                Button("Добавить папку") { isPicking = true }.buttonStyle(SoftButtonStyle())
            }
        }
        .disabled(cleaner.isBusy)
        .panel(padding: 20)
    }

    private func files(_ kind: Kind) -> [FileItem] {
        switch kind {
        case .duplicates: cleaner.duplicates.flatMap(\.extras)
        case .large: cleaner.large
        case .archives: cleaner.archives
        }
    }

    private func row(_ kind: Kind) -> some View {
        let found = files(kind)
        return NavigationLink(value: kind.rawValue) {
            HStack(spacing: 14) {
                Image(systemName: kind.icon)
                    .font(.title3)
                    .foregroundStyle(kind.tint)
                    .frame(width: 48, height: 48)
                    .background(kind.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title).font(.headline)
                    Text(found.isEmpty ? "Ничего не нашлось" : found.reduce(0) { $0 + $1.bytes }.asSize)
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
                Spacer()
                if !found.isEmpty { Text("\(found.count)").font(.title2.bold()).foregroundStyle(kind.tint) }
            }
            .foregroundStyle(.white)
            .panel()
            .opacity(found.isEmpty ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(found.isEmpty)
    }

    private func list(_ kind: Kind) -> some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                Text(kind == .duplicates
                     ? "Лишние копии уже в корзине. Самый старый файл останется."
                     : "Нажмите на картинку, чтобы открыть файл. Нажмите на название, чтобы отметить.")
                    .font(.callout).foregroundStyle(Theme.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if kind == .duplicates {
                    ForEach(cleaner.duplicates) { FileGroupCard(cleaner: cleaner, group: $0) }
                } else {
                    let found = files(kind)
                    ForEach(found) { FileRow(cleaner: cleaner, item: $0, neighbours: found).panel() }
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .screenTitle(kind.title, files(kind).isEmpty ? nil
            : "\(Plural.ru(files(kind).count, "файл", "файла", "файлов")), \(files(kind).reduce(0) { $0 + $1.bytes }.asSize)")
    }
}

/// Одинаковые файлы: сверху имя и просмотр, ниже все копии с датами.
private struct FileGroupCard: View {
    let cleaner: FileCleaner
    let group: FileGroup
    @State private var preview: URL?

    var body: some View {
        let original = group.items[0]
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                FileThumbnail(url: original.url, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(original.name).font(.headline).lineLimit(2)
                    Text("\(original.bytes.asSize), папка «\(original.folder)»").font(.subheadline).foregroundStyle(Theme.soft)
                }
                Spacer(minLength: 4)
                Button("Открыть") { preview = original.url }.buttonStyle(SoftButtonStyle())
                    .accessibilityLabel("Открыть \(original.name)")
            }
            Divider().overlay(Theme.line).padding(.top, 10).padding(.bottom, 4)
            ForEach(group.items) { row($0, original) }
        }
        .padding(.bottom, -8)
        .panel(padding: 14)
        .quickLookPreview($preview, in: group.items.map(\.url))
    }

    private func row(_ item: FileItem, _ original: FileItem) -> some View {
        let isMarked = cleaner.selection.contains(item.id), isOriginal = item.id == original.id
        return Button { withAnimation(.spring(duration: 0.3)) { cleaner.toggle(item.id) } } label: {
            HStack(spacing: 10) {
                Text(title(item, original)).font(.callout).foregroundStyle(isOriginal ? .white : Theme.soft)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if isMarked {
                    Text("В корзине").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.rose)
                } else {
                    Text("Останется").font(.subheadline.bold()).foregroundStyle(Theme.night)
                        .padding(.horizontal, 11).padding(.vertical, 4).background(Theme.mint, in: Capsule())
                }
                if isMarked || !isOriginal { Checkmark(isOn: isMarked) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isMarked ? "Выбрано для удаления" : "Останется")
    }

    private func title(_ item: FileItem, _ original: FileItem) -> String {
        let date = item.modifiedAt.map { "от \($0.asDay)" } ?? "без даты"
        if item.id == original.id { return date.prefix(1).uppercased() + date.dropFirst() }
        return "Копия \(date)" + (item.folder == original.folder ? "" : ", папка «\(item.folder)»")
    }
}

private extension FileItem {
    var folder: String { url.deletingLastPathComponent().lastPathComponent }
}

/// Картинка открывает файл, остальная строка ставит отметку.
struct FileRow: View {
    let cleaner: FileCleaner
    let item: FileItem
    /// Между этими файлами можно листать в просмотре.
    let neighbours: [FileItem]
    @State private var preview: URL?

    private var isSelected: Bool { cleaner.selection.contains(item.id) }

    var body: some View {
        HStack(spacing: 12) {
            Button { preview = item.url } label: {
                FileThumbnail(url: item.url)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "eye.fill")
                            .font(.caption2)
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(.black.opacity(0.65), in: Circle())
                            .padding(3)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Открыть \(item.name)")

            Button { withAnimation(.spring(duration: 0.3)) { cleaner.toggle(item.id) } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text(details).font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    Spacer(minLength: 4)
                    Checkmark(isOn: isSelected)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isSelected ? "Выбрано для удаления" : "Не выбрано")
        }
        .quickLookPreview($preview, in: neighbours.map(\.url))
    }

    private var details: String {
        let date = item.modifiedAt.map { ", " + $0.asDay } ?? ""
        return "\(item.bytes.asSize), папка «\(item.folder)»\(date)"
    }
}

private struct FileThumbnail: View {
    let url: URL
    var size: CGFloat = 64
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            Color.white.opacity(0.08)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.fill").font(.title2).foregroundStyle(Theme.soft)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: url) {
            let request = QLThumbnailGenerator.Request(
                fileAt: url, size: CGSize(width: 64, height: 64), scale: scale, representationTypes: .all
            )
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        }
    }
}
