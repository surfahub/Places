# Verification

Executed December 29, 2026 with Xcode 27.0 and the iOS 27.0 SDK. Targets use Swift 6 and complete strict-concurrency checking, with iOS 17+ deployment. The final app/test products were compiled and then exercised through Xcode on the iOS 27.0 simulator. The cobalt/ice-blue visual refresh was separately rebuilt and rerun through the same full 13-test suite (zero failures) and unsigned Release archive; all five screenshots were recaptured directly from the refreshed app.

## Executed local results

| Check | Result |
|---|---|
| Debug simulator compilation (app, unit and UI targets) | Succeeded |
| App-hosted XCTest | 9 passed, 0 failures |
| Actual iPhone XCUITest | 4 passed, 0 failures |
| Unsigned generic iOS Release archive | Succeeded; app privacy manifest embedded |
| iPad Pro 13-inch (M5) simulator launch | Succeeded; visually reviewed two-column Guide layout |
| Screenshots | Four actual iPhone UI test captures and one actual iPad capture; all independent Guide imagery |

### Deterministic concurrency and data tests

- A starts; B supersedes and cancels A; B succeeds; A deliberately completes successfully late; B stays current.
- A fails late after B succeeds; no stale error replaces B. A failure while B is still working cannot clear B's task handle; B can still be cancelled and its subsequent uncooperative completion is ignored.
- Changing search mode revokes a pending request and selects the separately injected adapter; old results cannot commit.
- Failure, Retry, trimmed input, blank reset, initial public fixtures, concrete demo filtering/zero results and the recoverable simulated error.
- SwiftData in-memory save/remove idempotence; an actual temporary disk store saves a complete independent fixture, reopens it and verifies value equality, deletes and reopens again to confirm absence.
- Durable-data boundary: reject both a non-demo synthetic live result and a modified snapshot masquerading as a demo fixture (same ID and source flag). No records are inserted by rejected operations; canonical independent fixture saves still work.

The controlled actor tests await each registered request, explicitly complete continuations in the chosen order, await the actual returned operations, then assert state. There are no sleep-based race assertions.

### Actual app UI tests

The real iPhone app exercised initial list and independent Guide, visible and individually accessible Guide markers, native Map↔Guide display switch, Guide marker detail navigation, bookmark/save, Saved list detail navigation, removal and empty collection, search filtering, no results, simulated error and Retry, Demo↔Live selection, and working-search cancellation. A separate UI test injects a synthetic **live-presentation** fixture (not an Apple Maps response) and verifies that Live has no Guide option, result rows have no bookmark, detail has no Save control, and the saved library stays empty. This does not depend on an external live search service.

UI tests use isolated in-memory storage. Debug-only test injection slows the local fixture service for reliable Cancel interaction and supplies synthetic read-only Live presentation data. A short pause before detail screenshot capture lets the sheet animation settle; no assertion relies on that pause.

Final captures: [Explore](Screenshots/explore.png), [Detail](Screenshots/detail.png), [Saved](Screenshots/saved.png), [Retry](Screenshots/retry.png), [iPad Explore](Screenshots/ipad.png). All are actual running-app screenshots of the independently authored Guide presentation (no Apple map tiles, labels or cartography). Native Apple Maps rendering and system attribution were visually observed earlier in local QA; those screenshots are intentionally not included in the public project. Final UI tests switch to the native Map and back without publishing imagery.

## Limits and next steps

- Unsigned archive checks device-slice compilation and structure, not signing, physical installation, TestFlight, App Store validation or production release.
- `MKLocalSearch` adapter is compiled, but no external live search query was submitted during tests. Actual service responses and ranking remain separate integration checks. Live result values are transient; only the canonical independent sample fixtures can be saved. Native Apple Map display may use internet connectivity; offline map tiles are neither promised nor stored.
- Native map marker selection is implemented, while UI tests verify the independent Guide marker, list alternative and native Map display switch. Dedicated native map gesture/marker interaction, physical hardware, iOS 17 runtime, iPad multitasking/landscape, dark-mode visuals, VoiceOver and Dynamic Type acceptance remain unverified.
- No app location request, routing, opening-hours validation, CloudKit sync, live identifier persistence, account or external developer service. This standalone project is a portfolio exercise, not a navigation service.


## Optional Demo search-as-you-type — December 30, 2026

Baseline main: 179307de94d7. Final arm64 generic simulator build-for-testing
succeeded for app, hosted XCTest target and UI-test target. The updated
hosted suite ran on one iPhone 18 Pro iOS 27.0 simulator with low-priority
two-job commands, UI tests explicitly excluded. Xcode result summary:
**15 passed, 0 failed, 0 skipped within the selected hosted suite** (9 baseline + 6
new); result `.build/Places-DemoDebounce-Tests.xcresult`.

New tests use a continuation-controlled delay and indexed request actor;
no wall-clock sleeps establish test outcomes.

- Default off, opt-in Demo only; explicit Live submit goes directly to the
  injected Live adapter and Live typing performs no work.
- A canceled debounce waking late cannot start the service or clear B.
- A → B → A concurrent generations: old A success while the final A is
  working cannot overwrite it, and late B failure cannot replace final A.
- Explicit submit and Retry bypass a replaced pending debounce.
- Opt-out, mode switch and blank typing invalidate pending automatic work.
- Cancel/opt-out invalidate in-flight automatic work without canceling an
  explicit submit simply because the switch is turned off.

Existing Save repository and data boundary tests passed unchanged. No
UserDefaults or persistence change, no real external query, no MapKit-derived
data persistence, no real Live traffic. No simulator UI interaction, updated
screenshots, UI keyboard-dismissal verification or Release archive was run
for this enhancement; the previous verified XCUITest suite and visual captures
above are historical. The one simulator was shut down after hosted execution.

```sh
xcodebuild -project Places.xcodeproj -scheme Places   -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/Debug   -jobs 2 ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build-for-testing

xcodebuild -project Places.xcodeproj -scheme Places   -destination 'platform=iOS Simulator,name=iPhone 18 Pro'   -derivedDataPath .build/Debug -parallel-testing-enabled NO -jobs 2   -only-testing:PlacesTests CODE_SIGNING_ALLOWED=NO test-without-building
```
