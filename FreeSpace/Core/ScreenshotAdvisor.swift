import Foundation

/// Решает по тексту, похож ли скриншот на важный. Сомнение всегда в пользу «оставить».
enum ScreenshotAdvisor {
    private static let rules: [(label: String, words: Set<String>, stems: [String])] = [
        ("Билет", ["рейс", "gate"], ["билет", "посадочн", "boarding", "flight", "ticket"]),
        ("Бронь", ["бронь", "брони"], ["брониров", "забронир", "booking", "reservation"]),
        ("Оплата", ["чек", "чека", "счёт", "счет", "iban"], ["оплат", "оплач", "квитанц", "перевод", "платеж", "платёж", "receipt", "invoice", "payment"]),
        ("Пароль", ["код", "коды", "code", "codes", "пин", "pin", "логин", "login"], ["парол", "password", "passcode"]),
        ("Документ", ["иин", "инн", "жсн", "договор", "договора", "договору", "договором", "договоре", "договоры", "договоров"], ["паспорт", "удостоверен", "снилс", "полис", "справк", "passport", "contract"])
    ]

    /// Метка для важного скриншота или nil.
    static func label(text: String, hasCode: Bool) -> String? {
        if hasCode { return "QR-код" }
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        return rules.first { rule in
            words.contains { word in rule.words.contains(word) || rule.stems.contains { word.hasPrefix($0) } }
        }?.label
    }

    /// «Билет и QR-код останутся». Если важных больше двух видов, только число.
    static func summary(kept notes: [String]) -> String? {
        let kinds = Array(Set(notes)).sorted()
        switch (notes.count, kinds.count) {
        case (0, _): return nil
        case (1, _): return "\(kinds[0]) останется"
        case (2, 2):
            let second = kinds[1] == "QR-код" ? kinds[1] : kinds[1].lowercased()
            return "\(kinds[0]) и \(second) останутся"
        default: return "Похожих на важные останется: \(notes.count)"
        }
    }

    /// Снимки, снятые раньше `cutoff`. Избранное и снимки без даты не трогаем.
    static func older(than cutoff: Date, in items: [MediaItem]) -> [MediaItem] {
        items.filter { !$0.isFavorite && ($0.createdAt ?? .distantFuture) < cutoff }
    }
}
