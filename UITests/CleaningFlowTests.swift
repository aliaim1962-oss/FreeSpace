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
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.staticTexts["Из чего складывается"].exists)
        snap("02-parts-used")
        button(containing: "Лишнее").tap()
        Thread.sleep(forTimeInterval: 1)
        snap("02-parts-extra")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap("02-sections")
        for _ in 0..<3 { app.swipeDown() }
        Thread.sleep(forTimeInterval: 1)
        shrinkRing()
        openTrash()
        XCTAssertTrue(button(containing: "Удалить 1,").waitForExistence(timeout: 10), "Заранее отмечена только лишняя копия")
        openPhotos()

        // Похожие: решённая группа исчезает.
        button(containing: "Похожие снимки").tap()
        XCTAssertTrue(app.buttons["Оставить лучшее"].waitForExistence(timeout: 10))
        // Первый кадр размыт, но его файл самый тяжёлый.
        XCTAssertTrue(app.staticTexts["Самый резкий"].waitForExistence(timeout: 5))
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
        openTrash()
        XCTAssertTrue(button(containing: "Удалить 3,").waitForExistence(timeout: 10))
        openPhotos()

        // Скриншоты: билет не отмечается.
        app.swipeUp()
        button(containing: "Скриншоты").tap()
        XCTAssertTrue(app.buttons["Подобрать"].waitForExistence(timeout: 10))
        app.buttons["Подобрать"].tap()
        let picked = app.staticTexts["Отмечено 2 ненужных"]
        XCTAssertTrue(picked.waitForExistence(timeout: 90))
        Thread.sleep(forTimeInterval: 1)
        snap("04-screenshots")
        XCTAssertTrue(app.staticTexts["Билет останется"].exists)
        XCTAssertTrue(app.staticTexts["Похожи на важные"].exists)

        // Свайпы: остался один билет, оставляем его.
        app.buttons["Свайпами"].tap()
        XCTAssertTrue(app.staticTexts["1 из 1"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("05-swipe")
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["Всё разобрано"].waitForExistence(timeout: 10))
        app.buttons["Готово"].tap()

        // Удаление.
        openTrash()
        let delete = button(containing: "Удалить 5")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        snap("06-review")
        delete.tap()
        confirmSystemDelete()
        XCTAssertTrue(app.staticTexts["Удалено снимков: 5"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 0.6)
        snap("07-done")
        app.buttons["Понятно"].tap()
        XCTAssertTrue(app.staticTexts["Корзина пуста"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("07-trash-empty")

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
        XCTAssertTrue(app.staticTexts["Лучший выбрали вы"].waitForExistence(timeout: 5))
        app.buttons["Готово"].tap()
        XCTAssertTrue(app.staticTexts["Лучший выбрали вы"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snap("03-similar-chosen")
    }

    /// Осталось 9 неразобранных: запись экрана (самая новая), копия фото, сжатое видео и 6 снимков симулятора.
    private func swipeWholeLibrary() {
        // Кнопка в пустой корзине ведёт сразу к свайпам.
        app.buttons["Разобрать свайпами"].tap()
        XCTAssertTrue(app.staticTexts["Осталось разобрать: 9"].waitForExistence(timeout: 10))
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
        app.buttons["Вернуть"].tap()
        XCTAssertTrue(app.staticTexts["3 из 9"].waitForExistence(timeout: 10))

        app.buttons["Готово"].tap()
        XCTAssertTrue(app.staticTexts["Разобрано 2 из 9"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap("15-swipe-summary")
        app.buttons["Открыть корзину"].tap()
        let delete = button(containing: "Удалить 1,")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("16-swipe-review")
        delete.tap()
        confirmSystemDelete()
        // Удалена запись экрана, поэтому в итоге названы и видео.
        XCTAssertTrue(app.staticTexts["Удалено фото и видео: 1"].waitForExistence(timeout: 30))
        app.buttons["Понятно"].tap()
        openPhotos()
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
        if !replace.waitForExistence(timeout: 1200) {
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

        openTrash()
        let delete = button(containing: "Удалить 1 файл,")
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap("10-trash-files")
        delete.tap()
        app.alerts.buttons["Да, удалить"].tap()
        XCTAssertTrue(app.staticTexts["Удалено: 1 файл"].waitForExistence(timeout: 15))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        XCTAssertEqual(left.filter { $0.hasSuffix(".pdf") }, ["original.pdf"])
        XCTAssertTrue(left.contains("other.txt"))
    }

    private func waitForResults() {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Можно освободить' OR label BEGINSWITH 'Лишнего не нашлось'"))
            .firstMatch.waitForExistence(timeout: 120))
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Кольцо сжимается в панель и возвращается.
    private func shrinkRing() {
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        bottom.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.53)),
                     withVelocity: .slow, thenHoldForDuration: 0.5)
        snap("02-ring-middle")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap("02-ring-small")
        app.swipeDown()
        app.swipeDown()
        Thread.sleep(forTimeInterval: 1)
    }

    private func openTrash() { app.tabBars.buttons["Корзина"].tap() }
    private func openPhotos() { app.tabBars.buttons["Фото"].tap() }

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
