import XCTest

/// End-to-end flows through the UI against a fresh in-memory store
/// (`-ui-testing`), so the real on-device store is never touched.
@MainActor
final class TaskFlowUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testCreateEditAndDeleteATask() {
        let app = XCUIApplication.launchForTesting()
        // Empty list.
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Create and manage your tasks."].exists)

        // Create.
        app.buttons["Create task"].tap()
        let createBar = app.navigationBars["Create a task"]
        XCTAssertTrue(createBar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["task_status"].exists, "status is only editable after creating")
        app.enter("  Prepare project proposal  ", into: app.textFields["task_title"])
        app.enter("Outline and budget", into: app.descriptionField)
        app.buttons["task_submit"].tap()

        // The new task's details are shown (title trimmed).
        let detailTitle = app.staticTexts["task_detail_title"]
        XCTAssertTrue(detailTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(detailTitle.label, "Prepare project proposal")
        XCTAssertEqual(app.staticTexts["task_detail_description"].label, "Outline and budget")
        XCTAssertTrue(app.staticTexts["Status: To do"].exists)

        // Edit title, clear the description, change the status.
        app.buttons["Edit task"].tap()
        let editBar = app.navigationBars["Edit task"]
        XCTAssertTrue(editBar.waitForExistence(timeout: 5))
        app.enter("Send project proposal", into: app.textFields["task_title"], replacing: true)
        app.enter("", into: app.descriptionField, replacing: true)
        app.buttons["task_status"].tap()
        app.buttons["In progress"].firstMatch.tap()
        app.buttons["task_submit"].tap()

        XCTAssertTrue(app.staticTexts["Status: In progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(detailTitle.label, "Send project proposal")
        XCTAssertEqual(app.staticTexts["task_detail_description"].label, "No description has been added.")

        // The list shows the edit.
        app.goBack()
        XCTAssertTrue(app.staticTexts["Send project proposal"].waitForExistence(timeout: 5))

        // Delete from the details screen, after confirming.
        app.staticTexts["Send project proposal"].tap()
        app.buttons["Delete Send project proposal"].tap()
        let alert = app.alerts["Delete task?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Delete “Send project proposal”? This action cannot be undone."].exists)
        alert.buttons["Delete task"].tap()

        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 5))
    }

    func testFormShowsValidationErrors() {
        let app = XCUIApplication.launchForTesting()
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["Create task"].tap()
        let createBar = app.navigationBars["Create a task"]
        XCTAssertTrue(createBar.waitForExistence(timeout: 5))

        // Empty, then blank (trimmed to empty).
        app.buttons["task_submit"].tap()
        let titleError = app.staticTexts["task_title_error"]
        XCTAssertTrue(titleError.waitForExistence(timeout: 5))
        XCTAssertEqual(titleError.label, "Title is required")
        app.enter("   ", into: app.textFields["task_title"])
        app.buttons["task_submit"].tap()
        XCTAssertEqual(titleError.label, "Title is required")

        // Too long.
        app.enter(String(repeating: "a", count: 201), into: app.textFields["task_title"], replacing: true)
        app.buttons["task_submit"].tap()
        XCTAssertTrue(
            app.staticTexts["Title must be 200 characters or fewer"].waitForExistence(timeout: 5))

        // Nothing was saved.
        createBar.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 5))
    }

    func testSwipeToDeleteAsksForConfirmation() {
        let app = XCUIApplication.launchForTesting(sampleData: true)
        let row = app.staticTexts["Book flights"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        app.buttons["Delete Book flights"].tap()

        // Cancel keeps the task.
        app.alerts["Delete task?"].buttons["Cancel"].tap()
        XCTAssertTrue(row.exists)

        row.swipeLeft()
        app.buttons["Delete Book flights"].tap()
        app.alerts["Delete task?"].buttons["Delete task"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Review pull request"].exists)
    }

    func testExportThenImportIntoAnEmptyStore() {
        // Export the sample tasks.
        var app = XCUIApplication.launchForTesting(sampleData: true, testingFiles: true)
        XCTAssertTrue(app.staticTexts["Book flights"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        app.buttons["settings_export"].tap()
        let result = app.staticTexts["settings_result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Your tasks were exported.")

        // Relaunch with an empty store and import the file.
        app.terminate()
        app = XCUIApplication.launchForTesting(testingFiles: true)
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        app.buttons["settings_import"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Import finished: 3 added, 0 updated, 0 skipped, 0 invalid.")

        // Importing the same file again changes nothing.
        app.buttons["settings_import"].tap()
        XCTAssertTrue(
            app.staticTexts["Import finished: 0 added, 0 updated, 3 skipped, 0 invalid."].waitForExistence(timeout: 5))

        app.navigationBars["Settings"].buttons["Done"].tap()
        for title in ["Prepare project proposal", "Review pull request", "Book flights"] {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
        }
    }
}
