import Foundation
import ImageIO
for path in CommandLine.arguments.dropFirst() {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    print("FACE", (path as NSString).lastPathComponent, ShotAnalyzer.measure(image).map { "\($0)" } ?? "nil")
}
