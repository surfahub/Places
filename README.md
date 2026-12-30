# Places · Field Notes

**A native place-discovery app with latest-query-wins search and an independent offline field guide.**

Built around SwiftUI, Swift 6 concurrency, MapKit and SwiftData. Explore a curated set of public Austin landmarks, switch to real Apple Maps search when you choose, and keep the independently authored demo landmarks in a local collection.

## Screenshots

<p>
  <img src="Documentation/Screenshots/explore.png" width="225" alt="Explore Austin demo in Places with independent Field Guide and curated list">
  <img src="Documentation/Screenshots/detail.png" width="225" alt="Zilker Park detail and local save action">
  <img src="Documentation/Screenshots/saved.png" width="225" alt="Saved Places local library and independent Field Guide">
</p>

Actual iPhone simulator captures from the baseline UI test suite, before the optional Demo typing-search control was added, showing the cobalt-and-ice-blue visual refresh and original **Guide** view. The Guide plots approximate public sample coordinates; it is not a street map and contains no Apple map imagery. See the [recoverable error state](Documentation/Screenshots/retry.png) and [iPad two-column layout](Documentation/Screenshots/ipad.png).

## Try it

Open `Places.xcodeproj` in Xcode with Swift 6 support and run the **Places** scheme on an iPhone or iPad simulator (iOS 17+). There are no third-party dependencies, API keys or developer-service accounts.

- **Demo** starts with five independently curated Austin landmarks. Use the native **Map** view or the offline **Guide** schematic. Try `parks`, `library`, or `retry` (first `retry` search intentionally fails; Retry search recovers). Optionally enable **Search as you type (Demo only)** to search local fixtures after a 350 ms typing pause. It starts off each launch, is not persisted, and never submits a Live query.
- **Live** sends search terms you explicitly submit to MapKit and always displays the Apple Map alongside live search results. Internet is required. Live results are transient/read-only and cannot be bookmarked; the app does not request device location.
- Tap a marker or list row for details. Bookmark **Demo** landmarks into Saved; names, notes, categories and approximate reference coordinates are stored locally and can be revisited in the offline Guide. Remove them whenever you choose. Native Map view may need connectivity; no map tiles are stored for offline use.

## Engineering decisions

- **Concurrency with explicit ownership:** the main-actor `SearchStore` assigns each explicit search or opt-in Demo typing generation a request ID; overwriting that ID before cancellation prevents an old response from replacing current results or clearing a newer task handle. A single task owns the optional debounce and subsequent search; both the delay-to-service transition and final commit are guarded by request identity. An injected sleeper makes tests deterministic.
- **Real integration and deterministic demo:** `PlaceSearching` abstracts the service boundary. The live adapter wraps `MKLocalSearch`; the offline actor uses curated fixtures. MapKit objects are converted to `Sendable` transient value snapshots. No real search is needed for deterministic tests.
- **Persistence with a clear data boundary:** a SwiftData `@Model` stores only the independently authored canonical Demo fixtures. The repository checks exact fixture equality, rather than trusting a source flag, before every save. It explicitly commits or rolls back; no live MapKit search result fields are persisted. Tests reopen a real temporary disk store and reject both non-demo results and a spoofed demo snapshot.
- **Native platform interaction:** Apple Map markers and selection, SwiftUI tabs, adaptive iPad map/list layout, accessible list controls, details and working/error/empty states. The independent Guide uses SwiftUI to plot only curated demo coordinates; it has no cartographic street, route, or POI tiles.

See [architecture decisions](Documentation/Architecture.md) and [verification](Documentation/Verification.md) for details, actual evidence and scope.

## Build and test

**Verified:** the updated app/test targets compiled and all 15 app-hosted XCTest cases passed (9 baseline + 6 new deterministic debounce tests). The baseline also passed 4 actual iPhone UI tests and an unsigned generic iOS Release archive. Those UI tests, screenshots and archive were not rerun for this feature; see [verification](Documentation/Verification.md) for precise scope.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Places.xcodeproj -scheme Places \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=latest' \
  -derivedDataPath .build/Debug -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO test
```

Adjust the destination to an installed simulator. The checked-in Xcode project requires no generation step; the two optional scripts reproduce its structure and original icon using Python's standard library.

## Privacy and limitations

No account, ads, analytics, cloud database, location permission, background tracking or developer-operated networking. Demo Guide and saved sample details are local. Live search uses Apple's MapKit service, and native Map view can load Apple map imagery. Live MapKit result data remains transient; no offline map imagery or raw live-place records are saved. The schematic is an illustrative arrangement of approximate public landmark coordinates, not navigation guidance. Routing, opening hours and verified business recommendations are out of scope.

Portfolio demonstration by Vladislav Tugolukov. Not a shipped navigation service. Original standalone source and artwork; Apple SDKs, system symbols and map content remain subject to their respective terms.
