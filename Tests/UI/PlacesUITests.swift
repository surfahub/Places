import XCTest

@MainActor
final class PlacesUITests: XCTestCase {
    func testExploreDetailsSavedLibraryAndRemoval() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Somewhere new."].waitForExistence(timeout: 5))
        let row = app.buttons["place.demo-zilker"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture(app, "explore")
        // Explore the real native map and then switch back to the independent guide.
        let guideMarker = app.buttons["guide.demo-zilker"]
        XCTAssertTrue(app.staticTexts["fieldGuideHeading"].exists)
        XCTAssertTrue(guideMarker.exists, app.debugDescription)
        app.buttons["Map"].tap(); XCTAssertFalse(app.staticTexts["fieldGuideHeading"].exists)
        app.buttons["Guide"].tap(); XCTAssertTrue(app.staticTexts["fieldGuideHeading"].waitForExistence(timeout: 5))
        XCTAssertTrue(guideMarker.exists, app.debugDescription)
        guideMarker.tap()
        XCTAssertEqual(app.staticTexts["detailTitle"].label, "Zilker Metropolitan Park")
        // Screenshot staging only: let the presenting sheet finish animating.
        Thread.sleep(forTimeInterval: 0.8)
        capture(app, "detail")
        let save = app.buttons["savePlace"]
        save.tap(); XCTAssertTrue(save.label.contains("Remove"))
        app.buttons["closeDetail"].tap()
        app.tabBars.buttons["Saved"].tap()
        XCTAssertTrue(app.buttons["place.demo-zilker"].waitForExistence(timeout: 5))
        capture(app, "saved")
        app.buttons["place.demo-zilker"].tap()
        XCTAssertEqual(app.staticTexts["detailTitle"].label, "Zilker Metropolitan Park")
        app.buttons["closeDetail"].tap()
        app.buttons["bookmark.demo-zilker"].tap()
        XCTAssertTrue(app.staticTexts["emptySaved"].waitForExistence(timeout: 5))
    }

    func testDemoSearchFilterEmptyAndRetry() {
        let app = launch()
        enter("parks", app: app)
        XCTAssertTrue(app.staticTexts["resultCount"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["resultCount"].label.contains("2 places"))
        enter("no-such-place", app: app)
        XCTAssertTrue(app.staticTexts["No matching places"].waitForExistence(timeout: 5))
        enter("retry", app: app)
        let error = app.staticTexts["searchError"]
        XCTAssertTrue(error.waitForExistence(timeout: 5)); XCTAssertTrue(error.label.contains("simulated"))
        capture(app, "retry")
        app.buttons["retrySearch"].tap()
        XCTAssertTrue(app.staticTexts["resultCount"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["resultCount"].label.contains("5 places"))
        // The mode itself is exercised without sending a network search.
        app.buttons["Live"].tap()
        XCTAssertTrue(app.staticTexts["Start exploring"].waitForExistence(timeout: 5))
        app.buttons["Demo"].tap()
        XCTAssertTrue(app.staticTexts["resultCount"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["resultCount"].label.contains("5 places"))
    }
    func testLivePresentationCannotSaveSyntheticLiveResult() {
        let app = launch(fakeLive: true)
        app.buttons["Live"].tap()
        XCTAssertFalse(app.buttons["Guide"].exists)
        enter("public test landmark", app: app)
        let live = app.buttons["place.test-live"]
        XCTAssertTrue(live.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bookmark.test-live"].exists)
        live.tap()
        XCTAssertEqual(app.staticTexts["detailTitle"].label, "Synthetic live result")
        XCTAssertFalse(app.buttons["savePlace"].exists)
        XCTAssertFalse(app.buttons["Guide"].exists)
        app.buttons["closeDetail"].tap()
        app.tabBars.buttons["Saved"].tap()
        XCTAssertTrue(app.staticTexts["emptySaved"].waitForExistence(timeout: 5))
    }
    func testWorkingSearchCanBeCancelled() {
        let app = launch(slow: true)
        enter("parks", app: app)
        let cancel = app.buttons["cancelSearch"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5)); cancel.tap()
        XCTAssertTrue(app.staticTexts["Start exploring"].waitForExistence(timeout: 5))
    }
    private func launch(slow: Bool = false, fakeLive: Bool = false) -> XCUIApplication {
        let app = XCUIApplication(); app.launchEnvironment["PLACES_UI_TEST"] = "1"
        if slow { app.launchEnvironment["PLACES_UI_TEST_SLOW"] = "1" }
        if fakeLive { app.launchEnvironment["PLACES_UI_TEST_FAKE_LIVE"] = "1" }
        app.launch(); return app
    }
    private func enter(_ query: String, app: XCUIApplication) {
        let clear = app.buttons["Clear search"]
        if clear.exists { clear.tap() }
        let field = app.textFields["searchQuery"]
        field.tap(); field.typeText(query); app.buttons["findPlaces"].tap()
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name
        attachment.lifetime = .keepAlways; add(attachment)
    }
}
