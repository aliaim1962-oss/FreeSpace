import XCTest

/// Снимает экраны для публикации на демо-медиатеке.
final class DemoShots: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    func test1Photos() {
        app.launchArguments = ["-didOnboard", "NO"]
        app.launch()
        pause(3); snap("01-welcome")
        start()
        snap("02-start")
        app.buttons["Проверить медиатеку"].tap()
        allowPhotos()
        for i in 1...14 { snap("03-scan-\(String(format: "%02d", i))"); pause(0.2) }
        waitForResults()
        snap("04-results")
        app.swipeUp(velocity: .slow); pause(1.5); snap("05-found")
        app.swipeUp(); pause(1.5); snap("06-found-bottom")

        open("Похожие снимки"); pause(3); snap("07-similar"); back()
        open("Точные копии"); pause(3); snap("08-copies"); back()
        open("Большие видео"); pause(3); snap("09-videos"); back()
        open("Скриншоты")
        app.buttons["Подобрать"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Отмечено: '")).firstMatch.waitForExistence(timeout: 240))
        pause(1.5); snap("10-screenshots"); back()

        for _ in 0..<4 { app.swipeDown() }
        button("Осталось фото и видео").tap()
        pause(2); snap("11-swipe-hub")
        app.buttons["Разобрать подряд"].tap()
        pause(3); snap("12-swipe")
        drag(by: 0.215, name: "13-swipe-keep")
        pause(1); app.buttons["Оставить"].tap()
        pause(2)
        if app.buttons["Пауза"].exists { snap("14-swipe-video"); app.buttons["Оставить"].tap(); pause(2) }
        drag(by: -0.215, name: "15-swipe-delete")
        pause(1); app.buttons["Удалить"].tap()
        pause(2); snap("16-swipe-next")
        for _ in 0..<3 { app.buttons["Оставить"].tap(); pause(1.2) }
        app.buttons["Закончить"].tap()
        pause(1.5); snap("17-swipe-summary")
        app.buttons["Проверить отмеченное"].tap()
        XCTAssertTrue(button("Удалить ").waitForExistence(timeout: 10))
        pause(3); snap("18-trash")
        button("Удалить ").tap()
        confirm("19-system-dialog")
        XCTAssertTrue(app.buttons["Понятно"].waitForExistence(timeout: 60))
        for i in 1...4 { snap("20-done-\(i)"); pause(0.3) }
        app.buttons["Понятно"].tap()
        app.tabBars.buttons["Приложения"].tap()
        pause(1.5); snap("21-apps")
    }

    func test2Compress() {
        start()
        app.buttons["Проверить медиатеку"].tap()
        allowPhotos()
        waitForResults()
        open("Сжать видео")
        pause(3); snap("22-compress-list")
        button("1:02").tap()
        let percent = app.staticTexts.matching(NSPredicate(format: "label MATCHES '.*(4[5-9]|5[0-9]|6[0-9])%.*'")).firstMatch
        if percent.waitForExistence(timeout: 500) { snap("23-compress-work") }
        XCTAssertTrue(app.buttons["Заменить оригинал"].waitForExistence(timeout: 600))
        pause(2); snap("24-compress-compare")
        app.buttons["Оригинал"].tap()
        pause(1.5); snap("25-compress-original")
        app.buttons["Заменить оригинал"].tap()
        confirm("26-compress-dialog")
        XCTAssertTrue(app.staticTexts["Видео сжато"].waitForExistence(timeout: 60))
        for i in 1...4 { snap("27-compress-done-\(i)"); pause(0.3) }
    }

    func test3Files() {
        app.launchEnvironment["UITEST_FOLDER"] = "/tmp/Загрузки"
        start()
        app.tabBars.buttons["Файлы"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Проверено файлов'")).firstMatch.waitForExistence(timeout: 90))
        pause(1.5); snap("28-files")
        button("Точные копии").tap()
        pause(4); snap("29-file-copies")
        back()
        button("Больше 50 МБ").tap()
        pause(4); snap("30-file-large")
    }

    // MARK: Помощники

    private func start() {
        app.terminate()
        app.launchArguments = ["-didOnboard", "YES"]
        app.launch()
        pause(2.5)
    }

    private func allowPhotos() {
        let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'full' OR label CONTAINS[c] 'полн' OR label CONTAINS[c] 'всем'")).firstMatch
        if allow.waitForExistence(timeout: 8) { allow.tap() }
    }

    private func waitForResults() {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Найдено на'")).firstMatch.waitForExistence(timeout: 300))
        pause(2.5)
    }

    private func open(_ title: String) {
        let card = button(title)
        // Карточка должна быть выше красной кнопки корзины.
        let limit = app.frame.height * 0.8
        for _ in 0..<8 where !card.exists || card.frame.midY > limit { app.swipeUp(velocity: .slow) }
        for _ in 0..<8 where card.frame.midY < 110 { app.swipeDown(velocity: .slow) }
        pause(0.5)
        card.tap()
    }

    /// Держит карточку сдвинутой и снимает её с фонового потока.
    private func drag(by share: CGFloat, name: String) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + share, dy: 0.43))
        let lock = NSLock()
        var shots: [XCUIScreenshot] = []
        let done = expectation(description: name)
        DispatchQueue.global().async {
            for _ in 0..<14 {
                Thread.sleep(forTimeInterval: 0.3)
                let shot = XCUIScreen.main.screenshot()
                lock.withLock { shots.append(shot) }
            }
            done.fulfill()
        }
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 400, thenHoldForDuration: 3)
        wait(for: [done], timeout: 30)
        for (i, shot) in shots.enumerated() { keep(shot, "\(name)-\(String(format: "%02d", i))") }
    }

    private func confirm(_ name: String) {
        let ok = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Удалить' OR label == 'Delete'")).firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 30), springboard.debugDescription)
        pause(1); snap(name)
        ok.tap()
    }

    private func pause(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }
    private func back() { app.navigationBars.buttons.firstMatch.tap(); pause(1) }
    private func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private func snap(_ name: String) { keep(XCUIScreen.main.screenshot(), name) }
    private func keep(_ screenshot: XCUIScreenshot, _ name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
