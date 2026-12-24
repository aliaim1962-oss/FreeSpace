import SwiftUI

struct StorageSection: View {
    @State private var storage: DeviceStorage?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Section {
            if let storage {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Свободно \(storage.free.asSize)").font(.title2.bold())
                    ProgressView(value: Double(storage.used), total: Double(storage.total))
                    Text("Занято \(storage.used.asSize) из \(storage.total.asSize)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .onAppear { storage = .current() }
        .onChange(of: phase) { storage = .current() }
    }
}

struct CategoryRow: View {
    let title: String
    let icon: String
    let count: Int
    let bytes: Int64

    var body: some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(count)")
                if bytes > 0 { Text(bytes.asSize).font(.caption) }
            }
            .foregroundStyle(.secondary)
        }
    }
}

/// Нижняя панель: сколько выбрано и переход к проверке.
struct SelectionBar: View {
    let count: Int
    let bytes: Int64
    let review: () -> Void

    var body: some View {
        if count > 0 {
            Button(action: review) {
                Text("Проверить выбранное: \(count), \(bytes.asSize)").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding()
            .background(.bar)
        }
    }
}

struct Checkmark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, isOn ? Color.red : Color.black.opacity(0.35))
    }
}

extension View {
    func resultAlert(_ message: Binding<String?>) -> some View {
        alert("Очистка", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
