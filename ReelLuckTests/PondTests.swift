import Combine
import SwiftUI
import XCTest
import ReelLuckEngine
@testable import ReelLuck

final class PondTests: XCTestCase {
    func testSwimBreachArcAndDampedLanding() throws {
        let reveal = PondReveal()
        XCTAssertEqual(reveal.cells.sorted(), Array(0..<9))
        XCTAssertEqual(reveal.cells.first, 4)
        let first = try XCTUnwrap(reveal.cells.first)
        let start = reveal.flight
        let shadow = try XCTUnwrap(reveal.frame(cell: first, elapsed: start + 0.2))
        XCTAssertGreaterThan(shadow.shadow, 0)
        XCTAssertFalse(shadow.emerged)
        XCTAssertGreaterThan(shadow.ripple, 0)
        XCTAssertGreaterThan(shadow.approachX, SurfacingFrame(age: 0.4).approachX)
        let launch = start + PondReveal.swim
        let flight = PondReveal.airborne
        let rise = try XCTUnwrap(reveal.frame(cell: first, elapsed: launch + 0.06))
        let apex = try XCTUnwrap(reveal.frame(cell: first, elapsed: launch + flight / 2))
        let fall = try XCTUnwrap(reveal.frame(cell: first, elapsed: launch + flight - 0.04))
        XCTAssertTrue(rise.emerged && !rise.landed && rise.spray > 0 && rise.spray < 1)
        XCTAssertLessThan(apex.y, min(rise.y, fall.y))
        XCTAssertLessThan(fall.x, rise.x)
        let contact = launch + flight
        let compress = try XCTUnwrap(reveal.frame(cell: first, elapsed: contact + 0.04))
        let hop = try XCTUnwrap(reveal.frame(cell: first, elapsed: contact + 0.13))
        XCTAssertTrue(compress.landed)
        XCTAssertLessThan(compress.stretch, 0)
        XCTAssertGreaterThan(compress.y, 0)
        XCTAssertLessThan(hop.y, 0)
        XCTAssertLessThan(abs(hop.y), compress.y)
        for (rank, cell) in reveal.cells.enumerated() {
            let t = launch + Double(rank) * PondReveal.interval
            XCTAssertEqual(reveal.frame(cell: cell, elapsed: t - 0.01)?.emerged, false)
            XCTAssertEqual(reveal.frame(cell: cell, elapsed: t + 0.01)?.emerged, true)
            let last = try XCTUnwrap(reveal.frame(cell: cell, elapsed: reveal.duration))
            XCTAssertTrue(last.finished)
            XCTAssertEqual(last.x, 0, accuracy: 0.0001)
            XCTAssertEqual(last.y, 0, accuracy: 0.0001)
            XCTAssertEqual(last.tilt, 0, accuracy: 0.0001)
        }
    }

    func testHeldAndSinglePositionsDoNotReplayTheirNeighbours() {
        let held = PondReveal(keeping: 4)
        XCTAssertEqual(held.cells.count, 8)
        XCTAssertNil(held.frame(cell: 4, elapsed: 0.1))
        let replacement = PondReveal(only: 7)
        XCTAssertEqual(replacement.cells, [7])
        XCTAssertEqual(replacement.flight, 0)
        XCTAssertNil(replacement.frame(cell: 2, elapsed: 0.3))
    }

    func testOrderTargetIsIndependentOfScoreAndNeverChangesTheGame() throws {
        var game = try Game(seed: 15, version: Rules.latestVersion)
        let initial = TideGoal(game: game)
        XCTAssertEqual(initial.remainingCasts, 4)
        XCTAssertEqual(initial.ordersLeft, 1)
        XCTAssertEqual(initial.pointsLeft, 29)
        XCTAssertFalse(initial.met)
        try game.apply(.draw)
        try game.apply(.collect(line: 1))
        XCTAssertEqual(game.state.phase, .draft)
        let before = game
        let goal = TideGoal(game: game)
        XCTAssertEqual(game, before)
        XCTAssertTrue(goal.met)
        XCTAssertEqual(goal.ordersLeft, 0)
        XCTAssertEqual(goal.basePoints, 8)
        XCTAssertEqual(goal.pointsLeft, 21)
        XCTAssertEqual(goal.remainingCasts, 3)
        try game.apply(.pick(nil))
        XCTAssertEqual(TideGoal(game: game).basePoints, goal.basePoints)
        try game.apply(.finish(AutoPlan.best(for: game)))
        XCTAssertEqual(game.state.passed, 1)
    }

