import SwiftUI
import Testing
@testable import SATHomeiOS

@MainActor
struct ColorBookTests {
    @Test func compiledAssetsMatchApprovedSRGBPaletteAndAccentAlias() throws {
        let expected: [(String, Int, Int, Int)] = [
            ("SATRed", 227, 0, 15), ("SATBlack", 0, 0, 0),
            ("SATWhite", 255, 255, 255), ("SATGraphite", 69, 78, 82),
            ("SATTeal", 18, 135, 159), ("SATGray", 199, 203, 205),
            ("SATLightGray", 240, 242, 243), ("AccentColor", 227, 0, 15)
        ]
        for (name, red, green, blue) in expected {
            let color = try #require(UIColor(named: name))
                .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            var r: CGFloat = 0
            var g: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            #expect(color.getRed(&r, green: &g, blue: &b, alpha: &a))
            #expect(abs(r - CGFloat(red) / 255) < 0.00001)
            #expect(abs(g - CGFloat(green) / 255) < 0.00001)
            #expect(abs(b - CGFloat(blue) / 255) < 0.00001)
            #expect(a == 1)
        }
    }

    @Test func legacyIconMasksKeepDimensionsAndTransparentBackground() throws {
        for (name, width, height) in [("SATSettings", 24, 24), ("SATBluetooth", 14, 22), ("SATEmptyHome", 48, 48)] {
            let content = SATStyle.icon(name)
                .foregroundStyle(SATStyle.information)
                .frame(width: CGFloat(width), height: CGFloat(height))
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1
            renderer.isOpaque = false
            let image = try #require(renderer.uiImage?.cgImage)
            #expect(image.width == width)
            #expect(image.height == height)
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
                guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            #expect(rendered)
            let alpha = stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
            #expect(alpha.contains(0))
            #expect(alpha.contains { $0 >= 250 })
            #expect(alpha.filter { $0 > 0 }.count < width * height)
        }
    }
}
