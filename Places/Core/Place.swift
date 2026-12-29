import Foundation
import MapKit

/// Value snapshots cross the service boundary; MapKit objects do not.
struct Place: Identifiable, Hashable, Sendable {
    enum Category: String, CaseIterable, Sendable {
        case park = "Outdoors", culture = "Culture", landmark = "Landmark", food = "Food & drink", other = "Place"
        var symbol: String {
            switch self {
            case .park: "leaf.fill"
            case .culture: "building.columns.fill"
            case .landmark: "mappin.and.ellipse"
            case .food: "cup.and.saucer.fill"
            case .other: "location.fill"
            }
        }
    }
    let id: String
    let name: String
    let area: String
    let category: Category
    let latitude: Double
    let longitude: Double
    let note: String
    let isDemo: Bool
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

enum SearchMode: String, CaseIterable, Identifiable, Sendable {
    case demo = "Demo", live = "Live"
    var id: Self { self }
}

enum PlaceFixtures {
    static let center = CLLocationCoordinate2D(latitude: 30.2672, longitude: -97.7431)
    static let region = MKCoordinateRegion(center: center, latitudinalMeters: 12_000, longitudinalMeters: 12_000)
    // Public landmarks, approximate map reference points; not user data.
    static let featured: [Place] = [
        .init(id: "demo-zilker", name: "Zilker Metropolitan Park", area: "South Austin", category: .park,
              latitude: 30.2669, longitude: -97.7711, note: "A broad stretch of green beside the river, with trails and room to slow down.", isDemo: true),
        .init(id: "demo-capitol", name: "Texas State Capitol", area: "Downtown Austin", category: .landmark,
              latitude: 30.2747, longitude: -97.7404, note: "A landmark at the heart of the city, framed by the Capitol grounds.", isDemo: true),
        .init(id: "demo-library", name: "Austin Central Library", area: "Seaholm District", category: .culture,
              latitude: 30.2659, longitude: -97.7513, note: "A modern public library overlooking Shoal Creek and Lady Bird Lake.", isDemo: true),
        .init(id: "demo-mayfield", name: "Mayfield Park", area: "West Austin", category: .park,
              latitude: 30.3121, longitude: -97.7695, note: "A quieter garden and woodland preserve west of downtown.", isDemo: true),
        .init(id: "demo-blanton", name: "Blanton Museum of Art", area: "University of Texas", category: .culture,
              latitude: 30.2808, longitude: -97.7375, note: "An art museum at the university, with distinctive architecture and collections.", isDemo: true)
    ]
}

enum PlaceSearchError: String, Error, Equatable, Sendable {
    case unavailable = "Search couldn't complete. Try again."
    case demoFailure = "The demo search simulated a temporary failure. Retry to recover."
}

protocol PlaceSearching: Sendable {
    func search(_ query: String) async throws -> [Place]
}

/// An offline fixture adapter. The "retry" scenario fails once per instance.
actor DemoPlaceSearch: PlaceSearching {
    private var didFailRetry = false
    private let latency: Duration
    init(latency: Duration = .milliseconds(650)) { self.latency = latency }
    func search(_ query: String) async throws -> [Place] {
        try await Task.sleep(for: latency)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q == "retry" {
            if !didFailRetry { didFailRetry = true; throw PlaceSearchError.demoFailure }
            return PlaceFixtures.featured
        }
        if q.isEmpty || q == "austin" { return PlaceFixtures.featured }
        let normalized = q == "parks" ? "park" : q
        return PlaceFixtures.featured.filter { place in
            "\(place.name) \(place.area) \(place.category.rawValue) \(place.note)".localizedStandardContains(normalized)
        }
    }
}
