import CoreText
import SwiftUI
import Testing
@testable import SATHomeiOS

@MainActor
struct TypographyTests {
    @Test func bundledFontsAreRegisteredAndHaveApprovedAxes() throws {
        let resources = try #require(Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])
        #expect(resources == ["Typography/NunitoSans-Variable.ttf", "Typography/Montserrat-Variable.ttf"])
        for path in resources {
            let url = try #require(Bundle.main.url(forResource: path, withExtension: nil))
            #expect(try Data(contentsOf: url).count > 500_000)
        }
        for style in SATTypography.allCases {
            let registered = try #require(UIFont(name: style.postScriptName, size: style.pointSize))
            #expect(registered.familyName == (style.isHeading ? "Nunito Sans" : "Montserrat"))
            let font = style.uiFont()
            #expect(font.familyName == registered.familyName)
            let axes = try #require(CTFontCopyVariation(font) as? [NSNumber: NSNumber])
            let definitions = try #require(CTFontCopyVariationAxes(font) as? [[String: Any]])
            func effectiveAxis(_ identifier: Int) -> Double? {
                // CoreText omits axes that remain at their default value.
                axes[NSNumber(value: identifier)]?.doubleValue
                    ?? definitions.first {
                        ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.intValue == identifier
                    }?[kCTFontVariationAxisDefaultValueKey as String] as? Double
            }
            #expect(axes[NSNumber(value: 0x77676874)]?.doubleValue == Double(style.weight))
            if style.isHeading {
                #expect(effectiveAxis(0x77647468) == 100)
                #expect(effectiveAxis(0x6F70737A) == 12)
                #expect(effectiveAxis(0x59544C43) == 500)
            }
        }
    }

    @Test func stylesMatchApprovedSizesAndDistinctRoles() {
        let expected: [(SATTypography, CGFloat, CGFloat, Font.TextStyle)] = [
            (.homeTitle, 22, 800, .title2), (.screenTitle, 22, 800, .title2),
            (.navigation, 20, 800, .headline), (.section, 18, 800, .title3),
            (.device, 16, 800, .headline), (.alertTitle, 15, 800, .headline),
            (.deviceGrid, 14, 800, .headline), (.body, 14, 400, .body),
            (.secondary, 11.5, 400, .subheadline), (.caption, 10.5, 500, .caption),
            (.metric, 25, 400, .largeTitle), (.metricGrid, 21, 400, .title),
            (.unit, 19, 400, .title3), (.button, 16, 600, .body),
            (.smallButton, 11.5, 600, .caption), (.status, 11, 600, .caption)
        ]
        #expect(SATTypography.allCases.count == expected.count)
        for (style, size, weight, textStyle) in expected {
            #expect(style.pointSize == size)
            #expect(style.uiFont().pointSize == size)
            #expect(style.weight == weight)
            #expect(style.textStyle == textStyle)
        }
    }

    @Test func ukrainianAndSupportedLanguageGlyphsDoNotFallBack() {
        let sample = "ҐґЄєІіЇїУкраїнськаEnglishРусскийЁёЪъЫыЭэ’'ʼ°СCкВт0123456789"
        for style in SATTypography.allCases {
            let font = style.uiFont()
            for character in sample {
                let text = String(character) as CFString
                let fallback = CTFontCreateForString(font, text, CFRange(location: 0, length: CFStringGetLength(text)))
                #expect(CTFontCopyFamilyName(fallback) as String == font.familyName)
            }
        }
    }

    @Test func swiftUIStylesRespondToDynamicTypeEnvironment() throws {
        for style in SATTypography.allCases {
            func height(_ size: DynamicTypeSize) throws -> CGFloat {
                let content = Text("Ґґ Єє Іі Її 23 °C 2 кВт")
                    .satFont(style)
                    .fixedSize()
                    .environment(\.dynamicTypeSize, size)
                let renderer = ImageRenderer(content: content)
                return try #require(renderer.uiImage).size.height
            }
            let normal = try height(.large)
            let increased = try height(.accessibility5)
            #expect(increased > normal * 1.5)
        }
    }

