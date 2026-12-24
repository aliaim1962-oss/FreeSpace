import SwiftUI
import UniformTypeIdentifiers

struct FilesView: View {
    @Bindable var cleaner: FileCleaner
    @State private var isPicking = false
    @State private var isReviewing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(cleaner.folders, id: \.self) { folder in
                        HStack {
                            Label(folder.lastPathComponent, systemImage: "folder")
                            Spacer()
                            Button { Task { await cleaner.remove(folder) } } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Убрать папку из проверки")
                        }
                    }
                    Button("Выбрать папку") { isPicking = true }
                } footer: {
                    Text("iOS показывает приложению только те папки, которые вы выбрали. Начните с «Загрузок».")
                }
                .disabled(cleaner.isBusy)

                if let step = cleaner.step {
                    Section { HStack { ProgressView(); Text(step) } }
                } else if cleaner.hasScanned && !cleaner.folders.isEmpty {
                    results
                }
            }
            .navigationTitle("Файлы")
            .safeAreaInset(edge: .bottom) {
                SelectionBar(count: cleaner.selection.count, bytes: cleaner.selectedBytes) { isReviewing = true }
            }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url): Task { await cleaner.add(url) }
            case .failure(let error): cleaner.message = error.localizedDescription
            }
        }
        .sheet(isPresented: $isReviewing) { FileReviewView(cleaner: cleaner) }
        .resultAlert(Binding(
            get: { isReviewing ? nil : cleaner.message },
            set: { cleaner.message = $0 }
        ))
    }

    private var results: some View {
        Section {
            NavigationLink {
                FileGroupsView(cleaner: cleaner)
            } label: {
                let extras = cleaner.duplicates.flatMap(\.extras)
                CategoryRow(title: "Точные копии", icon: "doc.on.doc", count: extras.count,
                            bytes: extras.reduce(0) { $0 + $1.bytes })
            }
            .disabled(cleaner.duplicates.isEmpty)
            listLink("Больше 50 МБ", "externaldrive", cleaner.large)
            listLink("Архивы и установщики", "archivebox", cleaner.archives)
        } header: {
            Text("Проверено: \(cleaner.itemCount)")
        } footer: {
            Text("Лишние копии уже отмечены. Файлы, которые есть только в iCloud, пропущены.")
        }
    }

    private func listLink(_ title: String, _ icon: String, _ items: [FileItem]) -> some View {
        NavigationLink {
            List(items) { FileRow(cleaner: cleaner, item: $0) }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        } label: {
            CategoryRow(title: title, icon: icon, count: items.count, bytes: items.reduce(0) { $0 + $1.bytes })
        }
        .disabled(items.isEmpty)
    }
}

struct FileGroupsView: View {
    let cleaner: FileCleaner

    var body: some View {
        List(cleaner.duplicates) { group in
            Section {
                ForEach(group.items) { item in
                    FileRow(cleaner: cleaner, item: item, isOriginal: item.id == group.items[0].id)
                }
            }
        }
        .navigationTitle("Точные копии")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FileRow: View {
    let cleaner: FileCleaner
    let item: FileItem
    var isOriginal = false

    private var isSelected: Bool { cleaner.selection.contains(item.id) }

    var body: some View {
        Button { cleaner.toggle(item.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).lineLimit(2)
                    Text(details).font(.caption).foregroundStyle(.secondary)
                    if isOriginal { Text("Самый старый, советую оставить").font(.caption).foregroundStyle(.green) }
                }
                Spacer()
                Checkmark(isOn: isSelected)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isSelected ? "Выбрано для удаления" : "Не выбрано")
    }

    private var details: String {
        let folder = item.url.deletingLastPathComponent().lastPathComponent
        let date = item.modifiedAt.map { ", " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
        return "\(item.bytes.asSize), папка «\(folder)»\(date)"
    }
}

struct FileReviewView: View {
    let cleaner: FileCleaner
    @State private var shown: [FileItem] = []
    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Файлы могут удалиться безвозвратно.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    if cleaner.groupsLosingEverything > 0 {
                        Text("Групп, где не останется ни одной копии: \(cleaner.groupsLosingEverything)")
                            .foregroundStyle(.red)
                    }
                }
                Section { ForEach(shown) { FileRow(cleaner: cleaner, item: $0) } }
            }
            .navigationTitle("Удалить выбранное?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Назад") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Удалить \(cleaner.selection.count)", role: .destructive) { isConfirming = true }
                        .tint(.red)
                        .disabled(cleaner.selection.isEmpty || cleaner.isDeleting)
                }
            }
            .alert("Удалить \(Plural.ru(cleaner.selection.count, "файл", "файла", "файлов"))?", isPresented: $isConfirming) {
                Button("Удалить", role: .destructive) {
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
        .interactiveDismissDisabled(cleaner.isDeleting)
        .onAppear { shown = cleaner.selectedItems }
    }
}
