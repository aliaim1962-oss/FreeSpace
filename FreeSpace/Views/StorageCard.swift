import SwiftUI

/// Объясняет числа над ним: из чего складывается занятое и что приложение считает лишним.
struct StorageCard: View {
    let used: Int64
    let media: MediaUsage
    /// Только разделы, где что-то нашлось.
    let extra: [(category: PhotoCleaner.Category, bytes: Int64)]
    /// Открыта только часть медиатеки.
    let isLimited: Bool
    @State private var showsExtra = false

    private struct Part: Identifiable {
        let title: String
        let bytes: Int64
        let tint: Color
        var id: String { title }
    }

    private var extraBytes: Int64 { extra.reduce(0) { $0 + $1.bytes } }
    private var isExtra: Bool { showsExtra && extraBytes > 0 }

    private var parts: [Part] {
        if isExtra {
            return extra.map { Part(title: $0.category.title, bytes: $0.bytes, tint: $0.category.tint) }
                .sorted { $0.bytes > $1.bytes }
        }
        var parts = [Part(title: "Видео", bytes: media.videos, tint: Theme.blue),
                     Part(title: "Фото", bytes: media.photos, tint: Theme.aqua)]
        if let rest = media.rest(used: used) {
            parts.append(Part(title: "Приложения, система и прочее", bytes: rest, tint: Theme.idle))
        }
        return parts
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Из чего складывается").font(.headline).accessibilityAddTraits(.isHeader)
            if extraBytes > 0 {
                Picker("Что показать", selection: $showsExtra) {
                    Text("Занято \(used.asSize)").tag(false)
                    Text("Лишнее \(extraBytes.asSize)").tag(true)
                }
                .pickerStyle(.segmented)
            } else {
                Text("Занято \(used.asSize)").font(.title3.bold())
            }
            bar
            VStack(spacing: 10) { ForEach(parts) { row($0) } }
            Text(note).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .panel()
        .animation(.smooth(duration: 0.35), value: showsExtra)
    }

    private var bar: some View {
        let total = Double(max(1, parts.reduce(0) { $0 + $1.bytes }))
        return GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(parts.filter { $0.bytes > 0 }) { part in
                    part.tint.frame(width: max(3, (geo.size.width - 10) * Double(part.bytes) / total))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
        }
        .frame(height: 12)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func row(_ part: Part) -> some View {
        HStack(spacing: 10) {
            Circle().fill(part.tint).frame(width: 10, height: 10)
            Text(part.title)
            Spacer(minLength: 8)
            Text(part.bytes.asSize).fontWeight(.semibold).monospacedDigit().fixedSize()
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        if isExtra {
            let hasVideos = extra.contains { $0.category == .videos }
            return "Это только фото и видео." + (hasVideos ? " Большие видео могут быть вам нужны, поэтому проверьте их сами." : "")
        }
        if media.rest(used: used) == nil {
            return "Фото и видео посчитаны по размеру оригиналов. Их больше, чем занято на iPhone, значит, часть хранится только в iCloud."
        }
        return (isLimited ? "Фото и видео, к которым нет доступа, попали в прочее. " : "")
            + "Что внутри прочего, iPhone приложениям не показывает. Посмотреть самому: «Настройки», «Основные», «Хранилище iPhone»."
    }
}
