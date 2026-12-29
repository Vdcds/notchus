// swiftc -parse-as-library Sources/Notchus/Services/ArtworkDepth.swift Tests/ArtworkDepthTests.swift -o /tmp/artwork-tests && /tmp/artwork-tests
import CoreGraphics

@main
struct ArtworkDepthTests {
    static func main() {
        let screen = CGSize(width: 1600, height: 1000)
        func fit(_ subject: CGRect) -> ArtworkComposition {
            let context = CGContext(data: nil, width: 160, height: 100, bitsPerComponent: 8,
                                    bytesPerRow: 640, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.clear(CGRect(x: 0, y: 0, width: 160, height: 100))
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(subject)
            return .fit(context.makeImage()!, to: screen)
        }

        let low = fit(CGRect(x: 78, y: 0, width: 6, height: 74))
        precondition(low.overlap && low.offset == 0)
        let right = fit(CGRect(x: 75, y: 60, width: 85, height: 40))
        let left = fit(CGRect(x: 0, y: 60, width: 85, height: 40))
        precondition(right.overlap && right.offset < 0)
        precondition(left.overlap && left.offset > 0)

        let full = fit(CGRect(x: 0, y: 0, width: 160, height: 100))
        precondition(!full.overlap && full.offset == 0)
        print("Artwork composition tests passed")
    }
}
