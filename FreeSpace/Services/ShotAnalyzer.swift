import CoreGraphics
import Vision

/// Измеряет качество кадра прямо на iPhone: резкость, свет, лица и открытые глаза.
enum ShotAnalyzer {
    /// Лица мельче этого слишком неточны, чтобы судить о глазах.
    private static let minFaceSide = 60.0

    static func measure(_ image: CGImage) -> ShotQuality? {
        let width = image.width, height = image.height
        var gray = [UInt8](repeating: 0, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }

        var result = ShotQuality()
        gray.withUnsafeBufferPointer {
            result.sharpness = ShotQuality.sharpness(gray: $0, width: width, height: height)
            result.light = ShotQuality.light(gray: $0)
        }

        let landmarks = VNDetectFaceLandmarksRequest(), capture = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        #if targetEnvironment(simulator)
        // На симуляторе нет нейропроцессора.
        for request in [landmarks, capture] as [VNRequest] {
            if let cpu = try? request.supportedComputeStageDevices[.main]?.first(where: { if case .cpu = $0 { true } else { false } }) {
                request.setComputeDevice(cpu, for: .main)
            }
        }
        #endif
        // Если поиск лиц не сработал, кадр нельзя честно сравнить с другими.
        guard (try? handler.perform([capture])) != nil else { return nil }
        let size = CGSize(width: width, height: height)
        let found = (capture.results ?? []).filter { $0.boundingBox.width * size.width >= minFaceSide }
        guard !found.isEmpty else { return result }
        // Глаза ищем только на найденных лицах, второй раз весь кадр не просматривается.
        landmarks.inputFaceObservations = found
        guard (try? handler.perform([landmarks])) != nil, let faces = landmarks.results, !faces.isEmpty else { return nil }
        result.faces = faces.count
        let grades = found.compactMap(\.faceCaptureQuality).map(Double.init)
        if !grades.isEmpty { result.faceQuality = grades.reduce(0, +) / Double(grades.count) }
        result.eyes = faces.reduce(0) { $0 + eyes($1, size) } / Double(faces.count)
        return result
    }

    private static func eyes(_ face: VNFaceObservation, _ size: CGSize) -> Double {
        let open = [face.landmarks?.leftEye, face.landmarks?.rightEye].compactMap { $0 }.map { eye in
            ShotQuality.eyeOpenness(eye.pointsInImage(imageSize: size).map { (Double($0.x), Double($0.y)) })
        }
        return open.isEmpty ? 0 : open.reduce(0, +) / Double(open.count)
    }
}
