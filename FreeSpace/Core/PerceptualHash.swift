import Foundation

/// Отпечаток картинки (dHash): 64 бита, по 8 сравнений соседних пикселей в 8 строках.
enum PerceptualHash {
    static let width = 9
    static let height = 8

    /// `gray` — яркости уменьшенной до 9×8 картинки, построчно.
    static func make(gray: [UInt8]) -> UInt64? {
        guard gray.count == width * height else { return nil }
        var hash: UInt64 = 0
        for y in 0..<height {
            for x in 0..<(width - 1) {
                hash <<= 1
                if gray[y * width + x] > gray[y * width + x + 1] { hash |= 1 }
            }
        }
        return hash
    }

    static func distance(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }
}
