import SwiftUI
import SwiftData
import MapKit

struct PlacesTheme {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }
    var canvas: Color { dark ? .init(red: 0.08, green: 0.12, blue: 0.13) : .init(red: 0.97, green: 0.95, blue: 0.91) }
    var paper: Color { dark ? .init(red: 0.14, green: 0.19, blue: 0.20) : .white }
    var ink: Color { dark ? .init(red: 0.93, green: 0.95, blue: 0.93) : .init(red: 0.12, green: 0.22, blue: 0.23) }
    var muted: Color { dark ? .init(red: 0.69, green: 0.75, blue: 0.73) : .init(red: 0.35, green: 0.41, blue: 0.40) }
    var accent: Color { dark ? .init(red: 0.96, green: 0.63, blue: 0.45) : .init(red: 0.70, green: 0.25, blue: 0.12) }
    var button: Color { .init(red: 0.64, green: 0.25, blue: 0.13) }
    var sea: Color { dark ? .init(red: 0.40, green: 0.72, blue: 0.66) : .init(red: 0.16, green: 0.39, blue: 0.35) }
    func category(_ category: Place.Category) -> Color {
        switch category {
        case .park: sea
        case .culture: dark ? .init(red: 0.72, green: 0.66, blue: 0.94) : .init(red: 0.40, green: 0.31, blue: 0.62)
        default: accent
        }
    }
}

struct PlacesRoot: View {
    let search: SearchStore
    @Environment(\.colorScheme) private var scheme
    @State private var tab = 0
    var body: some View {
        let theme = PlacesTheme(scheme)
        TabView(selection: $tab) {
            ExploreScreen(search: search, showSaved: { tab = 1 })
                .tabItem { Label("Explore", systemImage: "map") }.tag(0)
            SavedScreen(explore: { tab = 0 })
                .tabItem { Label("Saved", systemImage: "bookmark") }.tag(1)
        }.tint(theme.accent)
    }
}

struct ExploreScreen: View {
    let search: SearchStore
    let showSaved: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var widthClass
    @Query private var saved: [SavedPlace]
    @State private var query = ""
    @State private var display: MapDisplay = .guide
    @State private var detail: Place?
    @State private var storageError = false
    @FocusState private var searchFocused: Bool
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                searchControls
                if widthClass == .regular {
                    HStack(alignment: .top, spacing: 18) {
                        PlaceDisplayPanel(places: search.places, display: search.mode == .live ? .appleMap : display, selected: { detail = $0 }).frame(height: 470).frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 16) { content }.frame(maxWidth: 400)
                    }
                } else {
                    PlaceDisplayPanel(places: search.places, display: search.mode == .live ? .appleMap : display, selected: { detail = $0 }).frame(height: 255)
                    content
                }
            }.frame(maxWidth: 940).padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 26)
                .frame(maxWidth: .infinity)
        }
        .background(theme.canvas.ignoresSafeArea())
        .foregroundStyle(theme.ink)
        .scrollDismissesKeyboard(.interactively)
        .sheet(item: $detail) { PlaceDetail(place: $0) }
        .alert("Unable to update your library", isPresented: $storageError) { Button("OK", role: .cancel) {} } message: { Text("Your changes couldn't be saved. Please try again.") }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                Image(systemName: "location.north.circle.fill").font(.title2).foregroundStyle(theme.accent).accessibilityHidden(true)
                Text("PLACES / FIELD NOTES").font(.system(.caption, design: .monospaced, weight: .semibold)).tracking(1.2).foregroundStyle(theme.muted)
                Spacer()
                Button(action: showSaved) { Image(systemName: "bookmark.circle").font(.title2).foregroundStyle(theme.muted).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("Open saved places")
            }
            Text("Somewhere new.")
                .font(.system(.largeTitle, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Find a place. Keep a little piece of the map.")
                .font(.subheadline).foregroundStyle(theme.muted)
        }
    }
    private var searchControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("Search source", selection: Binding(get: { search.mode }, set: { mode in search.setMode(mode); query = "" })) {
                    ForEach(SearchMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }.pickerStyle(.segmented).accessibilityIdentifier("searchMode")
                if search.mode == .demo { DisplayPicker(display: $display) }
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(theme.muted).accessibilityHidden(true)
                TextField("Search places", text: $query, prompt: Text(search.mode == .demo ? "Parks, library, retry…" : "Place or city…").foregroundStyle(theme.muted))
                    .focused($searchFocused).submitLabel(.search).autocorrectionDisabled()
                    .onSubmit(submit).accessibilityIdentifier("searchQuery")
                if !query.isEmpty {
                    Button { query = ""; submit() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(theme.muted).frame(minWidth: 44, minHeight: 44) }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                Button(action: submit) { Text("Find").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 42) }
                    .buttonStyle(AtlasButton(tint: theme.button)).accessibilityIdentifier("findPlaces")
            }.padding(7).padding(.leading, 7).background(theme.paper, in: RoundedRectangle(cornerRadius: 15))
            Label(search.mode == .demo ? "Austin field notes · local sample results" : "Apple Maps · live results are read-only", systemImage: search.mode == .demo ? "sparkles" : "globe.americas.fill")
                .font(.caption).foregroundStyle(theme.muted)
        }
    }
    @ViewBuilder private var content: some View {
        switch search.phase {
        case .idle:
            message("Start exploring", description: "Enter a place or city to see results.", symbol: "map")
        case .working(_, let query):
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) { ProgressView().tint(theme.accent); Text("Finding \(query)…").font(.headline); Spacer() }
                Button("Cancel search", action: search.cancel).font(.subheadline.weight(.semibold)).accessibilityIdentifier("cancelSearch")
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(theme.paper, in: RoundedRectangle(cornerRadius: 16))
        case .failed(_, let problem):
            VStack(alignment: .leading, spacing: 10) {
                Label("Search unavailable", systemImage: "exclamationmark.circle").font(.headline)
                Text(problem).font(.subheadline).foregroundStyle(theme.muted).accessibilityIdentifier("searchError")
                Button { search.retry() } label: { Label("Retry search", systemImage: "arrow.clockwise").font(.subheadline.weight(.semibold)).padding(10) }
                    .buttonStyle(AtlasButton(tint: theme.button)).accessibilityIdentifier("retrySearch")
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(theme.paper, in: RoundedRectangle(cornerRadius: 16))
        case .results(let query, let places):
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(search.mode == .demo && query == "Austin" ? "Austin, curated" : "Results for \(query)")
                        .font(.system(.title2, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text("\(places.count) \(places.count == 1 ? "place" : "places") · tap to explore").font(.caption).foregroundStyle(theme.muted).accessibilityIdentifier("resultCount")
                }
                Spacer()
                Image(systemName: "list.bullet.rectangle").font(.title2).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            if places.isEmpty {
                message("No matching places", description: "Try a different search. In Demo, try parks or library.", symbol: "magnifyingglass")
            } else {
                VStack(spacing: 8) {
                    ForEach(places) { place in
                        PlaceRow(place: place, isSaved: saved.contains { $0.placeID == place.id }, open: { detail = place }, toggle: { toggle(place) })
                    }
                }
            }
        }
    }
    private func message(_ title: String, description: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol).font(.headline)
            Text(description).font(.subheadline).foregroundStyle(theme.muted)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(theme.paper, in: RoundedRectangle(cornerRadius: 16))
    }
    private func submit() { searchFocused = false; search.submit(query) }
    private func toggle(_ place: Place) {
        do {
            let repository = SavedPlaces(context: context)
            if try repository.contains(place.id) { try repository.remove(place.id) } else { try repository.save(place) }
        } catch { storageError = true }
    }
}

