import XCTest

/// Проходит путь человека на симуляторе. Снимки и файлы готовит .github/workflows/simulator.yml.
final class CleaningFlowTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    func testPhotos() {
        app.launchArguments = ["-didOnboard", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["Дальше"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 3)
        snap("00-welcome-1")
        app.buttons["Дальше"].tap()
        Thread.sleep(forTimeInterval: 1.8)
        snap("00-welcome-2")
        app.buttons["Дальше"].tap()
        XCTAssertTrue(app.buttons["Начать"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("00-welcome-3")
        app.buttons["Начать"].tap()
        // Аргумент запуска перекрывает сохранённую настройку, поэтому дальше знакомство отключаем явно.
        app.terminate()
        app.launchArguments = ["-didOnboard", "YES"]
        app.launch()
        Thread.sleep(forTimeInterval: 1.5)
        snap("01-start")
        app.buttons["Проверить медиатеку"].tap()
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        for i in 1...8 {
            snap("01-scan-\(i)")
            Thread.sleep(forTimeInterval: 0.15)
        }
        waitForResults()
        snap("02-results")
        XCTAssertTrue(button(containing: "Корзина: 1,").exists, "Заранее отмечена только лишняя копия")

        // Похожие: решённая группа исчезает.
        button(containing: "Похожие снимки").tap()
        XCTAssertTrue(app.buttons["Оставить лучшее"].waitForExistence(timeout: 10))
        // Первый кадр размыт, но его файл самый тяжёлый.
        XCTAssertTrue(app.staticTexts["Лучший: самый резкий"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("03-similar")
        compareShots()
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
        XCTAssertTrue(button(containing: "Корзина: 3,").exists)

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
        button(containing: "Корзина: 5,").tap()
        let delete = button(containing: "Удалить 5")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        snap("06-review")
        delete.tap()
        confirmSystemDelete()
        XCTAssertTrue(app.staticTexts["Удалено: 5 объектов"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 0.6)
        snap("07-done")
        app.buttons["Понятно"].tap()
        XCTAssertFalse(button(containing: "Корзина: ").waitForExistence(timeout: 2))

        swipeWholeLibrary()

        app.tabBars.buttons["Приложения"].tap()
        snap("11-apps")
    }

    /// Человек не соглашается с выбором приложения.
    private func compareShots() {
        app.buttons["Посмотреть"].firstMatch.tap()
        let choose = app.buttons["Сделать лучшим"]
        XCTAssertTrue(app.staticTexts["Этот кадр останется"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        snap("03-similar-best")
        app.swipeLeft()
        XCTAssertTrue(choose.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        snap("03-similar-other")
        choose.tap()
        XCTAssertTrue(app.staticTexts["Лучший кадр выбрали вы"].waitForExistence(timeout: 5))
        app.buttons["Готово"].tap()
        XCTAssertTrue(app.staticTexts["Лучший кадр выбрали вы"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("03-similar-chosen")
    }

    /// Осталось 9 неразобранных: запись экрана (самая новая), копия фото, сжатое видео и 6 снимков симулятора.
    private func swipeWholeLibrary() {
        if !app.staticTexts["FreeSpace"].exists { back() }
        app.swipeDown()
        button(containing: "Осталось фото и видео: 9").tap()
        XCTAssertTrue(app.buttons["Разобрать подряд"].waitForExistence(timeout: 10))
        snap("12-swipe-hub")
        app.buttons["Разобрать подряд"].tap()

        XCTAssertTrue(app.staticTexts["1 из 9"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Пауза"].waitForExistence(timeout: 15), "Видео должно играть")
        Thread.sleep(forTimeInterval: 1)
        snap("13-swipe-video")
        app.swipeLeft()

        XCTAssertTrue(app.staticTexts["2 из 9"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let card = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        card.doubleTap()
        Thread.sleep(forTimeInterval: 1.5)
        snap("14-swipe-zoom")
        app.swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.staticTexts["2 из 9"].exists, "Увеличенный снимок двигается, а не удаляется")
        card.doubleTap()
        Thread.sleep(forTimeInterval: 1)
        app.pinch(withScale: 2, velocity: 2)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.staticTexts["2 из 9"].exists, "Щипок ничего не решает")
        card.doubleTap()
        Thread.sleep(forTimeInterval: 1)
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["3 из 9"].waitForExistence(timeout: 10))

        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["4 из 9"].waitForExistence(timeout: 10))
        app.buttons["Отменить"].tap()
        XCTAssertTrue(app.staticTexts["3 из 9"].waitForExistence(timeout: 10))

        app.buttons["Закончить"].tap()
        XCTAssertTrue(app.staticTexts["Разобрано 2 из 9"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap("15-swipe-summary")
        app.buttons["Проверить отмеченное"].tap()
        let delete = button(containing: "Удалить 1,")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("16-swipe-review")
        delete.tap()
        confirmSystemDelete()
        XCTAssertTrue(app.staticTexts["Удалено: 1 объект"].waitForExistence(timeout: 30))
        app.buttons["Понятно"].tap()
        XCTAssertTrue(app.staticTexts["Осталось разобрать: 7"].waitForExistence(timeout: 10))
    }

    /// Идёт первым по алфавиту: дальше в медиатеке остаётся уже сжатое видео.
    func testCompress() {
        app.launchArguments = ["-didOnboard", "YES"]
        app.launch()
        app.buttons["Проверить медиатеку"].tap()
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        waitForResults()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'видео: 16.'")).firstMatch.exists)
        for _ in 0..<4 where !button(containing: "Сжать видео").isHittable { app.swipeUp() }
        snap("17-compress-card")
        button(containing: "Сжать видео").tap()
        let video = button(containing: "Освободит около")
        XCTAssertTrue(video.waitForExistence(timeout: 10))
        snap("18-compress-list")
        video.tap()
        let replace = app.buttons["Заменить оригинал"]
        Thread.sleep(forTimeInterval: 0.7)
        snap("19-compress-work")
        if !replace.waitForExistence(timeout: 120) {
            snap("20-compress-failed")
            XCTFail(app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        }
        Thread.sleep(forTimeInterval: 1)
        snap("20-compress-compare")
        app.buttons["Оригинал"].tap()
        Thread.sleep(forTimeInterval: 1)
        snap("21-compress-original")

        // Отказ в окне iOS ничего не меняет.
        replace.tap()
        answerSystem("Don’t Allow")
        XCTAssertTrue(app.staticTexts["Вы отменили замену. Оригинал остался, ничего не изменилось."].waitForExistence(timeout: 15))
        replace.tap()
        confirmSystemDelete()
        XCTAssertTrue(app.staticTexts["Видео сжато"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        snap("22-compress-done")
        app.buttons["Понятно"].tap()
        XCTAssertTrue(app.staticTexts["Сжимать нечего"].waitForExistence(timeout: 10))

        // Новая проверка: видео одно, лишних копий не появилось.
        app.terminate()
        app.launch()
        app.buttons["Проверить медиатеку"].tap()
        waitForResults()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'видео: 16.'")).firstMatch.exists)
    }

    func testFiles() {
        let folder = "/tmp/freespace-ui"
        app.launchEnvironment["UITEST_FOLDER"] = folder
        app.launchArguments = ["-didOnboard", "YES"]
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
        Thread.sleep(forTimeInterval: 8)
        snap("10-file-preview")
        XCTAssertFalse(open.isHittable, "Просмотр должен открыться поверх списка")
        let done = app.buttons["QLOverlayDoneButtonAccessibilityIdentifier"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), app.debugDescription)
        done.tap()

        button(containing: "Корзина: 1,").tap()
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

    private func confirmSystemDelete() { answerSystem("Delete") }

    private func answerSystem(_ answer: String) {
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            for owner in [springboard, app] {
                let confirm = owner.alerts.buttons[answer].firstMatch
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
