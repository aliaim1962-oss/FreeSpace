enum Plural {
    /// «1 файл», «2 файла», «5 файлов».
    static func ru(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let word: String
        switch (n % 10, n % 100) {
        case (_, 11...14): word = many
        case (1, _): word = one
        case (2...4, _): word = few
        default: word = many
        }
        return "\(n) \(word)"
    }
}
