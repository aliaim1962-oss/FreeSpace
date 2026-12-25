/// Этапы проверки медиатеки. Вместе дают одну шкалу, которая не идёт назад.
enum ScanStage: Int, CaseIterable, Comparable, Sendable {
    case read, compare, similar, best

    /// Доля общей шкалы, с которой начинается этап.
    private var start: Double {
        switch self {
        case .read: 0
        case .compare: 0.4
        case .similar: 0.6
        case .best: 0.75
        }
    }

    private var end: Double { ScanStage(rawValue: rawValue + 1)?.start ?? 1 }

    /// Переводит «сделано из всего» внутри этапа в долю общей шкалы.
    func overall(_ done: Int, of total: Int) -> Double {
        guard total > 0 else { return start }
        return start + (end - start) * min(1, max(0, Double(done) / Double(total)))
    }

    static func < (a: ScanStage, b: ScanStage) -> Bool { a.rawValue < b.rawValue }
}
