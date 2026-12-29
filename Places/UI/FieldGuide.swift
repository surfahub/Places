import SwiftUI

/// An independent, non-navigational view of the sample coordinate positions.
/// It contains no Apple map tiles, route geometry, map labels or live MapKit data.
enum MapDisplay: String, CaseIterable, Identifiable {
    case guide = "Guide", appleMap = "Map"
    var id: Self { self }
}

struct DisplayPicker: View {
    @Binding var display: MapDisplay
    var body: some View {
        Picker("Place display", selection: $display) {
            ForEach(MapDisplay.allCases) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).accessibilityIdentifier("placeDisplay")
    }
}

struct PlaceDisplayPanel: View {
    let places: [Place]
    let display: MapDisplay
    let selected: (Place) -> Void
    var body: some View {
        // The schematic never receives MapKit-derived results, even if a caller
        // mistakenly requests Guide for mixed/live data.
        if display == .guide && places.allSatisfy({ PlaceFixtures.featured.contains($0) }) {
            FieldGuide(places: places, selected: selected)
        } else {
            MapPanel(places: places, selected: selected)
        }
    }
}

private struct FieldGuide: View {
    let places: [Place]
    let selected: (Place) -> Void
    @Environment(\.colorScheme) private var scheme
    var theme: PlacesTheme { PlacesTheme(scheme) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("FIELD GUIDE").font(.system(.caption, design: .monospaced, weight: .bold)).tracking(1.1).foregroundStyle(theme.sea).accessibilityIdentifier("fieldGuideHeading")
                    Text("Relative positions · not a street map").font(.caption2).foregroundStyle(theme.muted)
                }
                Spacer()
                VStack(spacing: 1) {
                    Text("N").font(.system(.caption2, design: .monospaced, weight: .semibold))
                    Image(systemName: "location.north.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.hero).frame(width: 28, height: 28).background(theme.lime, in: RoundedRectangle(cornerRadius: 5))
                }.accessibilityHidden(true)
            }.padding(.horizontal, 14).padding(.top, 13)
            GeometryReader { geometry in
                let points = layout(size: geometry.size)
                ZStack {
                    Canvas { context, size in
                        var grid = Path()
                        for x in stride(from: 0.0, through: size.width, by: 24) {
                            grid.move(to: .init(x: x, y: 0)); grid.addLine(to: .init(x: x, y: size.height))
                        }
                        for y in stride(from: 0.0, through: size.height, by: 24) {
                            grid.move(to: .init(x: 0, y: y)); grid.addLine(to: .init(x: size.width, y: y))
                        }
                        context.stroke(grid, with: .color(theme.sea.opacity(0.20)), lineWidth: 0.5)
                        var axis = Path(); axis.move(to: .init(x: size.width / 2, y: 0)); axis.addLine(to: .init(x: size.width / 2, y: size.height))
                        axis.move(to: .init(x: 0, y: size.height / 2)); axis.addLine(to: .init(x: size.width, y: size.height / 2))
                        context.stroke(axis, with: .color(theme.sea.opacity(0.37)), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                        for point in points where point.anchor != point.display {
                            var leader = Path(); leader.move(to: point.anchor); leader.addLine(to: point.display)
                            context.stroke(leader, with: .color(theme.sea.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            context.fill(Path(ellipseIn: CGRect(x: point.anchor.x - 2, y: point.anchor.y - 2, width: 4, height: 4)), with: .color(theme.sea))
                        }
                    }.accessibilityHidden(true)
                    if places.isEmpty {
                        Text("No places to plot").font(.subheadline.weight(.medium)).foregroundStyle(theme.muted)
                            .padding(10).background(theme.paper, in: Capsule())
                    } else {
                        ForEach(points) { point in
                            let place = point.place
                            Button { selected(place) } label: {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: place.category.symbol).font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white).frame(width: 32, height: 32)
                                        .background(theme.category(place.category), in: Circle())
                                        .overlay { Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1.5) }
                                    Text("\(point.number)").font(.system(size: 9, weight: .black, design: .monospaced))
                                        .foregroundStyle(theme.hero).frame(width: 15, height: 15)
                                        .background(theme.lime, in: Circle()).foregroundStyle(theme.hero).offset(x: 5, y: -5)
                                }.frame(width: 45, height: 45).contentShape(Circle())
                            }.buttonStyle(.plain).accessibilityLabel("\(point.number). Open \(place.name)")
                                .accessibilityIdentifier("guide.\(place.id)")
                                .position(point.display)
                        }
                    }
                }.background(theme.grid).clipShape(RoundedRectangle(cornerRadius: 7))
            }.padding(.horizontal, 10)
            HStack(spacing: 5) {
                Image(systemName: "sparkles").foregroundStyle(theme.accent).accessibilityHidden(true)
                Text(places.count == 1 ? (places.first?.name ?? "Demo landmark") : "\(places.count) independent demo landmarks")
                    .font(.caption.weight(.medium)).foregroundStyle(theme.muted).lineLimit(1)
                Spacer()
                Text("LOCAL").font(.system(.caption2, design: .monospaced, weight: .bold)).foregroundStyle(theme.hero).padding(.horizontal, 6).padding(.vertical, 4).background(theme.lime, in: RoundedRectangle(cornerRadius: 4))
            }.padding(.horizontal, 14).padding(.bottom, 12)
        }.foregroundStyle(theme.ink).background(theme.paper, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.stroke, lineWidth: 1).allowsHitTesting(false) }
    }
    private struct GuidePoint: Identifiable {
        let place: Place
        let number: Int
        let anchor: CGPoint
        let display: CGPoint
        var id: String { place.id }
    }
    /// Move overlapping badges only, retaining a dashed leader to their actual plotted anchor.
    private func layout(size: CGSize) -> [GuidePoint] {
        var points: [GuidePoint] = []
        let offsets: [CGSize] = [.zero, .init(width: 0, height: -38), .init(width: 0, height: 38), .init(width: -38, height: 0), .init(width: 38, height: 0), .init(width: -30, height: -30), .init(width: 30, height: -30)]
        for (index, place) in places.enumerated() {
            let anchor = position(place, size: size)
            let candidates = offsets.map { offset in
                CGPoint(x: max(24, min(size.width - 24, anchor.x + offset.width)), y: max(24, min(size.height - 24, anchor.y + offset.height)))
            }
            let display = candidates.first { point in points.allSatisfy { hypot(point.x - $0.display.x, point.y - $0.display.y) >= 42 } } ?? anchor
            points.append(.init(place: place, number: index + 1, anchor: anchor, display: display))
        }
        return points
    }
    private func position(_ place: Place, size: CGSize) -> CGPoint {
        guard places.count > 1, let minLat = places.map(\.latitude).min(), let maxLat = places.map(\.latitude).max(),
              let minLon = places.map(\.longitude).min(), let maxLon = places.map(\.longitude).max() else {
            return .init(x: size.width / 2, y: size.height / 2)
        }
        let px = 30.0, py = 25.0
        let x = maxLon == minLon ? 0.5 : (place.longitude - minLon) / (maxLon - minLon)
        let y = maxLat == minLat ? 0.5 : (maxLat - place.latitude) / (maxLat - minLat)
        return .init(x: px + x * max(0, size.width - px * 2), y: py + y * max(0, size.height - py * 2))
    }
}
