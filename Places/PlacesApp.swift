import SwiftUI
import SwiftData

@main
struct PlacesApp: App {
    private let storage: Result<ModelContainer, any Error>
    @State private var search: SearchStore
    init() {
        #if DEBUG
        let isolated = ProcessInfo.processInfo.environment["PLACES_UI_TEST"] == "1"
        let slow = ProcessInfo.processInfo.environment["PLACES_UI_TEST_SLOW"] == "1"
        let fakeLive = ProcessInfo.processInfo.environment["PLACES_UI_TEST_FAKE_LIVE"] == "1"
        let live: any PlaceSearching = fakeLive ? SyntheticLiveSearch() : MapKitPlaceSearch()
        _search = State(initialValue: SearchStore(demo: DemoPlaceSearch(latency: slow ? .seconds(8) : .milliseconds(650)), live: live))
        #else
        let isolated = false
        _search = State(initialValue: SearchStore(demo: DemoPlaceSearch(), live: MapKitPlaceSearch()))
        #endif
        storage = Result { try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(isStoredInMemoryOnly: isolated, groupContainer: .none, cloudKitDatabase: .none)) }
    }
    var body: some Scene {
        WindowGroup {
            switch storage {
            case .success(let container): PlacesRoot(search: search).modelContainer(container)
            case .failure:
                ContentUnavailableView("Saved places unavailable", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("The local library couldn't open. Close and reopen Places. Your existing data has not been replaced."))
            }
        }
    }
}

#if DEBUG
/// UI-test fixture only. It does not represent a response from Apple Maps.
private struct SyntheticLiveSearch: PlaceSearching {
    func search(_ query: String) async throws -> [Place] {
        [.init(id: "test-live", name: "Synthetic live result", area: "Test fixture", category: .landmark,
               latitude: 30.2747, longitude: -97.7404, note: "Synthetic test fixture; read-only live presentation.", isDemo: false)]
    }
}
#endif
