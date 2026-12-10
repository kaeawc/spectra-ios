import XCTest

/// End-to-end tests against the real app and the real mobile-core engine. `--ui-testing` swaps
/// only the network probe for fixed results (see `AppEnvironment.probe`), so the engine sees the
/// same replay on every run.
final class SpectraUITests: XCTestCase {
    @MainActor
    func testShowsTheCoreOnLaunch() {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["core.version"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["core.status"].label, "Running")
        XCTAssertEqual(app.staticTexts["core.tier"].label, "store")
        attachScreenshot(of: app, named: "Core")
    }

    @MainActor
    func testExerciseReplaysConnectionsIntoTheEngine() {
        let app = launchApp()

        let button = app.buttons["exercise.button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()

        let replayed = app.staticTexts["exercise.replayed"]
        XCTAssertTrue(replayed.waitForExistence(timeout: 10))
        XCTAssertEqual(replayed.label, "2 connections, 6/6 packets")
        // graph.facebook.com is in the Exodus tracker list.
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any)["engine.finding.0"].waitForExistence(timeout: 10))
        attachScreenshot(of: app, named: "Exercise")
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        return app
    }

    /// Keeps a screenshot in the result bundle even when the test passes; CI exports them as the
    /// `screenshots-<platform>` artifact.
    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
