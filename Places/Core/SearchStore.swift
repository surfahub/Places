import Foundation
import Observation

enum SearchPhase: Equatable, Sendable {
    case idle
    case working(id: UUID, query: String)
    case results(query: String, places: [Place])
    case failed(query: String, message: String)
}

/// Main-actor state and request identity enforce latest-query-wins, not simply cancellation.
@MainActor @Observable
final class SearchStore {
    private let demo: any PlaceSearching
    private let live: any PlaceSearching
    private(set) var mode: SearchMode = .demo
    private(set) var phase: SearchPhase = .results(query: "Austin", places: PlaceFixtures.featured)
    @ObservationIgnored private var task: Task<Void, Never>?

    init(demo: any PlaceSearching, live: any PlaceSearching) { self.demo = demo; self.live = live }
    var places: [Place] { if case .results(_, let places) = phase { return places }; return [] }
    var isWorking: Bool { if case .working = phase { return true }; return false }

    func setMode(_ next: SearchMode) {
        guard next != mode else { return }
        invalidate(to: next == .demo ? .results(query: "Austin", places: PlaceFixtures.featured) : .idle)
        mode = next
    }

    @discardableResult
    func submit(_ rawQuery: String) -> Task<Void, Never>? {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            invalidate(to: mode == .demo ? .results(query: "Austin", places: PlaceFixtures.featured) : .idle)
            return nil
        }
        let id = UUID()
        let service = mode == .demo ? demo : live
        // Revoke the old ID before cancellation; stale completions cannot clear this task.
        invalidate(to: .working(id: id, query: query))
        let operation = Task { [weak self, service] in
            do {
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

    @discardableResult
    func retry() -> Task<Void, Never>? {
        guard case .failed(let query, _) = phase else { return nil }
        return submit(query)
    }

    func cancel() { if isWorking { invalidate(to: .idle) } }

    private func invalidate(to next: SearchPhase) {
        let oldTask = task
        phase = next
        task = nil
        oldTask?.cancel()
    }
    private enum Completion { case success([Place]), failure(String), cancelled }
    private func complete(_ id: UUID, query: String, result: Completion) {
        guard case .working(let current, _) = phase, current == id else { return }
        task = nil
        switch result {
        case .success(let places): phase = .results(query: query, places: places)
        case .failure(let message): phase = .failed(query: query, message: message)
        case .cancelled: phase = .idle
        }
    }
    deinit { task?.cancel() }
}