    @MainActor func testAnimatedAndCalmCastsMatchTheEngineAndRestoreExactlyOnce() throws {
        for calm in [false, true] {
            let key = UUID().uuidString
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(key)
            let store = try XCTUnwrap(UserDefaults(suiteName: key))
            defer {
                try? FileManager.default.removeItem(at: folder)
                store.removePersistentDomain(forName: key)
            }
            let meta = Meta(store: store)
            var reference = try Game(seed: 4706, version: Rules.latestVersion)
            let model = GameModel(directory: folder, reduceMotion: calm, meta: meta)
            model.newRun(spot: 0, difficulty: 0, seed: 4706)
            model.cast()
            try reference.apply(.draw)
            XCTAssertEqual(model.game, reference)
            XCTAssertEqual(model.reveal == nil, calm)
            let restored = GameModel(directory: folder, reduceMotion: calm, meta: meta)
            XCTAssertEqual(restored.game, reference)
            XCTAssertFalse(restored.busy, "a restored board is already settled")
            if !calm {
                model.cast()
                model.select(line: 1)
                model.tapRod(.reroll)
                model.finish()
                XCTAssertNil(model.selectedLine)
                XCTAssertNil(model.rodMode)
                XCTAssertEqual(model.game, reference)
                model.skipPlayback()
            }
            model.select(line: 1)
            let parked = folder.appendingPathExtension("parked")
            try FileManager.default.moveItem(at: folder, to: parked)
            defer { try? FileManager.default.removeItem(at: parked) }
            model.collectSelected()
            model.skipPlayback()
            XCTAssertFalse(model.busy)
            XCTAssertEqual(model.selectedLine, 1)
            XCTAssertEqual(model.game, reference)
            XCTAssertTrue(meta.caught.isEmpty && meta.sizes.isEmpty)
            try FileManager.default.moveItem(at: parked, to: folder)
            XCTAssertEqual(GameModel(directory: folder, reduceMotion: calm, meta: meta).game, reference)
            model.collectSelected()
            if !calm {
                XCTAssertNotNil(model.celebration)
                model.collectSelected()
                let inFlight = GameModel(directory: folder, reduceMotion: false, meta: meta)
                XCTAssertEqual(inFlight.game, reference, "A flight alone must not settle the catch")
                XCTAssertFalse(inFlight.busy)
                XCTAssertTrue(meta.caught.isEmpty)
                model.setReduceMotion(true)
            }
            model.skipPlayback()
            try reference.apply(.collect(line: 1))
            XCTAssertFalse(model.busy)
            XCTAssertNil(model.selectedLine)
            XCTAssertEqual(model.game, reference)
            XCTAssertEqual(meta.bestCast, 8)
            XCTAssertEqual(meta.caught, Set(["tench", "perch"]))
            try FileManager.default.moveItem(at: folder, to: parked)
            model.pick(nil)
            XCTAssertEqual(model.moveError, loc("Could not save this move. Try again."))
            XCTAssertEqual(model.game, reference)
            try FileManager.default.moveItem(at: parked, to: folder)
            model.pick(nil)
            try reference.apply(.pick(nil))
            XCTAssertNil(model.moveError)
            XCTAssertEqual(model.game, reference)
            model.cast()
            try reference.apply(.draw)
            XCTAssertNil(model.reveal)
            XCTAssertEqual(model.game, reference, "presentation must not advance the next board stream")
            let data = try Data(contentsOf: folder.appendingPathComponent("run.json"))
            XCTAssertEqual(try Game(restoring: data), reference)
        }
    }