struct MapPanel: View {
    let places: [Place]
    let selected: (Place) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var camera: MapCameraPosition = .region(PlaceFixtures.region)
    @State private var selection: String?
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        Map(position: $camera, selection: $selection) {
            ForEach(places) { place in
                Marker(place.name, systemImage: place.category.symbol, coordinate: place.coordinate)
                    .tint(theme.category(place.category)).tag(place.id)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted))
        .mapControls { MapCompass(); MapScaleView() }
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .onAppear { framePlaces() }
        .onChange(of: places) { _, _ in framePlaces() }
        .onChange(of: selection) { _, id in
            if let id, let place = places.first(where: { $0.id == id }) { selected(place); selection = nil }
        }
        .accessibilityIdentifier("placesMap")
    }
    private func framePlaces() {
        if let place = places.first, places.count == 1 {
            camera = .region(.init(center: place.coordinate, latitudinalMeters: 1_800, longitudinalMeters: 1_800))
        } else if places.isEmpty { camera = .region(PlaceFixtures.region) }
        else { camera = .automatic }
    }
}

struct PlaceRow: View {
    let place: Place
    let isSaved: Bool
    let open: () -> Void
    let toggle: () -> Void
    @Environment(\.colorScheme) private var scheme
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: place.category.symbol).font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.category(place.category)).frame(width: 48, height: 48)
                        .background(theme.category(place.category).opacity(0.10), in: RoundedRectangle(cornerRadius: 13)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(place.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
                        Text("\(place.category.rawValue) · \(place.area)").font(.caption).foregroundStyle(theme.muted)
                    }
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("place.\(place.id)")
            if PlaceFixtures.featured.contains(place) {
                Button(action: toggle) {
                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark").font(.system(size: 21, weight: .medium))
                        .foregroundStyle(isSaved ? theme.accent : theme.muted).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel(isSaved ? "Remove \(place.name)" : "Save \(place.name)")
                    .accessibilityIdentifier("bookmark.\(place.id)")
            } else {
                Image(systemName: "chevron.right").foregroundStyle(theme.muted).padding(12).accessibilityHidden(true)
            }
        }.padding(10).background(theme.paper, in: RoundedRectangle(cornerRadius: 15))
    }
}

struct AtlasButton: ButtonStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.white).background(tint.opacity(configuration.isPressed ? 0.72 : 1), in: RoundedRectangle(cornerRadius: 11))
    }
}
