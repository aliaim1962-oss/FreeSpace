import SwiftUI

extension VideoPlan {
    var title: String { self == .light ? "Почти без потерь" : "Максимум места" }
    var hint: String {
        self == .light
            ? "Разрешение остаётся прежним. На экране телефона разницу обычно почти не видно."
            : "Видео 4K станет 1080p. Места освободится больше, но на большом экране разница заметнее."
    }
}

/// Видео, на которых сжатие даст заметный выигрыш.
struct CompressListView: View {
    let cleaner: PhotoCleaner
    @AppStorage("videoPlan") private var plan = VideoPlan.light
    @State private var session: Pick?
    @State private var outcome: CleanOutcome?

    private struct Pick: Identifiable {
        let item: MediaItem
        let plan: VideoPlan
        var id: String { item.id }
    }

    var body: some View {
        let videos = cleaner.compressible(plan)
        ScrollView {
            LazyVStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Режим", selection: $plan) {
                        ForEach(VideoPlan.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(plan.hint).font(.subheadline).foregroundStyle(.secondary)
                }
                .panel()
                if videos.isEmpty {
                    ContentUnavailableView("Сжимать нечего", systemImage: "checkmark.seal.fill",
                                           description: Text("Видео на этом iPhone уже хорошо сжаты для выбранного режима."))
                        .padding(.top, 40)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Можно освободить около \(videos.reduce(0) { $0 + $1.saving }.asSize)").font(.title2.bold())
                        Text("Выберите видео. Перед заменой вы сравните его с оригиналом.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                    ForEach(videos, id: \.item.id) { video in
                        Button { session = Pick(item: video.item, plan: plan) } label: { row(video.item, video.saving) }
                            .buttonStyle(.plain)
                    }
                    Text("Замедленные, киноэффект и отредактированные видео сюда не попадают: при сжатии они потеряли бы свои настройки.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .background(Backdrop())
        .navigationTitle("Сжать видео")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $session, onDismiss: {
            outcome = cleaner.outcome
            cleaner.outcome = nil
        }) { CompressView(cleaner: cleaner, session: CompressionSession(item: $0.item, plan: $0.plan)) }
        // Отдельный слой: два полноэкранных окна на одном экране мешают друг другу.
        .background { Color.clear.fullScreenCover(item: $outcome) { OutcomeView(outcome: $0) } }
    }

    private func row(_ item: MediaItem, _ saving: Int64) -> some View {
        HStack(spacing: 14) {
            Thumbnail(id: item.id)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Освободит около \(saving.asSize)").font(.headline)
                Text("Сейчас \(item.bytes.asSize), \(Duration.seconds(item.duration).formatted(.time(pattern: .minuteSecond)))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let date = item.createdAt {
                    Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
        .panel(padding: 12)
    }
}

struct CompressView: View {
    let cleaner: PhotoCleaner
    @State var session: CompressionSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            switch session.state {
            case .working(let value): working(value)
            case .ready(let output): compare(output)
            case .failed(let text): failed(text)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop())
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
        .onAppear { session.start() }
        .onDisappear { session.stop() }
    }

    private func working(_ value: Double) -> some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                TickRing(progress: value, isActive: !reduceMotion)
                VStack(spacing: 2) {
                    RollingPercent(value: value).font(.system(size: 52, weight: .bold, design: .rounded))
                    Text("сжимаю").foregroundStyle(.secondary)
                }
            }
            .frame(width: 260, height: 260)
            .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: value)
            Text("Не сворачивайте приложение").font(.title3.bold())
            Text("Оригинал пока не меняется.").foregroundStyle(.secondary)
            Spacer()
            Button("Отмена") { dismiss() }.buttonStyle(SoftButtonStyle())
        }
    }

    private func compare(_ output: VideoCompressor.Output) -> some View {
        VStack(spacing: 14) {
            Text("Сравните качество").font(.title2.bold())
            Picker("Что показать", selection: $session.showsCompressed) {
                Text("Оригинал").tag(false)
                Text("Сжатое").tag(true)
            }
            .pickerStyle(.segmented)
            ZStack {
                PlayerLayer(player: session.original).opacity(session.showsCompressed ? 0 : 1)
                PlayerLayer(player: session.compressed).opacity(session.showsCompressed ? 1 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.panel)
            .overlay(alignment: .topLeading) {
                Text(session.showsCompressed ? "Сжатое" : "Оригинал").font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.black.opacity(0.6), in: Capsule()).padding(12)
                    .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            HStack(spacing: 12) {
                size("Было", output.originalBytes, .white)
                size("Станет", output.bytes, Theme.aqua)
                size("Освободится", output.originalBytes - output.bytes, Theme.mint)
            }
            if let note = session.note { Text(note).font(.footnote).foregroundStyle(Theme.amber) }
            Button(session.isReplacing ? "Жду подтверждения iOS" : "Заменить оригинал") {
                Task {
                    guard let id = await session.replace() else { return }
                    cleaner.finishCompression(of: session.item, newID: id, saved: output.originalBytes - output.bytes)
                    dismiss()
                }
            }
            .buttonStyle(MainButtonStyle())
            .disabled(session.isReplacing)
            HStack {
                Button("Оставить оригинал") {
                    cleaner.skipCompression(session.item.id)
                    dismiss()
                }
                .buttonStyle(SoftButtonStyle(tint: Theme.mint))
                Button("Решу позже") { dismiss() }.buttonStyle(SoftButtonStyle())
            }
            .disabled(session.isReplacing)
        }
    }

    private func size(_ title: String, _ bytes: Int64, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(bytes.asSize).font(.headline).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func failed(_ text: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "film.stack").font(.system(size: 60)).foregroundStyle(Theme.amber)
            Text("Видео не изменилось").font(.title2.bold())
            Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button("Больше не предлагать") {
                cleaner.skipCompression(session.item.id)
                dismiss()
            }
            .buttonStyle(SoftButtonStyle())
            Button("Понятно") { dismiss() }.buttonStyle(MainButtonStyle())
        }
    }
}
