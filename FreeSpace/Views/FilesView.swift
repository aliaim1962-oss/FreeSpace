import QuickLook
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct FilesView: View {
    @Bindable var cleaner: FileCleaner
    @State private var isPicking = false
    @State private var isReviewing = false
    @State private var outcome: CleanOutcome?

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
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(Backdrop())
            .navigationTitle("Файлы")
            .navigationDestination(for: String.self) { id in
                if let kind = Kind(rawValue: id) { list(kind) }
            }
            .safeAreaInset(edge: .bottom) { trashBar }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url): Task { await cleaner.add(url) }
            case .failure(let error): cleaner.message = error.localizedDescription
            }
        }
        .sheet(isPresented: $isReviewing) {
            outcome = cleaner.outcome
            cleaner.outcome = nil
        } content: {
            FileReviewView(cleaner: cleaner)
        }
        .fullScreenCover(item: $outcome) { OutcomeView(outcome: $0) }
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

    private var trashBar: some View {
        TrashBar(count: cleaner.selection.count, bytes: cleaner.selectedBytes) { isReviewing = true }
            .animation(.spring(duration: 0.4), value: cleaner.selection.count)
    }

    private var foldersPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if cleaner.folders.isEmpty {
                Text("Какую папку проверить?").font(.title2.bold())
                Text("iOS показывает приложению только те папки, которые вы выбрали. Начните с «Загрузок».")
                    .foregroundStyle(.secondary)
                Button("Выбрать папку") { isPicking = true }.buttonStyle(MainButtonStyle())
            } else {
                ForEach(cleaner.folders, id: \.self) { folder in
                    HStack {
                        Label(folder.lastPathComponent, systemImage: "folder.fill")
                        Spacer()
                        Button { Task { await cleaner.remove(folder) } } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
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
                        .font(.subheadline).foregroundStyle(.secondary)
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
                Text("Нажмите на картинку, чтобы открыть файл. Нажмите на название, чтобы отметить.")
                    .font(.footnote).foregroundStyle(.secondary)
                if kind == .duplicates {
                    ForEach(cleaner.duplicates) { group in
                        VStack(spacing: 14) {
                            ForEach(group.items) { item in
                                FileRow(cleaner: cleaner, item: item, neighbours: group.items,
                                        isOriginal: item.id == group.items[0].id)
                            }
                        }
                        .panel()
                    }
                } else {
                    let found = files(kind)
                    ForEach(found) { FileRow(cleaner: cleaner, item: $0, neighbours: found).panel() }
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .safeAreaInset(edge: .bottom) { trashBar }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Картинка открывает файл, остальная строка ставит отметку.
struct FileRow: View {
    let cleaner: FileCleaner
    let item: FileItem
    /// Между этими файлами можно листать в просмотре.
    let neighbours: [FileItem]
    var isOriginal = false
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
                        Text(details).font(.caption).foregroundStyle(.secondary)
                        if isOriginal {
                            Text("Самый старый, советую оставить").font(.caption).foregroundStyle(Theme.mint)
                        }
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
        let folder = item.url.deletingLastPathComponent().lastPathComponent
        let date = item.modifiedAt.map { ", " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
        return "\(item.bytes.asSize), папка «\(folder)»\(date)"
    }
}

private struct FileThumbnail: View {
    let url: URL
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            Color.white.opacity(0.08)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.fill").font(.title2).foregroundStyle(.secondary)
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: url) {
            let request = QLThumbnailGenerator.Request(
                fileAt: url, size: CGSize(width: 64, height: 64), scale: scale, representationTypes: .all
            )
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        }
    }
}

struct FileReviewView: View {
    let cleaner: FileCleaner
    @State private var shown: [FileItem] = []
    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Файлы могут удалиться безвозвратно.", systemImage: "exclamationmark.triangle.fill")
                            .font(.headline)
                        if cleaner.groupsLosingEverything > 0 {
                            Text("Групп, где не останется ни одной копии: \(cleaner.groupsLosingEverything)")
                        }
                    }
                    .foregroundStyle(Theme.coral)
                    .panel()
                    ForEach(shown) { FileRow(cleaner: cleaner, item: $0, neighbours: shown).panel() }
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
                Button("Удалить \(cleaner.selection.count), \(cleaner.selectedBytes.asSize)") { isConfirming = true }
                    .buttonStyle(MainButtonStyle(danger: true))
                    .disabled(cleaner.selection.isEmpty || cleaner.isDeleting)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            .alert("Удалить \(Plural.ru(cleaner.selection.count, "файл", "файла", "файлов"))?", isPresented: $isConfirming) {
                Button("Да, удалить", role: .destructive) {
                    Task {
                        await cleaner.deleteSelected()
                        dismiss()
                    }
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Будет удалено \(cleaner.selectedBytes.asSize). Вернуть файлы может не получиться.")
            }
        }
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(cleaner.isDeleting)
        .onAppear { if shown.isEmpty { shown = cleaner.selectedItems } }
    }
}
