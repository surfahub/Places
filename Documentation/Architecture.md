# Architecture decisions

## 1. Separate discovery, display and storage

`Place` is an immutable `Sendable` value snapshot (identity, name, area, category, approximate coordinate, description, demo flag). `PlaceSearching` returns these values rather than leaking MapKit objects into view state. Demo search is an actor with independently authored public landmark data and a deterministic error/retry scenario. Live search uses `MKLocalSearch`; it is explicitly selected and always rendered with the native Apple Map. MapKit-derived results are transient and read-only. The saved library contains only the independent demo fixtures.

In a live response, MapKit identifiers are used when available; a normalized name plus rounded coordinate is a transient fallback for older OS or missing identifiers. Results are deduplicated within each response. There is no cross-source identity reconciliation or live persistence. The native Map and independent Field Guide are distinct presentations: Guide plots the canonical sample coordinates as relative positions over an original schematic grid, not a street map. It never accepts live MapKit values or includes Apple map imagery. This gives the demo a genuinely local visual alternative without simulating real geography or offline cartography.

## 2. A new search revokes old authority

```mermaid
sequenceDiagram
    participant View
    participant Store as MainActor search store
    participant Adapter
    View->>Store: Submit A
    Store->>Adapter: search(A)
    View->>Store: Submit B
    Note over Store: Publish B's ID, then cancel A
    Store->>Adapter: search(B)
    Adapter-->>Store: B succeeds
    Store-->>View: Results(B)
    Adapter-->>Store: A completes late
    Note over Store: A no longer owns state; ignore
```

`SearchPhase` models idle, debouncing(request ID, query), working(request ID, query), results(query, places), and failed(query, message). The displayed map/list/status derives from that state. Explicit submit permits replacement while a search is in flight and bypasses the debounce. Blank submit resets to curated results in Demo or idle in Live. Mode switch or Cancel invalidates the old ID before cancellation. The commit guard prevents a late success or error from replacing the current search or clearing a newer task. Main-actor isolation serializes publication but does not guarantee response ordering across an `await`.

An optional session-local Demo typing mode owns a single task for the 350 ms
delay and service call. Typing uses the TextField binding setter so changing
text from mode selection or explicit Clear does not schedule an extra search.
Each edit creates a fresh UUID even when text returns to an earlier value
(A → B → A). A canceled sleeper must pass both the cancellation check and
the current-generation guard before calling the service. A late service
completion may commit only for its current UUID. Disabling auto-search or
switching mode revokes automatic work; a manual submit or Retry replaces
the debounce immediately. Live typing never enters this path, even if Demo
opt-in remains selected during the session. The toggle stores no preference
or query in UserDefaults. The existing projected focus binding and Search
submit label remain the explicit keyboard interaction; only explicit submit
dismisses focus.

MapKit's search is cancelled through a task cancellation handler and per-flight main-actor owner; cancellation checks occur before and after the service request. A continuation-controlled test actor deliberately ignores cancellation. Tests await each request registration and the actual task after explicit completion. No race reproduction relies on wall-clock sleeps.

## 3. Durable storage boundary and MapKit data

`SavedPlace` is a SwiftData model with a unique stable ID. Its initializer is not exposed outside the persistence file. `SavedPlaces` checks exact equality against the independently created `PlaceFixtures.featured` list before constructing a model; neither an arbitrary live value nor a value masquerading as a demo fixture can be written. Live result rows and details have no bookmark control. Persistent storage explicitly disables CloudKit and app groups. A main-actor repository owns an injected `ModelContext`, commits changes explicitly, and rolls back failed writes. `@Query` reads the library in SwiftUI. No model objects cross actor boundaries. An unavailable persistent container produces an error state rather than silently replacing the library.

An in-memory container checks idempotence and the rejection boundary; a temporary on-disk container checks insert, reopen, delete and reopen. UI tests use an isolated in-memory container.

**Future design, not implemented:** an identifier-only bookmark for eligible MapKit places could be investigated using Apple's explicit place-identifier API and on-demand rehydration ([Apple's nearby points of interest sample](https://developer.apple.com/documentation/mapkit/interacting-with-nearby-points-of-interest)). Any such design would need a separate current terms review, avoid persistent raw Map Data, handle unavailable/changed results, and keep Apple Map attribution and display requirements. This version deliberately does not save live identifiers either; only independent Demo data is durable.

## 4. Product and privacy tradeoffs

Explore and Saved offer an independent Guide or native Map for the demo, with a matching list. Compact screens stack them; regular-width screens show them side-by-side. Live results always use Apple Map. Details are accessible through the list alternative without selecting a visual marker. A graphic urban-travel aesthetic uses an ice-blue canvas, cobalt and navy, high-contrast heavy sans-serif headings, crisp cards, blueprint-style guide grid and restrained lime accents. No location permission or routing feature is included. The initial region is public Austin coordinates. Live searches may send submitted terms to Apple; native Map renders Apple imagery with attribution, whereas Guide has no tiles or network dependency.

Physical/device accessibility acceptance, live MapKit response quality, schema migration, production privacy/security review and cross-source identity reconciliation remain future work. Map imagery from native views was retained as local QA evidence, while public screenshots use the independent Guide only.
