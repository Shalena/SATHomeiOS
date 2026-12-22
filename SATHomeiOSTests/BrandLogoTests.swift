import SwiftUI
import Testing
@testable import SATHomeiOS

@Suite(.serialized)
@MainActor
struct BrandLogoTests {
    @Test func logoLoadsWithOriginalColorsTransparencyAndFixedSize() throws {
        let resource = try #require(UIImage(named: "SATLogo"))
        #expect(resource.size.width == resource.size.height)
        for size: CGFloat in [40, 120] {
            for dynamicType in [DynamicTypeSize.large, .accessibility5] {
                let renderer = ImageRenderer(content: SATBrandLogo(size: size)
                    .foregroundStyle(Color.blue)
                    .tint(.green)
                    .environment(\.dynamicTypeSize, dynamicType))
                renderer.scale = 3
                let image = try #require(renderer.uiImage)
                #expect(image.size == CGSize(width: size, height: size))
                let (width, height, pixels) = try rgba(image)
                #expect(pixels[3] == 0) // Original shape's transparent upper-left corner.
                #expect(pixels[(width * height - 1) * 4 + 3] == 0)
                let colors: [(Int, Int, Int)] = [(0, 0, 0), (254, 254, 254), (227, 30, 36)]
                for (r, g, b) in colors {
                    let found = stride(from: 0, to: pixels.count, by: 4).contains { index in
                        let redMatches = abs(Int(pixels[index]) - r) <= 1
                        let greenMatches = abs(Int(pixels[index + 1]) - g) <= 1
                        let blueMatches = abs(Int(pixels[index + 2]) - b) <= 1
                        return redMatches && greenMatches && blueMatches && pixels[index + 3] == 255
                    }
                    #expect(found, "Original logo color must survive ancestor foregroundStyle/tint.")
                }
                Attachment.record(try #require(image.pngData()),
                    named: "SATLogo-\(Int(size))pt-\(dynamicType == .large ? "standard" : "AX5").png")
            }
        }
    }

    @Test func nativeLaunchStoryboardUsesOneCentered120PointLogo() async throws {
        #expect(Bundle.main.object(forInfoDictionaryKey: "UILaunchStoryboardName") as? String == "LaunchScreen")
        #expect(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") == nil)
        let fonts = try #require(Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])
        #expect(fonts.count == 2)
        for dimensions in [CGSize(width: 375, height: 667), CGSize(width: 393, height: 852)] {
            let controller = try #require(UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController())
            let image = try await capture(controller: controller, size: dimensions)
            let view = try #require(controller.view)
            let images = descendants(view).compactMap { $0 as? UIImageView }
            #expect(images.count == 1)
            let logo = try #require(images.first)
            #expect(logo.image != nil)
            #expect(logo.bounds.size == CGSize(width: 120, height: 120))
            // UIKit rounds odd-sized view centers to the display pixel grid.
            let pixel = 1 / view.traitCollection.displayScale
            #expect(abs(logo.center.x - view.bounds.midX) <= pixel)
            #expect(abs(logo.center.y - view.bounds.midY) <= pixel)
            let centering = view.constraints.filter {
                ($0.firstAttribute == .centerX || $0.firstAttribute == .centerY)
                    && $0.firstItem === logo && $0.secondItem === view
            }
            #expect(centering.count == 2)
            #expect(centering.allSatisfy { $0.constant == 0 && $0.multiplier == 1 })
            #expect(view.backgroundColor == UIColor(named: "SATWhite"))
            #expect(logo.isUserInteractionEnabled == false)
            Attachment.record(try #require(image.pngData()), named: "LaunchStoryboard-\(Int(dimensions.width))pt.png")
        }
    }

    #if targetEnvironment(simulator)
    @Test func homeBrandingSnapshotsPreserveAllExistingHomeStates() async throws {
        for width: CGFloat in [375, 393] {
            for state in ["empty", "saved-list", "saved-grid", "storage-error"] {
                let suite = "BrandLogoTests.\(UUID().uuidString)"
                let defaults = try #require(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                if state.hasPrefix("saved") {
                    let home = SATHome(id: UUID(), name: "Мій дім", devices: [
                        SavedSATDevice(serialNumber: 1258, productID: 0x0405, peripheralID: UUID())
                    ])
                    defaults.set(try JSONEncoder().encode(home), forKey: "SC001.home.v1")
                    defaults.set(state == "saved-grid", forKey: "homeDeviceLayout")
                } else if state == "storage-error" {
                    defaults.set(Data("invalid JSON".utf8), forKey: "SC001.home.v1")
                }
                let coordinator = Coordinator(defaults: defaults)
                #expect(coordinator.storageError == (state == "storage-error"))
                for dynamicType in [DynamicTypeSize.large, .accessibility5] {
                    let content = HomeView(coordinator: coordinator)
                        .defaultAppStorage(defaults)
                        .satFont(.body)
                        .foregroundStyle(SATStyle.ink)
                        .environment(\.dynamicTypeSize, dynamicType)
                        .environment(\.locale, Locale(identifier: "uk_UA"))
                    let controller = UIHostingController(rootView: content)
                    let image = try await capture(controller: controller,
                        size: CGSize(width: width, height: width == 375 ? 667 : 852))
                    Attachment.record(try #require(image.pngData()),
                        named: "HOME-\(state)-\(Int(width))pt-\(dynamicType == .large ? "standard" : "AX5").png")
                }
            }
        }
    }
    #endif

    private func capture(controller: UIViewController, size: CGSize) async throws -> UIImage {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKey() }
        // Wait only in the test harness for UIKit layout, never during app startup.
        try await Task.sleep(for: .milliseconds(50))
        let view = try #require(controller.view)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
    }

    private func descendants(_ view: UIView) -> [UIView] {
        view.subviews.flatMap { [$0] + descendants($0) }
    }

    private func rgba(_ image: UIImage) throws -> (Int, Int, [UInt8]) {
        let source = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: source.width * source.height * 4)
        let success = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: source.width, height: source.height,
                bitsPerComponent: 8, bytesPerRow: source.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
            return true
        }
        #expect(success)
        return (source.width, source.height, pixels)
    }
}