    @MainActor func testSpotRodAndMotionChangePreserveOtherPositions() throws {
        let key = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let store = try XCTUnwrap(UserDefaults(suiteName: key))
        defer {
            try? FileManager.default.removeItem(at: folder)
            store.removePersistentDomain(forName: key)
        }
        let model = GameModel(directory: folder, reduceMotion: false, meta: Meta(store: store))
        model.newRun(spot: 0, difficulty: 0, seed: 4706)
        model.cast()
        model.setReduceMotion(true)
        XCTAssertFalse(model.busy)
        model.setReduceMotion(false)
        var reference = try XCTUnwrap(model.game)
        model.tapRod(.reroll)
        model.tapCell(4)
        try reference.apply(.reroll(4))
        XCTAssertEqual(model.reveal?.cells, [4])
        model.setReduceMotion(true)
        XCTAssertFalse(model.busy)
        XCTAssertEqual(model.game, reference)
    }

    @MainActor func testGoldenRodMarkerSurvivesResumeButNotSameCodeRestart() throws {
        let key = UUID().uuidString, folder = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let prefs = try XCTUnwrap(UserDefaults(suiteName: key)), meta = Meta(store: prefs)
        defer { try? FileManager.default.removeItem(at: folder); prefs.removePersistentDomain(forName: key) }
        let game = GameModel(directory: folder, reduceMotion: true, meta: meta)
        game.newRun(spot: 0, difficulty: 0, seed: 4706)
        game.cast()
        let saved = folder.appendingPathComponent("run.json")
        try XCTUnwrap(game.game).snapshot().write(to: saved, options: .atomic)
        prefs.set(game.challengeText + ".1", forKey: "item.freeRedraw")
        let resumed = GameModel(directory: folder, reduceMotion: true, meta: meta)
        XCTAssertEqual(resumed.goldRodUsedTide, 1)
        XCTAssertEqual(meta.freeRedrawTide, resumed.challengeText + ".1")
        let parked = folder.appendingPathExtension("parked")
        try FileManager.default.moveItem(at: folder, to: parked)
        defer { try? FileManager.default.removeItem(at: parked) }
        XCTAssertFalse(resumed.newRun(code: game.challengeText))
        XCTAssertTrue(resumed.startFailed)
        resumed.dailyRun()
        XCTAssertNil(meta.dailyCode)
        XCTAssertEqual(resumed.game, game.game)
        XCTAssertEqual(meta.freeRedrawTide, game.challengeText + ".1")
        try FileManager.default.moveItem(at: parked, to: folder)
        XCTAssertEqual(GameModel(directory: folder, reduceMotion: true, meta: meta).game, game.game)
        XCTAssertTrue(resumed.newRun(code: game.challengeText))
        XCTAssertFalse(resumed.startFailed)
        XCTAssertEqual(resumed.state?.phase, .ready)
        XCTAssertNil(prefs.string(forKey: "item.freeRedraw"))
        prefs.set(game.challengeText + ".1", forKey: "item.freeRedraw")
        XCTAssertEqual(GameModel(directory: folder, reduceMotion: true, meta: meta).goldRodUsedTide, 0,
                       "New-run data wins over a stale preference even for the same code")
    }

