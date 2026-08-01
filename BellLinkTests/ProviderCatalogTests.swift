import XCTest
@testable import Bell_Link

#if os(macOS)
import AppKit
import SwiftUI
#endif

@MainActor
final class ProviderCatalogTests: XCTestCase {
    func testConnectableProvidersComeFromTheCanonicalRegistry() {
        let engine = AgentEngine()
        let providers = engine.connectableProviders
        let ids = providers.map(\.id)

        XCTAssertFalse(providers.isEmpty)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.contains(ProviderID.openai))
        XCTAssertTrue(ids.contains(ProviderID.anthropic))
        XCTAssertTrue(ids.contains(ProviderID.gemini))
        XCTAssertFalse(ids.contains(ProviderID.custom))
        XCTAssertTrue(providers.allSatisfy { AgentEngine.requiresAPIKey($0.id) })
    }

    func testConnectSheetKeepsTheSharedEngineStore() {
        let engine = AgentEngine()
        let sheet = ConnectProviderSheet(engine: engine)

        XCTAssertTrue(sheet.engine === engine)
        XCTAssertEqual(
            sheet.engine.connectableProviders.map(\.id),
            engine.connectableProviders.map(\.id)
        )
    }

    func testProviderCatalogLoadStatesAreExplicitAndDistinct() {
        let states: [ProviderCatalogLoadState] = [.loading, .loaded, .empty, .failed]

        XCTAssertEqual(Set(states).count, 4)
    }

    func testTemporaryCredentialRoundTripUsesKeychainAndNeverStoresWhitespace() {
        let key = "belllink-test-\(UUID().uuidString)"
        defer { _ = Keychain.set(nil, for: key) }

        XCTAssertTrue(Keychain.set("  mocked-provider-secret  ", for: key))
        XCTAssertEqual(Keychain.get(key), "mocked-provider-secret")
        XCTAssertEqual(Keychain.commitAction(for: "   "), .preserve)
        XCTAssertEqual(Keychain.commitAction(for: "  next-secret  "), .store("next-secret"))
    }

    func testThemeHexInputSupportsShortFormsAndRejectsTypos() {
        XCTAssertEqual(ThemeColor(validatedHex: "#abc")?.hexString, "#AABBCC")
        XCTAssertEqual(ThemeColor(validatedHex: "#abcd")?.hexString, "#AABBCCDD")
        XCTAssertEqual(ThemeColor(validatedHex: " 11223380 ")?.hexString, "#11223380")
        XCTAssertNil(ThemeColor(validatedHex: "#12"))
        XCTAssertNil(ThemeColor(validatedHex: "#GGG"))
    }

    #if os(macOS)
    func testGlassChromeRendersAcrossAppearanceAndAccessibilityVariants() {
        let variants: [(name: String, scheme: ColorScheme, reduced: Bool)] = [
            ("light-glass", .light, false),
            ("dark-glass", .dark, false),
            ("light-reduced", .light, true),
            ("dark-reduced", .dark, true),
        ]

        for variant in variants {
            let surface = ZStack {
                (variant.scheme == .dark ? Color.black : Color.white)
                BellGlassBarBackground(
                    tint: variant.scheme == .dark ? Color.black : Color.white,
                    separator: variant.scheme == .dark ? Color.white : Color.black,
                    tintOpacity: 0.28,
                    reduceTransparency: variant.reduced
                )
            }
            .frame(width: 360, height: 72)
            .environment(\.colorScheme, variant.scheme)

            let host = NSHostingView(rootView: surface)
            host.frame = NSRect(x: 0, y: 0, width: 360, height: 72)
            host.layoutSubtreeIfNeeded()

            let representation = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 360,
                pixelsHigh: 72,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bitmapFormat: [],
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
            XCTAssertNotNil(representation)
            guard let representation else { continue }

            host.cacheDisplay(in: host.bounds, to: representation)
            guard let png = representation.representation(using: .png, properties: [:]) else {
                XCTFail("Could not render \(variant.name)")
                continue
            }

            XCTAssertGreaterThan(png.count, 256, "Rendered \(variant.name) chrome is unexpectedly empty")
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            attachment.name = "Glass chrome — \(variant.name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
    #endif
}
