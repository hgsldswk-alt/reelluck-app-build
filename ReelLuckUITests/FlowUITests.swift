import UIKit
import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private func shot(_ name: String) {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

    func testStoreLocales() {
        let locales = [("ja", "ja_JP"), ("zh-Hans", "zh_CN"), ("zh-Hant", "zh_TW"), ("ko", "ko_KR"),
                       ("de", "de_DE"), ("fr", "fr_FR"), ("es", "es_ES"), ("pt-BR", "pt_BR")]
        for (language, locale) in locales {
            let app = XCUIApplication()
            app.launchArguments = ["-reset", "-seed", "4706", "-demoitems", "-unlockall",
                                   "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            let start = app.buttons["home.start"]
            XCTAssertTrue(start.waitForExistence(timeout: 10))
            shot("store-\(language)-01-home")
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
            XCTAssertTrue(app.buttons["line.1"].waitForExistence(timeout: 5))
            sleep(1)
            shot("store-\(language)-02-board")
            app.buttons["line.1"].tap()
            app.buttons["table.collect"].tap()
            if app.buttons["draft.skip"].waitForExistence(timeout: 8) {
                sleep(1)
                shot("store-\(language)-03-draft")
            }
            app.terminate()
        }
    }

    func testGoalCard() {
        for (language, locale) in [("en", "en_US"), ("de", "de_DE"), ("ja", "ja_JP")] {
            let app = XCUIApplication()
            app.launchArguments = ["-reset", "-seed", "4706", "-demoitems", "-unlockall",
                                   "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            XCTAssertTrue(app.buttons["home.start"].waitForExistence(timeout: 10))
            app.buttons["home.start"].tap()
            XCTAssertTrue(app.buttons["spot.go"].waitForExistence(timeout: 5))
            app.buttons["spot.go"].tap()
            let cast = app.buttons["table.cast"]
            XCTAssertTrue(cast.waitForExistence(timeout: 5))
            shot("goal-\(language)-1-banner")
            XCTAssertTrue(app.descendants(matching: .any)["table.goal"].exists)
            sleep(3)
            shot("goal-\(language)-2-start")
            cast.tap()
            XCTAssertTrue(app.buttons["line.1"].waitForExistence(timeout: 5))
            app.buttons["line.1"].tap()
            app.buttons["table.collect"].tap()
            if app.buttons["draft.skip"].waitForExistence(timeout: 8) { app.buttons["draft.skip"].tap() }
            XCTAssertTrue(app.descendants(matching: .any)["table.goal"].waitForExistence(timeout: 5))
            sleep(1)
            shot("goal-\(language)-3-after")
            app.terminate()
        }
    }

    func testModes() {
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
        sleep(1)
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
        XCTAssertTrue(app.buttons["line.1"].waitForExistence(timeout: 5))
        sleep(1)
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

    private func allowPaste() {
        let button = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    func testViralFlows() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-seed", "4706", "-unlockall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
        UIPasteboard.general.string = "ReelLuck 120 pts — code 40000B. Can you beat me? #ReelLuck\nhttps://apps.apple.com/app/id6850933555"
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
        XCTAssertTrue(app.buttons["line.1"].waitForExistence(timeout: 5))
        sleep(1)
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

    func testReviewDemo() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset", "-seed", "4706", "-demoitems", "-unlockall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let start = app.buttons["home.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        shot("store-en-01-home")
        app.buttons["home.tackle"].tap()
        XCTAssertTrue(app.buttons["tackle.close"].waitForExistence(timeout: 5))
        sleep(1)
        shot("store-en-06-tackle")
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
        for cast in 0..<5 {
            let castButton = app.buttons["table.cast"]
            guard castButton.waitForExistence(timeout: 5) else { break }
            castButton.tap()
            let line = app.buttons["line.1"]
            XCTAssertTrue(line.waitForExistence(timeout: 5))
            if cast == 1 && app.buttons["rod.reroll"].exists && app.buttons["rod.reroll"].isEnabled {
                app.buttons["rod.reroll"].tap()
                sleep(1)
                shot("flow-rod-target")
                app.descendants(matching: .any).matching(identifier: "cell.4").firstMatch.tap()
                sleep(1)
                shot("flow-rod-used")
            }
            line.tap()
            if cast == 0 { sleep(1); shot("store-en-02-board") }
            app.buttons["table.collect"].tap()
            if cast == 0 {
                usleep(700_000)
                shot("store-en-02b-catch")
            }
            let skip = app.buttons["draft.skip"]
            XCTAssertTrue(skip.waitForExistence(timeout: 5), "every cast offers a free piece")
            if cast == 0 {
                sleep(1)
                shot("store-en-03-draft")
                app.buttons["item.redraft"].tap()
                sleep(1)
                shot("flow-redraw")
                app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'draft.card.'")).firstMatch.tap()
            } else {
                skip.tap()
            }
            sleep(1)
        }
        let finish = app.buttons["table.finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        shot("store-en-04-orders")
        finish.tap()
        let charm = app.buttons["charm.skip"]
        if charm.waitForExistence(timeout: 8) {
            sleep(1)
            shot("store-en-08-charm")
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'charm.card.'")).firstMatch.tap()
        }
        let shop = app.buttons["shop.close"]
        let result = app.staticTexts["result.title"]
        XCTAssertTrue(shop.waitForExistence(timeout: 8) || result.exists, "a tide should end in the shop or a result")
        sleep(2)
        shot(shop.exists ? "store-en-05-shop" : "store-en-05-result")
        if shop.exists {
            app.swipeUp()
            sleep(1)
            shot("flow-shop-pond")
            app.buttons["shop.close"].tap()
            sleep(1)
            shot("flow-tide2")
        }
    }
}