    @MainActor func testRunSnapshotKeepsTheRodMarkerAcrossSkipAndRelaunch() throws {
        let key = UUID().uuidString, folder = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let prefs = try XCTUnwrap(UserDefaults(suiteName: key)), meta = Meta(store: prefs)
        defer { try? FileManager.default.removeItem(at: folder); prefs.removePersistentDomain(forName: key) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var game = try Game(code: ChallengeCode("804K24"))
        try game.apply(.draw)
        try game.apply(.collect(line: 1))
        try game.apply(.redraft)
        let url = folder.appendingPathComponent("run.json")
        for marker in [1, 0] {
            let data = try JSONEncoder().encode(RunSnapshot(state: game.state, usedTide: marker))
            try data.write(to: url, options: .atomic)
            XCTAssertEqual(try Game(restoring: data), game)
            let resumed = GameModel(directory: folder, reduceMotion: true, meta: meta)
            XCTAssertEqual(resumed.goldRodUsedTide, marker)
            resumed.pick(nil)
            XCTAssertNil(resumed.moveError)
            let reopened = GameModel(directory: folder, reduceMotion: true, meta: meta)
            XCTAssertEqual(reopened.goldRodUsedTide, marker)
            XCTAssertEqual(reopened.game, resumed.game)
        }
    }

    #if DEBUG
    @MainActor func testImmediateSecondRefreshDoesNotSpendTwice() throws {
        let key = UUID().uuidString, folder = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let prefs = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { try? FileManager.default.removeItem(at: folder); prefs.removePersistentDomain(forName: key) }
        let store = Store(defaults: prefs, arguments: ["-demoitems"])
        let model = GameModel(directory: folder, reduceMotion: true, meta: Meta(store: prefs))
        XCTAssertTrue(model.newRun(code: "804K24"))
        model.cast()
        model.select(line: 1)
        model.collectSelected()
        let preview = try XCTUnwrap(model.game).refreshPreview
        var delayedOffer: [String]?
        let subscription = model.$game.dropFirst().prefix(1).sink { game in
            Thread.sleep(forTimeInterval: 0.7); delayedOffer = game?.state.offer
        }
        model.use(.redraft, from: store)
        model.use(.redraft, from: store)
        withExtendedLifetime(subscription) { XCTAssertEqual(delayedOffer, preview) }
        XCTAssertEqual(model.state?.offer, preview)
        XCTAssertEqual(model.state?.itemsUsed, 1)
        XCTAssertEqual(store.count(.redraft), 2)
        XCTAssertEqual(model.goldRodUsedTide, 0)
        let next = try XCTUnwrap(model.game).refreshPreview
        Thread.sleep(forTimeInterval: 0.6)
        model.use(.redraft, from: store)
        XCTAssertEqual(model.state?.offer, next)
        XCTAssertEqual(model.state?.itemsUsed, 2)
        XCTAssertEqual(store.count(.redraft), 1)
    }
    #endif

    @MainActor func testReviewCodeFirstCatches() throws {
        for (text, start, bonus, end) in [("904K2X", 0, 0, 0), ("B62TM6", 0, 6, 5), ("AC1J0Y", 2, 0, 2), ("804K24", 2, 0, 2)] {
            var game = try Game(code: ChallengeCode(text))
            XCTAssertEqual(game.state.coins, start, text)
            try game.apply(.draw)
            XCTAssertEqual(game.state.coins, start, text)
            XCTAssertEqual(try game.preview(line: 1).bonus, bonus, text)
            try game.apply(.collect(line: 1))
            XCTAssertEqual(game.state.coins, end, text)
            XCTAssertEqual(game.state.itemsUsed, 0, text)
            let caught = game
            if text == "AC1J0Y" {
                XCTAssertTrue(game.refreshPreview.isEmpty)
                XCTAssertThrowsError(try game.apply(.redraft))
                XCTAssertEqual(game, caught, text)
            } else {
                let preview = game.refreshPreview
                XCTAssertEqual(game, caught, text)
                XCTAssertEqual(preview.count, 3, text)
                try game.apply(.redraft)
                XCTAssertEqual(game.state.offer, preview, text)
                XCTAssertEqual(game.state.pond, caught.state.pond, text)
                XCTAssertEqual(game.state.itemsUsed, 1, text)
            }
        }
    }

    @MainActor func testReviewCodeConsumableEffects() throws {
        for text in ["800057", "800D7E"] {
            var game = try Game(code: ChallengeCode(text))
            for _ in 0..<4 {
                try game.apply(.draw); try game.apply(.collect(line: 1)); try game.apply(.pick(nil))
            }
            let before = game
            if text == "800057" {
                var extra = before
                try extra.apply(.extraCast)
                XCTAssertEqual(extra.castsAllowed, 5); XCTAssertEqual(extra.state.basket, before.state.basket)
                try extra.apply(.draw)
                XCTAssertEqual(extra.state.cast, 5); XCTAssertEqual(extra.state.itemsUsed, 1)
                XCTAssertEqual(try Game(restoring: extra.snapshot()), extra)
                try game.apply(.finish(AutoPlan.best(for: before))); try game.apply(.revive)
                XCTAssertEqual(game.state.pond, before.state.pond + before.state.basket)
                XCTAssertTrue(game.state.basket.isEmpty); XCTAssertEqual(game.state.cast, 0)
                var retry = try Game(restoring: game.snapshot())
                for _ in 0..<4 {
                    try retry.apply(.draw); try retry.apply(.collect(line: 1)); try retry.apply(.pick(nil))
                }
                try retry.apply(.finish(AutoPlan.best(for: retry)))
                let lost = retry
                retry = try Game(restoring: lost.snapshot())
                XCTAssertEqual(lost.state.phase, .lost); XCTAssertEqual(lost.state.tide, before.state.tide)
                XCTAssertThrowsError(try retry.apply(.revive))
                XCTAssertEqual(retry, lost)
            } else {
                try game.apply(.finish(AutoPlan.best(for: before))); try game.apply(.pickCharm(nil))
                XCTAssertEqual(game.state.coins, 10); try game.apply(.coinPurse); XCTAssertEqual(game.state.coins, 20)
            }
            XCTAssertEqual(game.state.itemsUsed, 1); XCTAssertEqual(try Game(restoring: game.snapshot()), game)
        }
    }

    @MainActor func testRecordedPathReachesTheCharmShopAndSecondTide() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let save = folder.appendingPathComponent("run.json")
        var game = try Game(seed: 4706, version: Rules.latestVersion)
        for cast in 0..<4 {
            try game.apply(.draw)
            if cast == 1 { try game.apply(.reroll(4)) }
            try game.apply(.collect(line: 1))
            if cast == 0 {
                let before = game
                let preview = game.refreshPreview
                XCTAssertEqual(preview, ["sturgeon", "tilapia", "arrow"])
                XCTAssertEqual(game.refreshPreview, preview)
                XCTAssertEqual(game, before)
                try game.apply(.redraft)
                XCTAssertEqual(game.state.offer, preview)
                XCTAssertEqual(game.state.itemsUsed, before.state.itemsUsed + 1)
                XCTAssertEqual(try Game(restoring: game.snapshot()), game)
                let first = try XCTUnwrap(game.state.offer.first)
                try game.apply(.pick(first))
            } else {
                try game.apply(.pick(nil))
            }
        }
        let goal = TideGoal(game: game)
        XCTAssertTrue(goal.met)
        XCTAssertEqual(goal.remainingCasts, 0)
        XCTAssertEqual(goal.basePoints, 15)
        XCTAssertEqual(goal.pointsLeft, 24)
        let plan = AutoPlan.best(for: game)
        let receipt = try game.bill(plan)
        XCTAssertEqual(receipt.net, 11)
        try game.apply(.finish(plan), savingTo: save)
        XCTAssertEqual(game.state.phase, .charm)
        XCTAssertEqual(GameModel(directory: folder, reduceMotion: true).lastBill, receipt)
        let charm = try XCTUnwrap(game.state.charmOffer.first)
        try game.apply(.pickCharm(charm), savingTo: save)
        XCTAssertEqual(game.state.phase, .shop)
        XCTAssertEqual(GameModel(directory: folder, reduceMotion: true).lastBill, receipt)
        try game.apply(.close, savingTo: save)
        XCTAssertEqual(game.state.tide, 2)
        XCTAssertEqual(game.state.phase, .ready)
        let next = GameModel(directory: folder, reduceMotion: true)
        XCTAssertEqual(next.game, game)
        XCTAssertNil(next.lastBill)
    }

