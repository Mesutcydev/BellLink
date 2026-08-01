import XCTest
@testable import Bell_Link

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
}
