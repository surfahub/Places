import SwiftUI
import SwiftData

struct SavedScreen: View {
    let explore: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var widthClass
    @Query(sort: \SavedPlace.savedAt, order: .reverse) private var saved: [SavedPlace]
    @State private var detail: Place?
    @State private var display: MapDisplay = .guide
    @State private var storageError = false
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("PLACES / YOUR COLLECTION", systemImage: "bookmark.fill")
                        .font(.system(.caption, design: .monospaced, weight: .semibold)).tracking(1.2).foregroundStyle(theme.accent)
                    Text("Keep close.").font(.system(.largeTitle, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text("Your saved demo landmarks, on this device. Revisit their details offline.").font(.subheadline).foregroundStyle(theme.muted)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(saved.count)").font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(saved.count == 1 ? "saved place" : "saved places").font(.subheadline).foregroundStyle(theme.muted).accessibilityIdentifier("savedCount")
                    }
                    Spacer()
                    Image(systemName: "books.vertical.fill").font(.system(size: 34)).foregroundStyle(theme.accent).accessibilityHidden(true)
                }.padding(20).background(theme.paper, in: RoundedRectangle(cornerRadius: 20))
                if saved.isEmpty {
                    VStack(alignment: .leading, spacing: 13) {
                        Text("Your map is waiting.").font(.system(.title2, design: .serif, weight: .bold)).accessibilityIdentifier("emptySaved")
                        Text("Save a park, museum or landmark to build a list of places worth returning to.").font(.subheadline).foregroundStyle(theme.muted)
                        Button(action: explore) { Label("Explore places", systemImage: "arrow.right").font(.headline).padding(14).frame(maxWidth: .infinity) }
                            .buttonStyle(AtlasButton(tint: theme.button))
                    }.padding(20).background(theme.paper, in: RoundedRectangle(cornerRadius: 20))
                } else {
                    DisplayPicker(display: $display)
                    if widthClass == .regular {
                        HStack(alignment: .top, spacing: 18) {
                            PlaceDisplayPanel(places: saved.map(\.snapshot), display: display, selected: { detail = $0 }).frame(height: 420).frame(maxWidth: .infinity)
                            VStack(spacing: 8) { rows }.frame(maxWidth: 400)
                        }
                    } else {
                        PlaceDisplayPanel(places: saved.map(\.snapshot), display: display, selected: { detail = $0 }).frame(height: 235)
                        rows
                    }
                    Label("Demo place details and the field guide are local. Apple Map view may need connectivity.", systemImage: "internaldrive.fill")
                        .font(.footnote).foregroundStyle(theme.muted)
                }
            }.frame(maxWidth: 940).padding(20).frame(maxWidth: .infinity)
        }.background(theme.canvas.ignoresSafeArea()).foregroundStyle(theme.ink)
            .sheet(item: $detail) { PlaceDetail(place: $0) }
            .alert("Unable to update your library", isPresented: $storageError) { Button("OK", role: .cancel) {} } message: { Text("Your changes couldn't be saved. Please try again.") }
    }
    private var rows: some View {
        ForEach(saved) { item in
            PlaceRow(place: item.snapshot, isSaved: true, open: { detail = item.snapshot }, toggle: { remove(item.placeID) })
        }
    }
    private func remove(_ id: String) {
        do { try SavedPlaces(context: context).remove(id) }
        catch { storageError = true }
    }
}