    @MainActor func testFullRackWriteFailureThenRetry() throws {
        let fs = FileManager.default, key = UUID().uuidString
        let folder = fs.temporaryDirectory.appendingPathComponent(key), parked = folder.appendingPathExtension("parked")
        let prefs = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { for url in [folder, parked] { try? fs.removeItem(at: url) }; prefs.removePersistentDomain(forName: key) }
        var game = try Game(code: ChallengeCode("80001K"))
        for tide in 1...2 {
            for _ in 0..<4 { try game.apply(.draw); try game.apply(.collect(line: 1)); try game.apply(.pick(nil)) }
            try game.apply(.finish(AutoPlan.best(for: game))); try game.apply(.pickCharm(nil))
            if tide == 1 { try game.apply(.buy("recast")); try game.apply(.buy("sweep")); try game.apply(.close) }
        }
        try fs.createDirectory(at: folder, withIntermediateDirectories: true)
        let save = folder.appendingPathComponent("run.json"); try game.snapshot().write(to: save)
        let model = GameModel(directory: folder, reduceMotion: true, meta: Meta(store: prefs))
        try fs.moveItem(at: folder, to: parked); model.buy("clone", replacing: .recast)
        XCTAssertEqual(model.game, game); XCTAssertEqual(model.moveError, loc("Could not save this move. Try again."))
        try fs.moveItem(at: parked, to: folder); model.buy("clone", replacing: .recast)
        try game.apply(.buy("clone", replacing: .recast)); XCTAssertNil(model.moveError)
        XCTAssertEqual(model.game, game); XCTAssertEqual(try Game(restoring: Data(contentsOf: save)), game)
    }
    @MainActor func testPondFrameStrip() throws {
        var game = try Game(seed: 4706, version: Rules.latestVersion)
        try game.apply(.draw)
        let item = PondItem(index: 4, piece: game.state.board[4], mark: nil, shiny: false,
                            sealed: false, target: false, picked: false)
        let times = [0.22, 0.39, 0.48, 0.59, 0.70, 0.80, 0.89, 0.94]
        let strip = HStack(spacing: 0) {
            ForEach(times, id: \.self) { age in
                PondPosition(item: item, pose: SurfacingFrame(age: age), gone: false)
                    .frame(width: 128, height: 132)
            }
        }.background(PondWater())
        let renderer = ImageRenderer(content: strip)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertEqual(image.cgImage?.width, 2048)
        let stripAttachment = XCTAttachment(image: image)
        stripAttachment.name = "flow-pond-keyframes"
        stripAttachment.lifetime = .keepAlways
        add(stripAttachment)
    }

