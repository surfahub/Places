import XCTest
@testable import Places

/// Deliberately cancellation-oblivious, to produce controlled late completions.
private actor ControlledPlaceSearch: PlaceSearching {
    private var pending: [String: CheckedContinuation<[Place], any Error>] = [:]
    private var waiters: [String: [CheckedContinuation<Void, Never>]] = [:]
    func search(_ query: String) async throws -> [Place] {
        try await withCheckedThrowingContinuation { continuation in
            precondition(pending[query] == nil)
            pending[query] = continuation
            for waiter in waiters.removeValue(forKey: query) ?? [] { waiter.resume() }
        }
    }
    func started(_ query: String) async {
        if pending[query] != nil { return }
        await withCheckedContinuation { waiters[query, default: []].append($0) }
    }
    func succeed(_ query: String, with places: [Place]) {
        guard let continuation = pending.removeValue(forKey: query) else { preconditionFailure("Request not registered") }
        continuation.resume(returning: places)
    }
    func fail(_ query: String) {
        guard let continuation = pending.removeValue(forKey: query) else { preconditionFailure("Request not registered") }
        continuation.resume(throwing: PlaceSearchError.unavailable)
    }
}

@MainActor
final class SearchStoreTests: XCTestCase {
    func testLatestQueryWinsWhenCancelledACompletesAfterB() async throws {
        let service = ControlledPlaceSearch()
        let store = SearchStore(demo: service, live: service)
        let a = try XCTUnwrap(store.submit("A")); await service.started("A")
        let b = try XCTUnwrap(store.submit("B")); await service.started("B")
        XCTAssertTrue(a.isCancelled)
        let current = [PlaceFixtures.featured[1]]
        await service.succeed("B", with: current); await b.value
        XCTAssertEqual(store.phase, .results(query: "B", places: current))
        await service.succeed("A", with: [PlaceFixtures.featured[0]]); await a.value
        XCTAssertEqual(store.phase, .results(query: "B", places: current))
    }

    func testLateFailureAfterReplacementCannotShowStaleError() async throws {
        let service = ControlledPlaceSearch()
        let store = SearchStore(demo: service, live: service)
        let a = try XCTUnwrap(store.submit("A")); await service.started("A")
        let b = try XCTUnwrap(store.submit("B")); await service.started("B")
        await service.succeed("B", with: []); await b.value
        await service.fail("A"); await a.value
        XCTAssertEqual(store.phase, .results(query: "B", places: []))
    }

    func testLateFailureWhileReplacementWorkingCannotClearTaskHandle() async throws {
        let service = ControlledPlaceSearch()
        let store = SearchStore(demo: service, live: service)
        let a = try XCTUnwrap(store.submit("A")); await service.started("A")
        let b = try XCTUnwrap(store.submit("B")); await service.started("B")
        let current = store.phase
        await service.fail("A"); await a.value
        XCTAssertEqual(store.phase, current)
        store.cancel(); XCTAssertTrue(b.isCancelled)
        await service.succeed("B", with: PlaceFixtures.featured); await b.value
        XCTAssertEqual(store.phase, .idle)
    }

    func testModeSwitchRevokesPendingRequestAndUsesInjectedLiveService() async throws {
        let demo = ControlledPlaceSearch(); let live = ControlledPlaceSearch()
        let store = SearchStore(demo: demo, live: live)
        let a = try XCTUnwrap(store.submit("demo")); await demo.started("demo")
        store.setMode(.live); XCTAssertEqual(store.phase, .idle); XCTAssertTrue(a.isCancelled)
        let b = try XCTUnwrap(store.submit("live")); await live.started("live")
        await live.succeed("live", with: []); await b.value
        await demo.succeed("demo", with: PlaceFixtures.featured); await a.value
        XCTAssertEqual(store.mode, .live); XCTAssertEqual(store.phase, .results(query: "live", places: []))
    }

    func testFailureRetryAndBlankQueryReset() async throws {
        let service = ControlledPlaceSearch(); let store = SearchStore(demo: service, live: service)
        XCTAssertEqual(store.places, PlaceFixtures.featured)
        let a = try XCTUnwrap(store.submit(" parks ")); await service.started("parks")
        await service.fail("parks"); await a.value
        XCTAssertEqual(store.phase, .failed(query: "parks", message: PlaceSearchError.unavailable.rawValue))
        let retry = try XCTUnwrap(store.retry()); await service.started("parks")
        await service.succeed("parks", with: [PlaceFixtures.featured[0]]); await retry.value
        XCTAssertEqual(store.phase, .results(query: "parks", places: [PlaceFixtures.featured[0]]))
        XCTAssertNil(store.submit("   ")); XCTAssertEqual(store.places, PlaceFixtures.featured)
    }

    func testConcreteOfflineFixtureFilteringAndRecoverableError() async throws {
        let service = DemoPlaceSearch(latency: .zero)
        let parks = try await service.search("parks")
        XCTAssertEqual(parks.map(\.id), ["demo-zilker", "demo-mayfield"])
        let none = try await service.search("no-such-place")
        XCTAssertTrue(none.isEmpty)
        do { _ = try await service.search("retry"); XCTFail("Expected synthetic failure") }
        catch let error as PlaceSearchError { XCTAssertEqual(error, .demoFailure) }
        let recovered = try await service.search("retry")
        XCTAssertEqual(recovered, PlaceFixtures.featured)
    }
}
