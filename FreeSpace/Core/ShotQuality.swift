import Foundation

/// Измерения одного кадра. Сами по себе ничего не значат, сравнивать можно только похожие кадры между собой.
struct ShotQuality: Codable, Hashable, Sendable {
    var sharpness = 0.0
    /// 1: нет провалов в чёрное и белое, 0: засвечен или слишком тёмный весь кадр.
    var light = 1.0
    var faces = 0
    /// Средняя оценка лиц от Vision: резкость, поворот, выражение, свет.
    var faceQuality = 0.0
    /// Средняя открытость глаз, от 0 до 1.
    var eyes = 0.0

    /// Почему кадр лучше остальных.
    enum Reason: Hashable, Sendable {
        case chosen, favorite, edited, resolution, eyes, face, sharpness, light, alike
    }

    /// Разница меньше этой не видна глазом, такие кадры считаются равными.
    static let margin = 0.03

    /// Слагаемые оценки каждого кадра относительно лучшего в группе. Порядок совпадает с `shots`.
    static func parts(_ shots: [ShotQuality]) -> [[Reason: Double]] {
        let sharp = shots.map(\.sharpness).max() ?? 0
        let face = shots.map(\.faceQuality).max() ?? 0
        let faces = shots.map(\.faces).max() ?? 0
        func share(_ value: Double, _ best: Double) -> Double { best > 0 ? value / best : 1 }
        return shots.map { shot in
            guard faces > 0 else {
                return [.sharpness: 0.85 * share(shot.sharpness, sharp), .light: 0.15 * shot.light]
            }
            // Если лицо отвернулось или пропало, его глаза считаются закрытыми.
            let present = Double(shot.faces) / Double(faces)
            return [
                .eyes: 0.3 * shot.eyes * present,
                .face: 0.35 * share(shot.faceQuality, face) * present,
                .sharpness: 0.25 * share(shot.sharpness, sharp),
                .light: 0.1 * shot.light
            ]
        }
    }

    // MARK: Измерения по серой картинке

    /// Резкость самых чётких участков, чтобы размытый фон портрета не снижал оценку.
    static func sharpness(gray: UnsafeBufferPointer<UInt8>, width: Int, height: Int) -> Double {
        let columns = 12, rows = 12
        guard width >= columns * 4, height >= rows * 4, gray.count >= width * height else { return 0 }
        var tiles: [Double] = []
        tiles.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x0 = max(1, column * width / columns), x1 = min(width - 1, (column + 1) * width / columns)
                let y0 = max(1, row * height / rows), y1 = min(height - 1, (row + 1) * height / rows)
                var sum = 0, squares = 0
                for y in y0..<y1 {
                    let line = y * width
                    for x in x0..<x1 {
                        let i = line + x
                        let edge = 4 * Int(gray[i]) - Int(gray[i - 1]) - Int(gray[i + 1])
                            - Int(gray[i - width]) - Int(gray[i + width])
                        sum += edge
                        squares += edge * edge
                    }
                }
                let count = Double((x1 - x0) * (y1 - y0)), mean = Double(sum) / count
                tiles.append(max(0, Double(squares) / count - mean * mean).squareRoot())
            }
        }
        let best = tiles.sorted(by: >).prefix(tiles.count / 4)
        return best.reduce(0, +) / Double(best.count)
    }

    static func light(gray: UnsafeBufferPointer<UInt8>) -> Double {
        guard !gray.isEmpty else { return 1 }
        var lost = 0
        for value in gray where value < 6 || value > 249 { lost += 1 }
        return 1 - Double(lost) / Double(gray.count)
    }

    /// Открытость глаза по его контуру: высота относительно ширины. Наклон головы не мешает.
    static func eyeOpenness(_ points: [(x: Double, y: Double)]) -> Double {
        var width = 0.0, axis = (x: 1.0, y: 0.0)
        for (i, a) in points.enumerated() {
            for b in points[(i + 1)...] {
                let dx = b.x - a.x, dy = b.y - a.y, length = (dx * dx + dy * dy).squareRoot()
                if length > width { width = length; axis = (dx / length, dy / length) }
            }
        }
        guard width > 0 else { return 0 }
        let across = points.map { $0.y * axis.x - $0.x * axis.y }
        let ratio = (across.max()! - across.min()!) / width
        return min(1, max(0, (ratio - 0.12) / 0.16))
    }
}