    @MainActor func testRefreshOddsMatchShopDisclosure() throws {
        let key = "Refresh odds per piece: choices ÷ eligible types. Still Lake: 3/24. Other waters: 3/29. Lv 8: −1 choice. Active Wide Net: +1. Owned unique pieces are excluded (0%). Preview before use. No choices, no refresh."
        let base = 3, lastLevel = 8, reduction = 1, bonus = 1
        let sizes = [24, 29, 29, 29]
        let unique = ["lakebass", "arapaima", "sunfish", "megalodon"]
        for language in ["en", "ja", "zh-Hans", "zh-Hant", "ko", "de", "fr", "es", "pt-BR"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"), language)
            let bundle = try XCTUnwrap(Bundle(url: url), language)
            let text = bundle.localizedString(forKey: key, value: "missing", table: nil)
            let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            XCTAssertEqual(numbers, [base, sizes[0], base, sizes[1], lastLevel, reduction, bonus, 0], language)
            XCTAssertTrue(text.contains("3/24") && text.contains("3/29"), language)
        }

        let lake = try Rules.v4(location: 0)
        let legacy = try Rules.lake(version: 3)
        XCTAssertEqual(legacy.draftPool, lake.draftPool)
        XCTAssertEqual(legacy.draftOffer, lake.draftOffer)
        let modifiers = try XCTUnwrap(lake.charms).filter { ($0.flags?["offer"] ?? 0) != 0 }
        XCTAssertEqual(modifiers.map(\.id), ["c_widenet"])
        XCTAssertEqual(modifiers.first?.flags?["offer"], bonus)
        for spot in sizes.indices {
            for level in 1...lastLevel {
                let location = UInt8(spot + 4 * (level - 1))
                let code = try ChallengeCode(seed: 4706, version: Rules.latestVersion, location: location)
                var game = try Game(code: code)
                let pool = try XCTUnwrap(game.rules.draftPool, code.text)
                XCTAssertEqual(pool.count, sizes[spot], code.text)
                XCTAssertEqual(Set(pool).count, pool.count, code.text)
                let pieces = try pool.map { try XCTUnwrap(game.rules.symbol($0), $0) }
                XCTAssertEqual(pieces.filter { $0.unique == true }.map(\.id), [unique[spot]], code.text)
                XCTAssertGreaterThanOrEqual(pieces.filter { $0.unique != true }.count, base + bonus, code.text)
                let count = level == lastLevel ? base - reduction : base
                XCTAssertEqual(game.rules.draftOffer, count, code.text)
                try game.apply(.draw)
                try game.apply(.collect(line: 1))
                let preview = game.refreshPreview
                try game.apply(.redraft)
                XCTAssertEqual(game.state.offer, preview, code.text)
                XCTAssertEqual(preview.count, count, code.text)
                XCTAssertEqual(Set(preview).count, count, code.text)
                XCTAssertTrue(Set(preview).isSubset(of: Set(pool)), code.text)
            }
        }
        try assertWideNetRefresh(code: "8004SA", base: 3)
        try assertWideNetRefresh(code: "9R2GZM", base: 2)
        try assertUniqueRefreshExclusion()
    }

