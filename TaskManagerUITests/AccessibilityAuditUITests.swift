import XCTest

/// Runs Xcode's accessibility audit (contrast, Dynamic Type, labels, hit
/// areas, ...) on every screen, against a fresh in-memory store.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication.launchForTesting(testingFiles: true)
    }

    func testEveryScreenPassesTheAudit() throws {
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        try audit("empty list")

        app.buttons["Create task"].tap()
        let createBar = app.navigationBars["Create a task"]
        XCTAssertTrue(createBar.waitForExistence(timeout: 5))
        app.buttons["task_submit"].tap()
        XCTAssertTrue(app.staticTexts["task_title_error"].waitForExistence(timeout: 5))
        try audit("create form with errors")
        app.enter("Audit me", into: app.textFields["task_title"])
        app.enter("A description", into: app.descriptionField)
        app.buttons["task_submit"].tap()

        XCTAssertTrue(app.staticTexts["task_detail_title"].waitForExistence(timeout: 5))
        try audit("details")

        app.buttons["Edit task"].tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        try audit("edit form")
        app.navigationBars["Edit task"].buttons["Cancel"].tap()

        // The delete confirmation is a system alert (not audited: the audit
        // reports its own Dynamic Type handling, which the app cannot change).
        app.goBack()
        XCTAssertTrue(app.staticTexts["Audit me"].waitForExistence(timeout: 5))
        try audit("list")

        app.buttons["settings"].tap()
        app.buttons["settings_export"].tap()
        XCTAssertTrue(app.staticTexts["settings_result"].waitForExistence(timeout: 5))
        try audit("settings")
    }

    private func audit(_ screen: String) throws {
        try XCTContext.runActivity(named: "Audit \(screen)") { _ in
            try app.performAccessibilityAudit { issue in
                let ignored = self.isKnownSystemIssue(issue)
                if !ignored {
                    print(
                        "AUDIT [\(screen)] \(issue.compactDescription): \(issue.element?.debugDescription ?? "no element")"
                    )
                }
                return ignored
            }
        }
    }

    /// Findings on system UI that the app cannot change. Everything else fails
    /// the test. Keep this list short and explain every entry.
    private func isKnownSystemIssue(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        // Contrast between 3:1 and 4.5:1: the system's secondary label color and
        // the default tint (white on blue) used across iOS. Outright failures
        // ("Contrast failed") still fail the test.
        if issue.auditType == .contrast, issue.compactDescription == "Contrast nearly passed" {
            return true
        }
        guard let element = issue.element, element.exists else { return false }
        // Navigation bar titles and toolbar buttons (glass), top and bottom, are drawn by the system.
        let systemBars = app.navigationBars.allElementsBoundByIndex + app.toolbars.allElementsBoundByIndex
        if systemBars.contains(where: { $0.frame.contains(element.frame) }) {
            return true
        }
        // Single-line text fields scroll horizontally; the audit reports the
        // placeholder or value as clipped.
        if issue.auditType == .textClipped, element.elementType == .textField {
            return true
        }
        // Form link rows (Privacy Policy, Support) scale with Dynamic Type (checked
        // at the largest size) but are reported as partially unsupported.
        if issue.auditType == .dynamicType, element.elementType == .link {
            return true
        }
        // The Form picker's label ("Status") is laid out by the system.
        let picker = app.buttons["task_status"]
        if issue.auditType == .dynamicType, picker.exists, picker.frame.contains(element.frame) {
            return true
        }
        return false
    }
}
