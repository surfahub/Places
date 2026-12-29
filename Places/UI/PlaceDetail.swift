import SwiftUI
import SwiftData
import MapKit

struct PlaceDetail: View {
    let place: Place
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Query private var saved: [SavedPlace]
    @State private var storageError = false
    @State private var display: MapDisplay = .guide
    private var canSave: Bool { PlaceFixtures.featured.contains(place) }
    private var isSaved: Bool { saved.contains { $0.placeID == place.id } }
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.hero).frame(width: 30, height: 30).background(theme.lime, in: RoundedRectangle(cornerRadius: 6)).accessibilityHidden(true)
                        Text("FIELD NOTE").font(.system(.caption, design: .monospaced, weight: .bold)).tracking(1.1).foregroundStyle(theme.accent)
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(theme.muted).frame(width: 44, height: 44) }
                        .buttonStyle(.plain).accessibilityLabel("Close details").accessibilityIdentifier("closeDetail")
                }
                if canSave { DisplayPicker(display: $display) }
                PlaceDisplayPanel(places: [place], display: canSave ? display : .appleMap, selected: { _ in }).frame(height: 245)
                VStack(alignment: .leading, spacing: 8) {
                    Label(place.category.rawValue.uppercased(), systemImage: place.category.symbol)
                        .font(.system(.caption, design: .monospaced, weight: .semibold)).foregroundStyle(theme.category(place.category))
                    Text(place.name).font(.system(.largeTitle, design: .default, weight: .black)).tracking(-0.8)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("detailTitle")
                    Label(place.area, systemImage: "location").font(.subheadline).foregroundStyle(theme.muted)
                    Text(place.note).font(.body).padding(.top, 4)
                }
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "location.north.line").font(.title3).foregroundStyle(theme.accent).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Map reference").font(.subheadline.weight(.semibold))
                        Text("\(place.latitude, format: .number.precision(.fractionLength(4)))°, \(place.longitude, format: .number.precision(.fractionLength(4)))°").font(.system(.subheadline, design: .monospaced)).foregroundStyle(theme.muted).textSelection(.enabled)
                        Text(place.isDemo ? "Approximate public landmark · Demo" : "Search result · Apple Maps").font(.caption).foregroundStyle(theme.muted)
                    }
                    Spacer()
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(theme.paper, in: RoundedRectangle(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.stroke.opacity(0.65), lineWidth: 1).allowsHitTesting(false) }
                if canSave {
                    Button(action: toggle) {
                        Label(isSaved ? "Remove from saved" : "Save this place", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.headline).padding(14).frame(maxWidth: .infinity)
                    }.buttonStyle(AtlasButton(tint: theme.button)).accessibilityIdentifier("savePlace")
                    Text(isSaved ? "Saved on this device." : "Save this independent demo landmark, not map tiles.")
                        .font(.footnote).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .center)
                } else {
                    Label("Read-only live result. Only independently curated demo landmarks can be saved for offline use.", systemImage: "lock.fill")
                        .font(.subheadline).foregroundStyle(theme.muted).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.paper, in: RoundedRectangle(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.stroke.opacity(0.65), lineWidth: 1).allowsHitTesting(false) }
                }
            }.frame(maxWidth: 680).padding(20).frame(maxWidth: .infinity)
        }.background(theme.canvas.ignoresSafeArea()).foregroundStyle(theme.ink)
            .alert("Unable to update your library", isPresented: $storageError) { Button("OK", role: .cancel) {} } message: { Text("Your changes couldn't be saved. Please try again.") }
    }
    private func toggle() {
        do {
            let repository = SavedPlaces(context: context)
            if isSaved { try repository.remove(place.id) } else { try repository.save(place) }
        } catch { storageError = true }
    }
}
