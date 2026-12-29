import SwiftData
import XCTest
@testable import Places

@MainActor
final class SavedPlacesTests: XCTestCase {
    func testInMemorySaveIsIdempotentAndRemoveIsIdempotent() throws {
        let container = try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
        let context = container.mainContext
        let repository = SavedPlaces(context: context)
        let place = PlaceFixtures.featured[0]
        XCTAssertFalse(try repository.contains(place.id))
        try repository.save(place); try repository.save(place)
        let all = try context.fetch(FetchDescriptor<SavedPlace>())
        XCTAssertEqual(all.count, 1); XCTAssertEqual(all.first?.snapshot, place)
        try repository.remove(place.id); try repository.remove(place.id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SavedPlace>()), 0)
    }
    func testRepositoryRejectsLiveResultsAndSpoofedDemoSnapshots() throws {
        let container = try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
        let canonical = PlaceFixtures.featured[0]
        let live = Place(id: "test-live", name: "Synthetic live result", area: "Test fixture", category: .landmark, latitude: 30.2747, longitude: -97.7404, note: "Test fixture only", isDemo: false)
        let spoofed = Place(id: canonical.id, name: canonical.name, area: canonical.area, category: canonical.category, latitude: canonical.latitude, longitude: canonical.longitude, note: "Not the independent canonical fixture", isDemo: true)
        let repository = SavedPlaces(context: container.mainContext)
        for item in [live, spoofed] {
            XCTAssertThrowsError(try repository.save(item)) { error in XCTAssertEqual(error as? SavedPlaceError, .curatedDemoOnly) }
        }
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<SavedPlace>()), 0)
        try repository.save(canonical)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<SavedPlace>()), 1)
    }
    func testDiskStoreReopensWithSavedSnapshotAndDeletionPersists() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("places.store")
        let place = PlaceFixtures.featured[2]
        do {
            let container = try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            try SavedPlaces(context: container.mainContext).save(place)
        }
        do {
            let reopened = try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let records = try reopened.mainContext.fetch(FetchDescriptor<SavedPlace>())
            XCTAssertEqual(records.map(\.snapshot), [place])
            try SavedPlaces(context: reopened.mainContext).remove(place.id)
        }
        let reopened = try ModelContainer(for: SavedPlace.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<SavedPlace>()), 0)
    }
}
