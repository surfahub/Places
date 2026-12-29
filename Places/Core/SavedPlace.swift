import Foundation
import SwiftData

@Model
final class SavedPlace {
    @Attribute(.unique) var placeID: String
    var name: String
    var area: String
    var categoryName: String
    var latitude: Double
    var longitude: Double
    var note: String
    var isDemo: Bool
    var savedAt: Date

    fileprivate init(place: Place, savedAt: Date = .now) {
        placeID = place.id; name = place.name; area = place.area
        categoryName = place.category.rawValue; latitude = place.latitude; longitude = place.longitude
        note = place.note; isDemo = place.isDemo; self.savedAt = savedAt
    }
    var snapshot: Place {
        .init(id: placeID, name: name, area: area, category: .init(rawValue: categoryName) ?? .other,
              latitude: latitude, longitude: longitude, note: note, isDemo: isDemo)
    }
}

enum SavedPlaceError: Error, Equatable { case curatedDemoOnly }

/// Explicit save boundaries rather than relying on autosave. The UI owns one main context;
/// no model instances cross an actor boundary. Each operation is idempotent by stable ID.
@MainActor
struct SavedPlaces {
    let context: ModelContext
    func contains(_ id: String) throws -> Bool { try existing(id) != nil }
    func save(_ place: Place) throws {
        // Only the independently authored fixture snapshots are eligible. A source
        // flag alone is not authority to persist MapKit result data.
        guard PlaceFixtures.featured.contains(place) else { throw SavedPlaceError.curatedDemoOnly }
        guard try existing(place.id) == nil else { return }
        context.insert(SavedPlace(place: place))
        try commit()
    }
    func remove(_ id: String) throws {
        guard let item = try existing(id) else { return }
        context.delete(item)
        try commit()
    }
    private func existing(_ id: String) throws -> SavedPlace? {
        var descriptor = FetchDescriptor<SavedPlace>(predicate: #Predicate { $0.placeID == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
    private func commit() throws {
        do { try context.save() }
        catch { context.rollback(); throw error }
    }
}
