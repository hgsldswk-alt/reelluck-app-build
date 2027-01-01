import UIKit
import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    @MainActor private func shot(_ name: String) {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor @discardableResult
    private func waitForCatch(_ app: XCUIApplication) -> XCUIElement {
        let net = app.buttons["line.1"]
        XCTAssertTrue(net.waitForExistence(timeout: 10), "the fish should have settled")
        XCTAssertFalse(app.descendants(matching: .any)["pond.approach"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["table.pond"].exists)
        return net
    }

    @MainActor private func checkGoal(_ app: XCUIApplication, casts: Int, progress: String, gap: Int) {
        for (id, text) in [("table.tide", "1/5"), ("table.casts", "\(casts)"),
                           ("goal.points", progress), ("goal.gap", "\(gap)")] {
            let part = app.staticTexts[id]
            XCTAssertTrue(part.waitForExistence(timeout: 5), id)
            XCTAssertTrue(part.label.contains(text), "\(id): \(part.label)")
            XCTAssertTrue(app.frame.contains(part.frame), "Goal field is off screen: \(id)")
        }
    }

    @MainActor private func checkFirstDraft(_ app: XCUIApplication) {
        let preview = app.descendants(matching: .any)["draft.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertFalse(preview.label.isEmpty, "the next-refresh candidate names must be exposed before capture")
        XCTAssertTrue(app.frame.contains(preview.frame), "the next-refresh preview must be visible in the capture")
        for id in ["item.redraft", "draft.skip"] {
            let action = app.buttons[id]
            XCTAssertTrue(action.exists && action.isHittable && app.frame.contains(action.frame), id)
        }
    }

    @MainActor private func checkShopScroll(_ app: XCUIApplication, _ language: String) {
        let list = app.scrollViews["tackle.packs"], gold = app.buttons["tackle.buy.goldrod"]
        let odds = app.staticTexts["tackle.refreshOdds"]
        XCTAssertTrue(list.waitForExistence(timeout: 5) && odds.waitForExistence(timeout: 5), language)
        XCTAssertTrue(list.frame.contains(odds.frame) && odds.label.contains("3/24") && odds.label.contains("3/29"), language)
        for _ in 0..<4 {
            if gold.exists && gold.isHittable && list.frame.contains(gold.frame) { break }
            list.swipeUp()
        }
        XCTAssertTrue(gold.exists && gold.isHittable && list.frame.contains(gold.frame), language)
        XCTAssertTrue(gold.isEnabled && gold.label == "$2.99", "Demo must ignore saved ownership: \(language), \(gold.label)")
        let labels = ["en": ("Golden Rod", "Restore purchases"), "ja": ("黄金の竿", "購入を復元"),
                      "zh-Hans": ("黄金鱼竿", "恢复购买"), "zh-Hant": ("黃金魚竿", "回復購買"),
                      "ko": ("황금 낚싯대", "구매 복원"), "de": ("Goldene Rute", "Käufe wiederherstellen"),
                      "fr": ("Canne d'or", "Restaurer les achats"), "es": ("Caña dorada", "Restaurar compras"),
                      "pt-BR": ("Vara dourada", "Restaurar compras")]
        guard let (title, restoreLabel) = labels[language] else { return XCTFail("No shop labels for \(language)") }
        let name = app.staticTexts[title], restore = app.buttons["tackle.restore"]
        XCTAssertTrue(name.exists && !name.frame.isEmpty && list.frame.contains(name.frame), language)
        XCTAssertTrue(restore.isHittable, language)
        XCTAssertEqual(restore.label, restoreLabel, language)
        shot("flow-tackle-bottom-\(language)")
    }

    @MainActor func testStoreLocales() {
        let locales = [("ja", "ja_JP"), ("zh-Hans", "zh_CN"), ("zh-Hant", "zh_TW"), ("ko", "ko_KR"),
                       ("de", "de_DE"), ("fr", "fr_FR"), ("es", "es_ES"), ("pt-BR", "pt_BR")]
        for (language, locale) in locales {
            let app = XCUIApplication()
            app.launchArguments = ["-reset", "-seed", "4706", "-meta.lastSpot", "0", "-meta.lastDifficulty", "0",
                                   "-demoitems", "-item.goldRod", "YES", "-unlockall", "-pondCalm", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            let start = app.buttons["home.start"]
            XCTAssertTrue(start.waitForExistence(timeout: 10))
            shot("store-\(language)-01-home")
            app.buttons["home.tackle"].tap()
            checkShopScroll(app, language)
            app.buttons["tackle.close"].tap()
            XCTAssertTrue(start.waitForExistence(timeout: 5))
            app.buttons["home.challenges"].tap()
            XCTAssertTrue(app.buttons["challenge.close"].waitForExistence(timeout: 5))
            sleep(1)
            shot("store-\(language)-09-challenges")
            app.buttons["challenge.close"].tap()
            XCTAssertTrue(start.waitForExistence(timeout: 5))
            start.tap()
            XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
            sleep(1)
            shot("store-\(language)-07-waters")
            app.buttons["spot.go"].tap()
            let cast = app.buttons["table.cast"]
            XCTAssertTrue(cast.waitForExistence(timeout: 5))
            app.buttons["table.sonar"].tap()
            XCTAssertTrue(app.buttons["sonar.close"].waitForExistence(timeout: 5))
            sleep(1)
            shot("store-\(language)-11-sonar")
            app.buttons["sonar.close"].tap()
            XCTAssertTrue(cast.waitForExistence(timeout: 5))
            cast.tap()
            let net = waitForCatch(app)
            checkGoal(app, casts: 3, progress: "0/39", gap: 39)
            shot("store-\(language)-02-board")
            let scroll = app.scrollViews["table.scroll"]
            let window = app.windows.firstMatch.frame
            let viewport = scroll.exists ? scroll.frame.intersection(window) : CGRect.zero
            for index in 0..<8 {
                let id = "line.\(index)"
                let button = app.buttons[id]
                let frame = button.exists ? button.frame : CGRect.zero
                XCTAssertTrue(!frame.isEmpty && frame.width >= 44 && frame.height >= 44 &&
                              viewport.contains(frame) && button.isEnabled && button.isHittable,
                              "\(language) \(id): frame=\(frame), viewport=\(viewport), window=\(window)")
            }
            net.tap()
            app.buttons["table.collect"].tap()
            XCTAssertTrue(app.buttons["draft.skip"].waitForExistence(timeout: 8))
            checkFirstDraft(app)
            shot("store-\(language)-03-draft")
            app.terminate()
        }
    }

    @MainActor func testGoalCard() {
        for (language, locale) in [("en", "en_US"), ("de", "de_DE"), ("ja", "ja_JP"), ("zh-Hans", "zh_CN")] {
            let app = XCUIApplication()
            app.launchArguments = ["-reset", "-seed", "15", "-meta.lastSpot", "0", "-meta.lastDifficulty", "0",
                                   "-demoitems", "-unlockall", "-pondCalm", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            XCTAssertTrue(app.buttons["home.start"].waitForExistence(timeout: 10))
            app.buttons["home.start"].tap()
            XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
            app.buttons["spot.go"].tap()
            let cast = app.buttons["table.cast"]
            XCTAssertTrue(cast.waitForExistence(timeout: 5))
            checkGoal(app, casts: 4, progress: "0/29", gap: 29)
            XCTAssertTrue(app.staticTexts["goal.missing"].label.contains("1"))
            shot("goal-\(language)-1-start")
            cast.tap()
            let net = waitForCatch(app)
            checkGoal(app, casts: 3, progress: "0/29", gap: 29)
            shot("goal-\(language)-2-pond")
            net.tap()
            app.buttons["table.collect"].tap()
            XCTAssertTrue(app.buttons["draft.skip"].waitForExistence(timeout: 8))
            app.buttons["draft.skip"].tap()
            XCTAssertTrue(app.buttons["table.finish"].waitForExistence(timeout: 5))
            checkGoal(app, casts: 3, progress: "8/29", gap: 21)
            if language == "zh-Hans" { XCTAssertEqual(app.staticTexts["goal.gap"].label, "可选订单：21分") }
            if language == "en" { XCTAssertEqual(app.staticTexts["goal.gap"].label, "Optional: 21 pts") }
            XCTAssertFalse(app.staticTexts["tutorial.hint"].exists)
            XCTAssertTrue(app.staticTexts["goal.ready"].exists)
            XCTAssertTrue(app.staticTexts["goal.orders"].label.contains("1/1"))
            shot("goal-\(language)-3-after")
            app.terminate()
        }
    }

    @MainActor func testReducedMotionAndResume() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-seed", "4706", "-meta.lastSpot", "0", "-meta.lastDifficulty", "0", "-unlockall", "-pondCalm", "-demoitems",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["home.start"].waitForExistence(timeout: 10))
        app.buttons["home.start"].tap()
        XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
        app.buttons["spot.go"].tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5))
        app.buttons["table.cast"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["pond.approach"].exists)
        XCTAssertTrue(app.buttons["line.1"].exists)
        checkGoal(app, casts: 3, progress: "0/39", gap: 39)
        shot("flow-pond-calm")
        app.terminate()
        app.launchArguments = ["-pondCalm", "-demoitems", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let net = waitForCatch(app)
        checkGoal(app, casts: 3, progress: "0/39", gap: 39)
        net.tap()
        app.buttons["table.collect"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["catch.receipt"].exists)
        XCTAssertTrue(app.buttons["draft.skip"].waitForExistence(timeout: 5))
        app.buttons["draft.skip"].tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["table.basketCount"].label, "3")
    }

    @MainActor func testModes() {
        let app = XCUIApplication()
        let english = ["-reset", "-demoitems", "-unlockall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments = english + ["-demowin"]
        app.launch()
        XCTAssertTrue(app.buttons["result.endless"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "result.best").firstMatch.exists)
        sleep(1)
        shot("flow-result-win")
        app.buttons["result.endless"].tap()
        let charm = app.buttons["charm.skip"]
        if charm.waitForExistence(timeout: 5) { charm.tap() }
        XCTAssertTrue(app.buttons["shop.close"].waitForExistence(timeout: 5))
        sleep(1)
        shot("flow-endless-shop")
        app.buttons["shop.close"].tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["goal.boss"].waitForExistence(timeout: 5))
        shot("flow-endless-tide")
        app.terminate()

        app.launchArguments = english
        app.launch()
        XCTAssertTrue(app.buttons["home.challenges"].waitForExistence(timeout: 10))
        app.buttons["home.challenges"].tap()
        XCTAssertTrue(app.buttons["challenge.close"].waitForExistence(timeout: 5))
        app.buttons["mine.new"].tap()
        let name = app.textFields["mine.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Friday night\n")
        app.buttons["mine.create"].tap()
        XCTAssertTrue(app.buttons["mine.play"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        shot("store-en-09-challenges")
        app.buttons["mine.delete"].firstMatch.tap()
        app.buttons["challenge.0"].tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5))
        app.buttons["table.cast"].tap()
        waitForCatch(app)
        shot("flow-challenge-board")
        app.terminate()

        app.launchArguments = english + ["-meta.wins.0", "1"]
        app.launch()
        XCTAssertTrue(app.buttons["home.trophies"].waitForExistence(timeout: 10))
        app.buttons["home.trophies"].tap()
        XCTAssertTrue(app.buttons["trophy.close"].waitForExistence(timeout: 5))
        sleep(1)
        shot("store-en-10-trophies")
        app.buttons["trophy.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["milestone.share"].waitForExistence(timeout: 5))
        sleep(1)
        shot("flow-milestone")
        app.buttons["milestone.close"].tap()
        app.buttons["trophy.close"].tap()
        app.buttons["home.book"].tap()
        XCTAssertTrue(app.buttons["book.mine"].waitForExistence(timeout: 5))
        app.buttons["book.mine"].tap()
        XCTAssertTrue(app.buttons["art.new"].waitForExistence(timeout: 5))
        app.buttons["art.new"].tap()
        XCTAssertTrue(app.buttons["art.template"].waitForExistence(timeout: 5))
        app.buttons["art.template"].tap()
        sleep(1)
        shot("store-en-12-myfish")
        app.buttons["art.save"].tap()
        XCTAssertTrue(app.buttons["art.row"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        shot("flow-myfish-list")
        app.buttons["art.delete"].firstMatch.tap()
    }

    @MainActor private func allowPaste() {
        let button = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    @MainActor func testViralFlows() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-seed", "4706", "-meta.lastSpot", "0", "-meta.lastDifficulty", "0", "-unlockall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments.append("-demoitems")
        let start = app.buttons["home.start"]
        func home() {
            app.terminate()
            app.launch()
            XCTAssertTrue(start.waitForExistence(timeout: 10))
        }
        func challenges() {
            app.buttons["home.challenges"].tap()
            XCTAssertTrue(app.buttons["mine.new"].waitForExistence(timeout: 5))
        }
        home()
        challenges()
        app.buttons["mine.new"].tap()
        let name = app.textFields["mine.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Dock race\n")
        app.buttons["mine.create"].tap()
        let mine = app.buttons["mine.play"].firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        mine.tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5), "an own challenge can be played")
        shot("viral-1-own-run")
        home()
        challenges()
        XCTAssertTrue(mine.waitForExistence(timeout: 5), "an own challenge survives a relaunch")
        XCTAssertTrue(mine.label.contains("Dock race"), mine.label)
        shot("viral-2-kept")
        app.buttons["mine.delete"].firstMatch.tap()
        home()
        challenges()
        XCTAssertFalse(mine.exists, "a deleted challenge stays deleted")
        app.buttons["challenge.close"].tap()

        XCTAssertTrue(start.waitForExistence(timeout: 5))
        let field = app.textFields["home.code"]
        field.tap()
        field.typeText("ZZZZZZ\n")
        app.buttons.matching(NSPredicate(format: "label ==[c] 'Play code'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'No valid code'")).firstMatch
            .waitForExistence(timeout: 5), "a bad code is refused")
        XCTAssertFalse(app.buttons["table.cast"].exists)
        shot("viral-3-bad-code")

        home()
        UIPasteboard.general.string = "PondQuest 120 pts — code 40000B. Can you beat me? #PondQuest\nhttps://apps.apple.com/app/id6850933555"
        app.buttons["home.paste"].tap()
        allowPaste()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 8), "a pasted message starts the friend's run")
        shot("viral-4-pasted-run")
        home()
        challenges()
        XCTAssertTrue(mine.waitForExistence(timeout: 5), "the friend's code is kept for replay")
        app.buttons["mine.delete"].firstMatch.tap()
        app.buttons["challenge.close"].tap()

        XCTAssertTrue(start.waitForExistence(timeout: 5))
        app.buttons["home.book"].tap()
        XCTAssertTrue(app.buttons["book.mine"].waitForExistence(timeout: 5))
        app.buttons["book.mine"].tap()
        XCTAssertTrue(app.buttons["art.new"].waitForExistence(timeout: 5))
        app.buttons["art.new"].tap()
        let canvas = app.descendants(matching: .any).matching(identifier: "art.canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["art.save"].isEnabled, "an empty canvas cannot be saved")
        for row in [0.3, 0.45, 0.6, 0.75] {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: row))
                .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: row)))
        }
        XCTAssertTrue(app.buttons["art.save"].isEnabled)
        shot("viral-5-painted")
        app.buttons["art.save"].tap()
        XCTAssertTrue(app.buttons["art.row"].firstMatch.waitForExistence(timeout: 5))
        shot("viral-6-saved")
        app.buttons["art.close"].tap()
        app.buttons["book.close"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
        app.buttons["spot.go"].tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 5))
        app.buttons["table.cast"].tap()
        waitForCatch(app)
        shot("viral-7-board-with-my-fish")

        home()
        let painting = Data("minnow|Goldie|\(String(repeating: "5", count: 256))".utf8).base64EncodedString()
        UIPasteboard.general.string = "look!\nRLFISH:\(painting)"
        app.buttons["home.paste"].tap()
        allowPaste()
        let imported = app.descendants(matching: .any).matching(identifier: "home.imported").firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 8), "a friend's painting is imported")
        XCTAssertTrue(imported.label.contains("Goldie"), imported.label)
        shot("viral-8-imported")
        app.buttons["home.book"].tap()
        XCTAssertTrue(app.buttons["book.mine"].waitForExistence(timeout: 5))
        app.buttons["book.mine"].tap()
        XCTAssertTrue(app.buttons["art.row"].firstMatch.waitForExistence(timeout: 5))
        while app.buttons["art.delete"].firstMatch.exists { app.buttons["art.delete"].firstMatch.tap() }
    }

    @MainActor func testReviewDemo() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-seed", "4706", "-meta.lastSpot", "0", "-meta.lastDifficulty", "0", "-demoitems", "-unlockall", "-pondMotion",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let start = app.buttons["home.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        shot("store-en-01-home")
        app.buttons["home.tackle"].tap()
        XCTAssertTrue(app.buttons["tackle.close"].waitForExistence(timeout: 5))
        let odds = app.staticTexts["tackle.refreshOdds"]
        XCTAssertTrue(odds.waitForExistence(timeout: 5))
        XCTAssertTrue(odds.label.contains("3/24") && odds.label.contains("3/29"))
        XCTAssertTrue(app.frame.contains(odds.frame))
        sleep(1)
        let visibleShop = app.scrollViews["tackle.packs"].frame.intersection(app.frame)
        let expectedPacks = [
            ("casts5", "Extra Casts ×5", "One more cast when a tide runs out."),
            ("redraw10", "Refreshes ×10", "Random refresh. Choices may repeat."),
            ("purse5", "Coin Purses ×5", "+10 coins at the bait shop."),
            ("revive3", "Revives ×3", "Retry once per tide. Fish return to the pond."),
            ("captain", "Captain's Chest", "20 casts, 40 refreshes, 20 purses, 12 revives."),
            ("goldrod", "Golden Rod", "Permanent: gold cast button. One free refresh per tide with choices.")
        ]
        XCTAssertTrue(visibleShop.contains(odds.frame))
        for (sku, title, detail) in expectedPacks {
            let buy = app.buttons["tackle.buy.\(sku)"]
            XCTAssertTrue(buy.exists && buy.isHittable && visibleShop.contains(buy.frame), sku)
            for label in [title, detail] {
                let text = app.staticTexts[label]
                XCTAssertTrue(text.exists && !text.frame.isEmpty && visibleShop.contains(text.frame), label)
            }
        }
        shot("store-en-06-tackle")
        checkShopScroll(app, "en")
        app.buttons["tackle.close"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        app.buttons["home.book"].tap()
        XCTAssertTrue(app.buttons["book.close"].waitForExistence(timeout: 5))
        shot("flow-fish-book")
        app.buttons["book.page.4"].tap()
        sleep(1)
        shot("flow-book-charms")
        app.buttons["book.close"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
        app.buttons["spot.0"].tap()
        sleep(1)
        shot("store-en-07-waters")
        app.buttons["spot.go"].tap()
        XCTAssertTrue(app.buttons["table.sonar"].waitForExistence(timeout: 5))
        app.buttons["table.sonar"].tap()
        XCTAssertTrue(app.buttons["sonar.close"].waitForExistence(timeout: 5))
        sleep(1)
        shot("store-en-11-sonar")
        app.buttons["sonar.close"].tap()
        for cast in 0..<4 {
            let castButton = app.buttons["table.cast"]
            XCTAssertTrue(castButton.waitForExistence(timeout: 8))
            castButton.tap()
            if cast == 0 {
                usleep(750_000)
                shot("flow-pond-leap")
            }
            let line = waitForCatch(app)
            if cast == 0 { checkGoal(app, casts: 3, progress: "0/39", gap: 39) }
            if cast == 1 {
                XCTAssertTrue(app.buttons["rod.reroll"].isEnabled)
                app.buttons["rod.reroll"].tap()
                sleep(1)
                shot("flow-rod-target")
                app.descendants(matching: .any).matching(identifier: "cell.4").firstMatch.tap()
                waitForCatch(app)
                shot("flow-rod-used")
            }
            line.tap()
            XCTAssertTrue(app.buttons["table.collect"].isEnabled)
            if cast == 0 { shot("store-en-02-board") }
            app.buttons["table.collect"].tap()
            if cast == 0 {
                usleep(220_000)
                shot("store-en-02b-catch")
            }
            let skip = app.buttons["draft.skip"]
            XCTAssertTrue(skip.waitForExistence(timeout: 5), "every cast offers a free piece")
            if cast == 0 {
                sleep(1)
                checkFirstDraft(app)
                let preview = app.descendants(matching: .any)["draft.preview"]
                let expected = [("sturgeon", "Young Sturgeon"), ("tilapia", "Tilapia"), ("arrow", "Arrow Float")]
                for (_, name) in expected {
                    XCTAssertTrue(preview.label.contains(name), "Missing \(name) in \(preview.label)")
                }
                let refresh = app.buttons["item.redraft"]
                XCTAssertEqual(refresh.label, "REFRESH ×3")
                shot("store-en-03-draft")
                refresh.tap()
                for (key, _) in expected {
                    let card = app.buttons["draft.card.\(key)"]
                    XCTAssertTrue(card.waitForExistence(timeout: 5) && card.isHittable && app.frame.contains(card.frame), key)
                }
                sleep(1)
                XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'draft.card.'")).count, expected.count)
                XCTAssertEqual(refresh.label, "REFRESH ×2", "One demo refresh must spend exactly one item")
                shot("flow-redraw")
                app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'draft.card.'")).firstMatch.tap()
            } else {
                skip.tap()
            }
            sleep(1)
        }
        let finish = app.buttons["table.finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        checkGoal(app, casts: 0, progress: "15/39", gap: 24)
        XCTAssertTrue(app.staticTexts["goal.ready"].exists)
        shot("store-en-04-orders")
        finish.tap()
        let charm = app.buttons["charm.skip"]
        XCTAssertTrue(charm.waitForExistence(timeout: 8), "the store set needs a charm choice")
        sleep(1)
        shot("store-en-08-charm")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'charm.card.'")).firstMatch.tap()
        let shop = app.buttons["shop.close"]
        XCTAssertTrue(shop.waitForExistence(timeout: 8), "the fixed path must reach the store screenshot")
        shot("store-en-05-shop")
        app.swipeUp()
        sleep(1)
        shot("flow-shop-pond")
        shop.tap()
        XCTAssertTrue(app.buttons["table.cast"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["table.tide"].label.contains("2/5"))
        shot("flow-tide2")
    }
}
