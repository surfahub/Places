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

/// A sleeper that intentionally ignores cancellation until a test releases it.
private actor ControlledDebounce {
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var count = 0

    func wait() async {
        await withCheckedContinuation { continuation in
            count += 1
            pending[count] = continuation
            let ready = waiters.filter { $0.0 <= count }
            waiters.removeAll { $0.0 <= count }
            for waiter in ready { waiter.1.resume() }
        }
    }
    func started(_ number: Int) async {
        if count >= number { return }
        await withCheckedContinuation { waiters.append((number, $0)) }
    }
    func release(_ number: Int) {
        guard let continuation = pending.removeValue(forKey: number) else { preconditionFailure("Unknown debounce") }
        continuation.resume()
    }
}

/// Requests are indexed by invocation, not query text, so A→B→A can overlap.
private actor IndexedPlaceSearch: PlaceSearching {
    private var pending: [Int: CheckedContinuation<[Place], any Error>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var queries: [String] = []

    func search(_ query: String) async throws -> [Place] {
        try await withCheckedThrowingContinuation { continuation in
            queries.append(query)
            pending[queries.count] = continuation
            let ready = waiters.filter { $0.0 <= queries.count }
            waiters.removeAll { $0.0 <= queries.count }
            for waiter in ready { waiter.1.resume() }
        }
    }
    func started(_ number: Int) async {
        if queries.count >= number { return }
        await withCheckedContinuation { waiters.append((number, $0)) }
    }
    func succeed(_ number: Int, with places: [Place]) {
        guard let continuation = pending.removeValue(forKey: number) else { preconditionFailure("Unknown request") }
        continuation.resume(returning: places)
    }
    func fail(_ number: Int) {
        guard let continuation = pending.removeValue(forKey: number) else { preconditionFailure("Unknown request") }
        continuation.resume(throwing: PlaceSearchError.unavailable)
    }
}

extension SearchStoreTests {
    func testOptInDemoOnlyAndLiveSubmitBypassesDelay() async throws {
        let demo = IndexedPlaceSearch(), live = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: demo, live: live, waitForDebounce: { await delay.wait() })
        XCTAssertNil(store.queryChanged("A"))
        XCTAssertEqual(store.places, PlaceFixtures.featured)
        XCTAssertNil(store.setAutomaticDemoSearch(true, currentQuery: ""))
        XCTAssertTrue(store.automaticDemoSearch)
        store.setMode(.live)
        XCTAssertNil(store.queryChanged("never sent"))
        XCTAssertEqual(store.phase, .idle)
        let explicit = try XCTUnwrap(store.submit("explicit"))
        await live.started(1)
        await live.succeed(1, with: []); await explicit.value
        let demoQueries = await demo.queries
        let liveQueries = await live.queries
        let delays = await delay.count
        XCTAssertEqual(demoQueries, [])
        XCTAssertEqual(liveQueries, ["explicit"])
        XCTAssertEqual(delays, 0)
    }

    func testCancelledDebounceWakeCannotStartService() async throws {
        let service = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: service, live: service, waitForDebounce: { await delay.wait() })
        let a = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "A"))
        await delay.started(1)
        let b = try XCTUnwrap(store.queryChanged("B"))
        await delay.started(2)
        XCTAssertTrue(a.isCancelled)
        let current = store.phase
        guard case .debouncing = current else { return XCTFail("Expected a pending debounce") }
        await delay.release(1); await a.value
        let before = await service.queries
        XCTAssertEqual(before, [])
        XCTAssertEqual(store.phase, current)
        await delay.release(2); await service.started(1)
        let after = await service.queries
        XCTAssertEqual(after, ["B"])
        await service.succeed(1, with: []); await b.value
        XCTAssertEqual(store.phase, .results(query: "B", places: []))
    }

    func testAutomaticABARetainsLatestIdentityDespiteLateSuccessAndError() async throws {
        let service = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: service, live: service, waitForDebounce: { await delay.wait() })
        let first = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "A"))
        await delay.started(1); await delay.release(1); await service.started(1)
        let middle = try XCTUnwrap(store.queryChanged("B"))
        await delay.started(2); await delay.release(2); await service.started(2)
        let last = try XCTUnwrap(store.queryChanged("A"))
        await delay.started(3); await delay.release(3); await service.started(3)
        let current = store.phase
        XCTAssertTrue(first.isCancelled); XCTAssertTrue(middle.isCancelled)
        await service.succeed(1, with: [PlaceFixtures.featured[0]]); await first.value
        XCTAssertEqual(store.phase, current)
        let latest = [PlaceFixtures.featured[2]]
        await service.succeed(3, with: latest); await last.value
        await service.fail(2); await middle.value
        XCTAssertEqual(store.phase, .results(query: "A", places: latest))
        let queries = await service.queries
        XCTAssertEqual(queries, ["A", "B", "A"])
    }

    func testManualSubmitAndRetryReplacePendingDebounceImmediately() async throws {
        let service = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: service, live: service, waitForDebounce: { await delay.wait() })
        let pending = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "parks"))
        await delay.started(1)
        let explicit = try XCTUnwrap(store.submit("parks"))
        await service.started(1)
        await delay.release(1); await pending.value
        await service.fail(1); await explicit.value
        XCTAssertEqual(store.phase, .failed(query: "parks", message: PlaceSearchError.unavailable.rawValue))
        let retry = try XCTUnwrap(store.retry()); await service.started(2)
        await service.succeed(2, with: PlaceFixtures.featured); await retry.value
        XCTAssertEqual(store.phase, .results(query: "parks", places: PlaceFixtures.featured))
        let delays = await delay.count
        XCTAssertEqual(delays, 1)
    }

    func testOptOutModeChangeAndBlankInvalidateAutomaticWork() async throws {
        let demo = IndexedPlaceSearch(), live = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: demo, live: live, waitForDebounce: { await delay.wait() })
        let a = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "A"))
        await delay.started(1)
        XCTAssertNil(store.setAutomaticDemoSearch(false, currentQuery: "A"))
        XCTAssertEqual(store.phase, .idle)
        await delay.release(1); await a.value
        let b = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "B"))
        await delay.started(2)
        store.setMode(.live); XCTAssertTrue(b.isCancelled)
        await delay.release(2); await b.value
        XCTAssertEqual(store.phase, .idle)
        store.setMode(.demo)
        let c = try XCTUnwrap(store.queryChanged("C")); await delay.started(3)
        XCTAssertNil(store.queryChanged("  "))
        await delay.release(3); await c.value
        XCTAssertEqual(store.places, PlaceFixtures.featured)
        let demoQueries = await demo.queries
        let liveQueries = await live.queries
        XCTAssertEqual(demoQueries, [])
        XCTAssertEqual(liveQueries, [])
    }

    func testCancelAndOptOutInvalidateInFlightAutomaticRequestButNotManual() async throws {
        let service = IndexedPlaceSearch(), delay = ControlledDebounce()
        let store = SearchStore(demo: service, live: service, waitForDebounce: { await delay.wait() })
        let automatic = try XCTUnwrap(store.setAutomaticDemoSearch(true, currentQuery: "A"))
        await delay.started(1); await delay.release(1); await service.started(1)
        store.cancel(); XCTAssertTrue(automatic.isCancelled)
        await service.succeed(1, with: []); await automatic.value
        XCTAssertEqual(store.phase, .idle)
        let other = try XCTUnwrap(store.queryChanged("B"))
        await delay.started(2); await delay.release(2); await service.started(2)
        XCTAssertNil(store.setAutomaticDemoSearch(false, currentQuery: "B"))
        XCTAssertTrue(other.isCancelled)
        await service.fail(2); await other.value
        XCTAssertEqual(store.phase, .idle)
        XCTAssertNil(store.setAutomaticDemoSearch(true, currentQuery: ""))
        let manual = try XCTUnwrap(store.submit("manual")); await service.started(3)
        XCTAssertNil(store.setAutomaticDemoSearch(false, currentQuery: "manual"))
        XCTAssertFalse(manual.isCancelled)
        await service.succeed(3, with: []); await manual.value
        XCTAssertEqual(store.phase, .results(query: "manual", places: []))
    }
}
