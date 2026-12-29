import Foundation
import MapKit

/// A real MapKit adapter, explicitly selected in the UI. Only the submitted query
/// is sent to MapKit; this app never requests current device location.
@MainActor
final class MapKitPlaceSearch: PlaceSearching {
    func search(_ query: String) async throws -> [Place] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.pointOfInterest, .address]
        let flight = Flight(request: request)
        let response = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await flight.search.start()
        } onCancel: {
            Task { @MainActor in flight.search.cancel() }
        }
        try Task.checkCancellation()
        var seen = Set<String>()
        return response.mapItems.compactMap { item in
            guard !item.isCurrentLocation else { return nil }
            let coordinate: CLLocationCoordinate2D
            let area: String
            if #available(iOS 26.0, *) {
                coordinate = item.location.coordinate
                area = item.address?.shortAddress ?? item.address?.fullAddress ?? "MapKit result"
            } else {
                coordinate = item.placemark.coordinate
                area = [item.placemark.locality, item.placemark.administrativeArea].compactMap { $0 }.joined(separator: ", ")
            }
            guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
            let name = item.name ?? "Unnamed place"
            let fallback = "\(name.lowercased())|\(Int((coordinate.latitude * 100_000).rounded()))|\(Int((coordinate.longitude * 100_000).rounded()))"
            let id: String
            if #available(iOS 18.0, *) { id = item.identifier?.rawValue ?? fallback }
            else { id = fallback }
            let stableID = "mapkit-\(id)"
            guard seen.insert(stableID).inserted else { return nil }
            let category: Place.Category
            switch item.pointOfInterestCategory {
            case .park, .nationalPark: category = .park
            case .museum, .library, .theater: category = .culture
            case .restaurant, .cafe: category = .food
            default: category = .other
            }
            return Place(id: stableID, name: name, area: area.isEmpty ? "MapKit result" : area,
                         category: category, latitude: coordinate.latitude, longitude: coordinate.longitude,
                         note: "Live result from Apple Maps. Explore on the map; only independent demo landmarks can be saved locally.", isDemo: false)
        }
    }

    @MainActor private final class Flight {
        let search: MKLocalSearch
        init(request: MKLocalSearch.Request) { search = MKLocalSearch(request: request) }
    }
}
