import CoreText
import SwiftUI
import Testing
@testable import SATHomeiOS

@MainActor
struct AppearanceTests {
    @Test func semanticColorsMatchBothApprovedThemes() throws {
        let colors: [(String, UInt32, UInt32)] = [
            ("Background", 0xF0F2F3, 0x222629), ("Surface", 0xFFFFFF, 0x303538),
            ("PrimaryText", 0x1F2427, 0xF6F7F7), ("SecondaryText", 0x454E52, 0xC3C9CC),
            ("Divider", 0xC7CBCD, 0x626B70), ("SegmentedBackground", 0xDDE0E2, 0x3B4043),
            ("SegmentedSelected", 0xFFFFFF, 0x575F64), ("WarningSurface", 0xF1E6E6, 0x382322),
            ("WarningTitle", 0x4F0B0B, 0xF8E9E8), ("WarningBody", 0x4D3A3A, 0xE5CECB),
            ("WarningDivider", 0xAF7A7A, 0x986465), ("WarningButton", 0x4F0B0B, 0x4F0B0B),
            ("WarningButtonBorder", 0x4F0B0B, 0x9B6461), ("UnavailableStatus", 0x677177, 0xADB5BA),
            ("DisabledControl", 0xE6E9EB, 0x424A4E), ("OperationalAccent", 0x12879F, 0x12879F),
            ("ActiveStatus", 0x12879F, 0x72CCD8), ("AddReadyStatus", 0x086D82, 0x75CDD8)
        ]
        for (name, light, dark) in colors {
            for (style, expected) in [(UIUserInterfaceStyle.light, light), (.dark, dark)] {
                let color = try #require(UIColor(named: "SAT" + name))
                    .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                #expect(color.getRed(&r, green: &g, blue: &b, alpha: &a))
                #expect(abs(r - CGFloat((expected >> 16) & 255) / 255) < 0.00001)
                #expect(abs(g - CGFloat((expected >> 8) & 255) / 255) < 0.00001)
                #expect(abs(b - CGFloat(expected & 255) / 255) < 0.00001)
                #expect(a == 1)
            }
        }
        for (name, expected) in [("SATWhite", UIColor.white), ("SATBlack", UIColor.black)] {
            let source = try #require(UIColor(named: name))
            let light = source.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            let dark = source.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            #expect(light == dark)
            #expect(light.cgColor.components == expected.cgColor.converted(to: CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil)?.components)
        }
    }

    @Test func themePreferenceIsSeparateFromHomeAndUnknownValuesFollowSystem() throws {
        let suite = "I19Theme.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("unchanged-home", forKey: "SC001.home.v1")
        #expect(SATAppearanceMode.resolve("not-a-mode") == .system)
        #expect(SATAppearanceMode.resolve("").colorScheme == nil)
        for mode in SATAppearanceMode.allCases {
            defaults.set(mode.rawValue, forKey: "appearanceMode")
            let reopened = try #require(UserDefaults(suiteName: suite))
            #expect(SATAppearanceMode.resolve(reopened.string(forKey: "appearanceMode") ?? "") == mode)
            #expect(reopened.string(forKey: "SC001.home.v1") == "unchanged-home")
        }
    }

    @Test func interIsNotRegisteredOrBundled() throws {
        let fonts = try #require(Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])
        #expect(fonts.count == 2)
        #expect(fonts.allSatisfy { !$0.contains("Inter") })
        #expect(Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") == nil)
    }

    @Test func nativeLoaderGeometryAndReduceMotionRemainCanonical() throws {
        #expect(SATMotionGeometry.loaderViewBox.midX == SATMotionGeometry.loaderPivot.x)
        #expect(SATMotionGeometry.loaderViewBox.midY == SATMotionGeometry.loaderPivot.y)
        #expect(SATMotionGeometry.loaderAngle(elapsed: 0, reduceMotion: false) == 90)
        #expect(abs(SATMotionGeometry.loaderAngle(elapsed: 0.48, reduceMotion: false) - 180) < 0.0001)
        #expect(SATMotionGeometry.loaderAngle(elapsed: 10, reduceMotion: true) == 90)
        #expect(SATMotionGeometry.pulse(elapsed: 0, reduceMotion: false).opacity == 0.48)
        #expect(abs(SATMotionGeometry.pulse(elapsed: 0.8, reduceMotion: false).scale - 1.025) < 0.00001)
        #expect(SATMotionGeometry.pulse(elapsed: 0.8, reduceMotion: true).opacity == 1)
        let anchor = try #require(UIImage(named: "SATLoaderAnchor"))
        let ring = try #require(UIImage(named: "SATLoaderRing"))
        #expect(anchor.size == ring.size)
        #expect(anchor.size.width == anchor.size.height)
    }

    @Test func unknownProductIDsNeverAcquireUnapprovedPicturesOrMetrics() {
        #expect(SATProductRegistry().presentation(for: 0x0405) == nil)
        #expect(SATProductRegistry().presentation(for: nil) == nil)
        let registry = SATProductRegistry(approvedProducts: [
            123: .init(name: "Термостат", artwork: .thermostat, unit: "°C")
        ])
        #expect(registry.presentation(for: 123)?.artwork == .thermostat)
        #expect(registry.presentation(for: 0x0405) == nil)
    }
}
