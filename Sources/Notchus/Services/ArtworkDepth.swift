import CoreImage
import Foundation
import ImageIO
import Vision

// Serialize Vision work so skipping tracks can't run several large masks at once.
actor ArtworkDepth {
    static let shared = ArtworkDepth()
    private let context = CIContext(options: [.cacheIntermediates: false])

    // Work on a tiny copy once per cover, not a screen-sized blur on each scroll frame.
    func ambience(for image: CGImage) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let scale = 128 / CGFloat(max(image.width, image.height))
        let small = CIImage(cgImage: image).transformed(by: .init(scaleX: scale, y: scale))
        let glow = small.clampedToExtent().applyingGaussianBlur(sigma: 12)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35])
        return context.createCGImage(glow, from: small.extent)
    }

    func foreground(for image: CGImage) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            let request = VNGenerateForegroundInstanceMaskRequest()
            // Bound the full-canvas mask allocation for very large album covers.
            let scale = min(1, 2048 / CGFloat(max(image.width, image.height)))
            let input = CIImage(cgImage: image).transformed(by: .init(scaleX: scale, y: scale))
            let handler = VNImageRequestHandler(ciImage: input)
            do {
                try handler.perform([request])
                guard !Task.isCancelled, let mask = request.results?.first,
                      !mask.allInstances.isEmpty else { return nil }
                // Preserve the canvas so aspect-fill aligns both layers pixel for pixel.
                let buffer = try mask.generateMaskedImage(ofInstances: mask.allInstances,
                                                          from: handler, croppedToInstancesExtent: false)
                let cutout = CIImage(cvPixelBuffer: buffer)
                return context.createCGImage(cutout, from: cutout.extent)
            } catch {
                return nil
            }
        }
    }

    // The small thumbnail is already in the player. Only request HD when expanded.
    func highResolutionCover(videoID: String) async -> CGImage? {
        guard videoID.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
              let url = URL(string: "https://i.ytimg.com/vi/\(videoID)/maxresdefault.jpg"),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 4)),
              (response as? HTTPURLResponse)?.statusCode == 200, !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width >= 720 else { return nil }
        return image
    }
}

// Test a few clock positions against a tiny alpha map of the visible crop.
// Prefer the center, allowing just the foot of the digits behind the subject.
struct ArtworkComposition {
    let offset: CGFloat
    let overlap: Bool
    static let centered = ArtworkComposition(offset: 0, overlap: false)

    static func fit(_ cutout: CGImage, to size: CGSize) -> Self {
        guard size.width > 0, size.height > 0,
              let map = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8,
                                  bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes = map.data?.assumingMemoryBound(to: UInt8.self) else { return .centered }
        defer { withExtendedLifetime(map) {} }
        let scale = max(size.width / CGFloat(cutout.width), size.height / CGFloat(cutout.height))
        let width = CGFloat(cutout.width) * scale / size.width * 100
        let height = CGFloat(cutout.height) * scale / size.height * 100
        let y = (100 - height) * (cutout.width > cutout.height ? 0.5 : 1)
        map.setBlendMode(.copy)
        map.draw(cutout, in: CGRect(x: (100 - width) / 2, y: y, width: width, height: height))

        let halfWidth = Int(ceil(20 * min(0.92, size.height / size.width)))
        let bottom = max(14, Int(7 + 21 * min(1, 0.92 * size.width / size.height)))
        let shifts = [0] + (1...27).flatMap { [-$0, $0] }
        for shift in shifts {
            let center = 50 + shift
            let columns = (center - halfWidth)...(center + halfWidth)
            let obstructed = columns.filter { x in
                (7..<(bottom - 5)).contains { y in bytes[(y * 100 + x) * 4 + 3] > 128 }
            }
            guard obstructed.count <= columns.count / 10 else { continue }
            let covered = columns.filter { x in bytes[(bottom * 100 + x) * 4 + 3] > 128 }.count
            if covered < columns.count / 4 {
                return ArtworkComposition(offset: CGFloat(shift) / 100, overlap: true)
            }
        }
        return .centered
    }
}
