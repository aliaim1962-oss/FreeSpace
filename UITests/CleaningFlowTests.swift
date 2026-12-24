import XCTest

/// Проходит путь человека на симуляторе. Снимки и файлы готовит .github/workflows/simulator.yml.
final class CleaningFlowTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    func testPhotos() {
        app.launch()
        snap("01-start")
        app.buttons["Проверить медиатеку"].tap()
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        waitForResults()
        snap("02-results")
        XCTAssertTrue(button(containing: "Проверить: 1,").exists, "Заранее отмечена только лишняя копия")

        // Похожие: решённая группа исчезает.
        button(containing: "Похожие снимки").tap()
        XCTAssertTrue(app.buttons["Оставить лучшее"].waitForExistence(timeout: 10))
        snap("03-similar")
        app.buttons["Оставить лучшее"].tap()
        XCTAssertTrue(app.staticTexts["Всё разобрано"].waitForExistence(timeout: 10))
        back()

        // После перезапуска и новой проверки она не возвращается, а отметки целы.
        Thread.sleep(forTimeInterval: 1)
        app.terminate()
        app.launch()
        app.buttons["Проверить медиатеку"].tap()
        waitForResults()
        XCTAssertFalse(button(containing: "Похожие снимки").isEnabled)
        XCTAssertTrue(button(containing: "Проверить: 3,").exists)

        // Скриншоты: билет не отмечается.
        app.swipeUp()
        button(containing: "Скриншоты").tap()
        XCTAssertTrue(app.buttons["Подобрать"].waitForExistence(timeout: 10))
        app.buttons["Подобрать"].tap()
        let picked = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Отмечено: '")).firstMatch
        XCTAssertTrue(picked.waitForExistence(timeout: 90))
        snap("04-screenshots")
        XCTAssertEqual(picked.label, "Отмечено: 2. Похожи на важные, не отмечены: 1.")

        // Свайпы: остался один билет, оставляем его.
        app.buttons["Разобрать свайпами"].tap()
        XCTAssertTrue(app.staticTexts["1 из 1"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("05-swipe")
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["Всё разобрано"].waitForExistence(timeout: 10))
        app.buttons["Готово"].tap()

        // Удаление.
        button(containing: "Проверить: 5,").tap()
        let delete = button(containing: "Удалить 5")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        snap("06-review")
        delete.tap()
        confirmSystemDelete()
        XCTAssertTrue(app.staticTexts["Удалено: 5 объектов"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 0.6)
        snap("07-done")
        app.buttons["Понятно"].tap()
        XCTAssertFalse(button(containing: "Проверить: ").waitForExistence(timeout: 2))

        app.tabBars.buttons["Приложения"].tap()
        snap("11-apps")
    }

    func testFiles() {
        let folder = "/tmp/freespace-ui"
        app.launchEnvironment["UITEST_FOLDER"] = folder
        app.launch()
        app.tabBars.buttons["Файлы"].tap()
        let copies = button(containing: "Точные копии")
        XCTAssertTrue(copies.waitForExistence(timeout: 20))
        snap("08-files")
        copies.tap()
        let open = button(containing: "Открыть ")
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        snap("09-file-copies")
        open.tap()
        Thread.sleep(forTimeInterval: 4)
        snap("10-file-preview")
        XCTAssertFalse(open.isHittable, "Просмотр должен открыться поверх списка")
        let done = app.buttons.matching(NSPredicate(format: "label IN {'Done', 'Готово', 'Close', 'Закрыть'}")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), app.debugDescription)
        done.tap()

        button(containing: "Проверить: 1,").tap()
        button(containing: "Удалить 1,").tap()
        app.alerts.buttons["Да, удалить"].tap()
        XCTAssertTrue(app.staticTexts["Удалено: 1 файл"].waitForExistence(timeout: 15))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        XCTAssertEqual(left.filter { $0.hasSuffix(".pdf") }, ["original.pdf"])
        XCTAssertTrue(left.contains("other.txt"))
    }

    private func waitForResults() {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Найдено на'"))
            .firstMatch.waitForExistence(timeout: 120))
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func back() { app.navigationBars.buttons.firstMatch.tap() }

    private func confirmSystemDelete() {
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            for owner in [springboard, app] {
                let confirm = owner.alerts.buttons["Delete"].firstMatch
                if confirm.exists {
                    confirm.tap()
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("iOS не показала окно подтверждения:\n\(springboard.debugDescription)")
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