    #if targetEnvironment(simulator)
    @Test func savedHomeTypographySnapshotsUseIsolatedStorage() async throws {
        let suiteName = "TypographySnapshots.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let home = SATHome(id: UUID(), name: "Мій затишний дім — Ґанок, їдальня та єдина вітальня", devices: [
            SavedSATDevice(serialNumber: 1258, productID: 0x0405, peripheralID: UUID()),
            SavedSATDevice(serialNumber: 1259, productID: 0x0405, peripheralID: UUID())
        ])
        defaults.set(try JSONEncoder().encode(home), forKey: "SC001.home.v1")
        let coordinator = Coordinator(defaults: defaults)
        #expect(coordinator.home?.devices.count == 2)
        for width: CGFloat in [375, 393] {
            for grid in [false, true] {
                for size in [DynamicTypeSize.large, .accessibility5] {
                    defaults.set(grid, forKey: "homeDeviceLayout")
                    let content = HomeView(coordinator: coordinator)
                        .defaultAppStorage(defaults)
                        .satFont(.body)
                        .foregroundStyle(SATStyle.ink)
                        .background(SATStyle.surface)
                        .environment(\.dynamicTypeSize, size)
                        .environment(\.locale, Locale(identifier: "uk_UA"))
                    // ImageRenderer does not draw the scroll view's content.
                    // Host the real view so the snapshots include the saved list/grid.
                    let image = try await hostedSnapshot(content, width: width, height: width == 375 ? 667 : 852)
                    let png = try #require(image.pngData())
                    #expect(image.size.width == width)
                    Attachment.record(png, named: "HOME-saved-\(Int(width))-\(grid ? "grid" : "list")-\(size == .large ? "standard" : "AX5").png")
                    if size.isAccessibilitySize {
                        let bottom = try await hostedSnapshot(content, width: width, height: width == 375 ? 667 : 852,
                                                              scrollToBottom: true)
                        Attachment.record(try #require(bottom.pngData()),
                            named: "HOME-saved-\(Int(width))-\(grid ? "grid" : "list")-AX5-bottom.png")
                    }
                }
            }
        }
    }

    private func hostedSnapshot<Content: View>(_ content: Content, width: CGFloat, height: CGFloat,
                                               scrollToBottom: Bool = false) async throws -> UIImage {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousKeyWindow = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.overrideUserInterfaceStyle = .light
        let controller = UIHostingController(rootView: content)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            previousKeyWindow?.makeKey()
        }
        try await Task.sleep(for: .milliseconds(50))
        let view = try #require(controller.view)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        if scrollToBottom {
            func scrollView(in view: UIView) -> UIScrollView? {
                if let scroll = view as? UIScrollView { return scroll }
                return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
            }
            let scroll = try #require(scrollView(in: view))
            #expect(scroll.contentSize.height > scroll.bounds.height)
            let offset = max(-scroll.adjustedContentInset.top,
                             scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
            scroll.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
            try await Task.sleep(for: .milliseconds(50))
            view.layoutIfNeeded()
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let cgImage = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let drew = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: cgImage.width, height: cgImage.height,
                                          bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            return true
        }
        #expect(drew)
        let darkPixels = stride(from: 0, to: pixels.count, by: 4).filter {
            pixels[$0] < 100 && pixels[$0 + 1] < 100 && pixels[$0 + 2] < 100 && pixels[$0 + 3] > 200
        }.count
        #expect(darkPixels > 100, "Snapshot must include content, not only the bottom action.")
        return image
    }
    #endif

    @Test func customButtonsWrapWithoutCappingDynamicType() throws {
        for size in [DynamicTypeSize.large, .accessibility5] {
            for enabled in [true, false] {
                let content = VStack(spacing: 12) {
                    Button("Додати пристрій") {}.buttonStyle(SATPrimaryButtonStyle())
                    Button("Відновити доступ") {}.buttonStyle(SATSecondaryButtonStyle())
                }
                .disabled(!enabled)
                .environment(\.dynamicTypeSize, size)
                .frame(width: 327)
                let renderer = ImageRenderer(content: content)
                let image = try #require(renderer.uiImage)
                #expect(image.size.height >= (size == .large ? 100 : 200))
                Attachment.record(try #require(image.pngData()),
                    named: "Buttons-\(enabled ? "enabled" : "disabled")-\(size == .large ? "standard" : "AX5").png")
            }
        }
    }

    @Test func deviceIdentityComponentTypographySnapshots() throws {
        for size in [DynamicTypeSize.large, .accessibility5] {
            let content = SATDeviceIdentityView(serialNumber: 4_294_967_295, productID: 0x0405)
                .environment(\.dynamicTypeSize, size)
                .foregroundStyle(SATStyle.ink)
                .frame(width: 327)
            let renderer = ImageRenderer(content: content)
            let image = try #require(renderer.uiImage)
            Attachment.record(try #require(image.pngData()),
                named: "DDET-identity-component-\(size == .large ? "standard" : "AX5").png")
        }
    }
}