    @MainActor private func assertWideNetRefresh(code: String, base: Int) throws {
        var choice = try Game(code: ChallengeCode(code))
        try choice.apply(.draw)
        try choice.apply(.collect(line: 0))
        try choice.apply(.pick(nil))
        try choice.apply(.finish(AutoPlan.best(for: choice)))
        XCTAssertTrue(choice.state.charmOffer.contains("c_widenet"), code)

        for take in [false, true] {
            var game = choice
            let label = "\(code), Wide Net: \(take)"
            let count = base + (take ? 1 : 0)
            try game.apply(.pickCharm(take ? "c_widenet" : nil))
            try game.apply(.close)
            try game.apply(.draw)
            try game.apply(.collect(line: 1))
            XCTAssertEqual(game.state.tide, 2, label)
            XCTAssertEqual(game.flag("offer"), take ? 1 : 0, label)
            XCTAssertEqual(game.state.offer.count, count, label)
            let preview = game.refreshPreview
            XCTAssertNotEqual(preview, game.state.offer, "These seeds change the set: \(label)")
            try game.apply(.redraft)
            XCTAssertEqual(game.state.offer, preview, label)
            XCTAssertEqual(game.state.offer.count, count, label)
            XCTAssertEqual(Set(game.state.offer).count, count, label)
            XCTAssertEqual(game.state.itemsUsed, 1, label)
        }
    }

    @MainActor private func assertUniqueRefreshExclusion() throws {
        var choice = try Game(code: ChallengeCode("8003NB"))
        try choice.apply(.draw)
        try choice.apply(.collect(line: 1))
        XCTAssertTrue(choice.state.offer.contains("lakebass"))
        for line in [0, 1] {
            for take in [false, true] {
                var game = choice
                let label = "8003NB, line: \(line), lakebass: \(take)"
                try game.apply(.pick(take ? "lakebass" : nil))
                try game.apply(.draw)
                try game.apply(.collect(line: line))
                XCTAssertEqual(game.state.basket.contains { $0.kind == "lakebass" }, take && line == 0, label)
                XCTAssertEqual(game.state.pond.contains { $0.kind == "lakebass" }, take && line == 1, label)
                XCTAssertEqual(game.state.offer, ["nightlamp", "crucian", "redlure"], label)
                let expected = ["redtail", "redlure", take ? "rainbow" : "lakebass"]
                XCTAssertEqual(game.refreshPreview, expected, label)
                try game.apply(.redraft)
                XCTAssertEqual(game.state.offer, expected, label)
            }
        }
    }

    @MainActor func testFishingArtworkAndProductIdentity() {
        for kind in ["bobberdice", "abyssdice", "c_g_bobberdice", "c_jackpot", "c_fullhouse", "c_solitaire"] {
            let asset = SymbolIcon.assetName(kind)
            XCTAssertNotEqual(asset, "sym_" + kind)
            XCTAssertNotNil(UIImage(named: asset), kind)
            XCTAssertNotEqual(Catalog.name(kind), "?")
        }
        let ids = ["casts5", "redraw10", "purse5", "revive3", "captain", "goldrod"]
        XCTAssertEqual(Store.packs.map(\.id), ids.map { "com.hgsldswk.reelluck." + $0 })
    }
}
