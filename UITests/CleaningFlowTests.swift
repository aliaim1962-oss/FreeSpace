import XCTest

/// Проходит весь путь на симуляторе: проверка, просмотр, удаление лишней копии.
/// Перед запуском в медиатеку добавляют два одинаковых файла (см. .github/workflows/simulator.yml).
final class CleaningFlowTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    func testFindsAndDeletesOnlyTheExtraCopy() {
        app.launch()
        snap("1-start")

        app.buttons["Проверить медиатеку"].tap()
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 15) { allow.tap() }

        let duplicates = app.staticTexts["Точные копии"]
        XCTAssertTrue(duplicates.waitForExistence(timeout: 120))
        snap("2-results")

        duplicates.tap()
        XCTAssertTrue(app.staticTexts["Лучшее"].waitForExistence(timeout: 10) || app.buttons["Фото"].exists)
        snap("3-duplicates")
        app.navigationBars.buttons.firstMatch.tap()

        button("Проверить выбранное: 1").tap()
        let delete = button("Удалить 1")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        snap("4-review")
        delete.tap()

        confirmSystemDelete()
        let alert = app.alerts["Очистка"]
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        snap("6-done")
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Удалено: 1 объект")).firstMatch.exists)
        alert.buttons["Понятно"].tap()
        XCTAssertFalse(button("Проверить выбранное").exists)

        app.tabBars.buttons["Файлы"].tap()
        snap("7-files")
        app.tabBars.buttons["Приложения"].tap()
        snap("8-apps")
    }

    private func confirmSystemDelete() {
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            for owner in [springboard, app] {
                let confirm = owner.alerts.buttons["Delete"].firstMatch
                if confirm.exists {
                    snap("5-ios-confirmation")
                    confirm.tap()
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        snap("5-no-confirmation")
        XCTFail("iOS не показала окно подтверждения:\n\(springboard.debugDescription)")
    }

    private func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
