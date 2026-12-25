import XCTest

final class BenchTests: XCTestCase {
    func testScanTwice() {
        let app = XCUIApplication(), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-didOnboard", "YES"]
        for run in 1...2 {
            app.launch()
            app.buttons["Проверить медиатеку"].tap()
            let allow = springboard.buttons["Allow Full Access"]
            if run == 1, allow.waitForExistence(timeout: 5) { allow.tap() }
            let start = Date()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Найдено на'")).firstMatch.waitForExistence(timeout: 900))
            print("BENCH run \(run): \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
            let count = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Проверено снимков'")).firstMatch.label
            print("BENCH \(count)")
            app.terminate()
        }
    }
}
