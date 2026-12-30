import Foundation
import Observation

enum SearchPhase: Equatable, Sendable {
    case idle
    case debouncing(id: UUID, query: String)
    case working(id: UUID, query: String)
    case results(query: String, places: [Place])
    case failed(query: String, message: String)

    var isDebouncing: Bool { if case .debouncing = self { return true }; return false }

    var requestID: UUID? {
        switch self {
        case .debouncing(let id, _), .working(let id, _): id
        default: nil
        }
    }
}

/// Main-actor state and request identity enforce latest-query-wins, not simply cancellation.
@MainActor @Observable
final class SearchStore {
    private let demo: any PlaceSearching
    private let live: any PlaceSearching
    private let waitForDebounce: @Sendable () async throws -> Void
    private(set) var mode: SearchMode = .demo
    private(set) var automaticDemoSearch = false
    private(set) var phase: SearchPhase = .results(query: "Austin", places: PlaceFixtures.featured)
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var activeAutomatic = false

    init(demo: any PlaceSearching, live: any PlaceSearching,
         waitForDebounce: @escaping @Sendable () async throws -> Void = {
             try await Task.sleep(for: .milliseconds(350))
         }) {
        self.demo = demo
        self.live = live
        self.waitForDebounce = waitForDebounce
    }

    var places: [Place] { if case .results(_, let places) = phase { return places }; return [] }
    var isWorking: Bool { phase.requestID != nil }

    func setMode(_ next: SearchMode) {
        guard next != mode else { return }
        invalidate(to: next == .demo ? .results(query: "Austin", places: PlaceFixtures.featured) : .idle)
        mode = next
    }

    /// An explicit, session-only opt-in. Live typing never invokes a search.
    @discardableResult
    func setAutomaticDemoSearch(_ enabled: Bool, currentQuery: String) -> Task<Void, Never>? {
        guard mode == .demo, enabled != automaticDemoSearch else { return nil }
        automaticDemoSearch = enabled
        if enabled { return queryChanged(currentQuery) }
        if activeAutomatic { invalidate(to: .idle) }
        return nil
    }

    @discardableResult
    func queryChanged(_ rawQuery: String) -> Task<Void, Never>? {
        guard mode == .demo, automaticDemoSearch else { return nil }
        return start(rawQuery, automatic: true)
    }

    @discardableResult
    func submit(_ rawQuery: String) -> Task<Void, Never>? {
        start(rawQuery, automatic: false)
    }

    @discardableResult
    func retry() -> Task<Void, Never>? {
        guard case .failed(let query, _) = phase else { return nil }
        return submit(query)
    }

    func cancel() { if isWorking { invalidate(to: .idle) } }

    private func start(_ rawQuery: String, automatic: Bool) -> Task<Void, Never>? {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            invalidate(to: mode == .demo ? .results(query: "Austin", places: PlaceFixtures.featured) : .idle)
            return nil
        }
        let id = UUID()
        let service = mode == .demo ? demo : live
        let delay = waitForDebounce
        // Revoke the old ID before cancellation; stale wakes/completions cannot clear this task.
        invalidate(to: automatic ? .debouncing(id: id, query: query) : .working(id: id, query: query))
        activeAutomatic = automatic
        let operation = Task { [weak self, service, delay] in
            do {
                if automatic {
                    try await delay()
                    try Task.checkCancellation()
                    // Even if a sleeper ignores cancellation, only the current generation
                    // may advance to the service. Each edit receives a fresh UUID.
                    guard self?.beginDebounced(id, query: query) == true else { return }
                }
                try Task.checkCancellation()
                let places = try await service.search(query)
                self?.complete(id, query: query, result: .success(places))
            } catch is CancellationError {
                self?.complete(id, query: query, result: .cancelled)
            } catch let failure as PlaceSearchError {
                self?.complete(id, query: query, result: .failure(failure.rawValue))
            } catch {
                self?.complete(id, query: query, result: .failure(PlaceSearchError.unavailable.rawValue))
            }
        }
        task = operation
        return operation
    }

    private func beginDebounced(_ id: UUID, query: String) -> Bool {
        guard case .debouncing(let current, _) = phase, current == id,
              mode == .demo, automaticDemoSearch else { return false }
        phase = .working(id: id, query: query)
        return true
    }

    private func invalidate(to next: SearchPhase) {
        let oldTask = task
        phase = next
        task = nil
        activeAutomatic = false
        oldTask?.cancel()
    }

    private enum Completion { case success([Place]), failure(String), cancelled }
    private func complete(_ id: UUID, query: String, result: Completion) {
        guard phase.requestID == id else { return }
        task = nil
        activeAutomatic = false
        switch result {
        case .success(let places): phase = .results(query: query, places: places)
        case .failure(let message): phase = .failed(query: query, message: message)
        case .cancelled: phase = .idle
        }
    }
    deinit { task?.cancel() }
}
