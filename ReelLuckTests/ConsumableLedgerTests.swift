import CryptoKit
import XCTest
import ReelLuckEngine
@testable import ReelLuck

final class ConsumableLedgerTests: XCTestCase {
    @MainActor private func fixture(_ test: (ConsumableLedger) throws -> Void) throws {
        let id = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            prefs.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        try test(ConsumableLedger(url: directory.appendingPathComponent("items.json"), defaults: prefs))
    }

    @MainActor func testLegacyIDsCombinedPackAndReplayAfterRestart() throws {
        try fixture { ledger in
            ledger.defaults.set(2, forKey: "item.revive")
            ledger.defaults.set(["21"], forKey: "item.granted")
            let pack = Store.prefix + "captain"
            let old = try ledger.read()
            XCTAssertEqual(try JSONDecoder().decode(ConsumableLedger.Snapshot.self, from: Data(contentsOf: ledger.url)), old)
            XCTAssertEqual(try ledger.deliver(id: 21, product: pack, quantity: 1, revoked: false), old)
            let first = try ledger.deliver(id: 22, product: pack, quantity: 2, revoked: false)
            XCTAssertEqual(first.counts, [.extraCast:40, .redraft:80, .coinPurse:40, .revive:26])
            var game = try Game(code: ChallengeCode("804K24"))
            try game.apply(.draw)
            try game.apply(.collect(line: 1), savingTo: ledger.runURL)
            try game.apply(.redraft)
            let spent = try ledger.spend(.redraft, saving: game.snapshot())
            XCTAssertEqual(try Game(restoring: Data(contentsOf: ledger.runURL)), game)
            let reopened = ConsumableLedger(url: ledger.url, defaults: ledger.defaults)
            XCTAssertEqual(try reopened.deliver(id: 22, product: pack, quantity: 2, revoked: false), spent)
            XCTAssertEqual(try reopened.read().counts[.redraft], 79)
        }
    }

    @MainActor func testRevocationBeforePurchaseAndRejectedInputs() throws {
        try fixture { ledger in
            let id = Store.prefix + "casts5"
            let empty = try ledger.deliver(id: 7, product: id, quantity: 1, revoked: true)
            XCTAssertEqual(try ledger.deliver(id: 7, product: id, quantity: 1, revoked: false), empty)
            XCTAssertEqual(empty.counts[.extraCast], 0)
            XCTAssertThrowsError(try ledger.spend(.extraCast, saving: Data([1])))
            XCTAssertThrowsError(try ledger.deliver(id: 8, product: id, quantity: 0, revoked: false))
            XCTAssertThrowsError(try ledger.deliver(id: 9, product: Store.goldRod, quantity: 1, revoked: false))
            XCTAssertThrowsError(try ledger.deliver(id: 10, product: id, quantity: .max, revoked: false))
            XCTAssertEqual(try ledger.read(), empty)
        }
    }

    @MainActor func testInterruptedSpendResolvesExactlyOnceOnBothSidesOfRunReplacement() throws {
        for saved in [false, true] {
            try fixture { ledger in
                var state = try ledger.deliver(id: 70, product: Store.prefix + "redraw10", quantity: 1, revoked: false)
                var game = try Game(code: ChallengeCode("804K24"))
                try game.apply(.draw)
                try game.apply(.collect(line: 1), savingTo: ledger.runURL)
                var next = game
                try next.apply(.redraft)
                let bytes = try next.snapshot()
                state.balances[Item.redraft.rawValue] = 9
                state.reservation = .init(item: Item.redraft.rawValue, after: Data(SHA256.hash(data: bytes)))
                try JSONEncoder().encode(state).write(to: ledger.url, options: .atomic)
                if saved { try bytes.write(to: ledger.runURL, options: .atomic) }
                for _ in 0..<2 {
                    let recovered = try ledger.read()
                    XCTAssertNil(recovered.reservation)
                    XCTAssertEqual(recovered.counts[.redraft], saved ? 9 : 10)
                    XCTAssertEqual(try Game(restoring: Data(contentsOf: ledger.runURL)), saved ? next : game)
                }
            }
        }
    }

    @MainActor func testLaterMoveDoesNotSwallowAnItemWhoseRunWasNeverWritten() throws {
        try fixture { ledger in
            var state = try ledger.deliver(id: 71, product: Store.prefix + "redraw10", quantity: 1, revoked: false)
            var game = try Game(code: ChallengeCode("804K24"))
            try game.apply(.draw)
            try game.apply(.collect(line: 1), savingTo: ledger.runURL)
            state.balances[Item.redraft.rawValue] = 9
            state.reservation = .init(item: Item.redraft.rawValue, after: Data(SHA256.hash(data: Data([7]))))
            try JSONEncoder().encode(state).write(to: ledger.url, options: .atomic)
            try game.apply(.pick(nil), savingTo: ledger.runURL)
            XCTAssertEqual(try ledger.read().counts[.redraft], 10)
        }
    }

    @MainActor func testInvalidDestinationAndCorruptSnapshotCannotAcknowledgeDelivery() throws {
        try fixture { ledger in
            let dir = ledger.url.deletingLastPathComponent()
            let pack = Store.prefix + "captain"
            try Data([1]).write(to: dir)
            XCTAssertThrowsError(try ledger.deliver(id: 23, product: pack, quantity: 1, revoked: false))
            XCTAssertNil(ledger.defaults.object(forKey: "item.granted"))
            try FileManager.default.removeItem(at: dir)
            let first = try ledger.deliver(id: 23, product: pack, quantity: 1, revoked: false)
            XCTAssertEqual(first.counts[.revive], 12)
            try Data([1]).write(to: ledger.url, options: .atomic)
            XCTAssertThrowsError(try ledger.deliver(id: 24, product: pack, quantity: 1, revoked: false))
            XCTAssertEqual(ledger.defaults.stringArray(forKey: "item.granted"), ["23"])
        }
    }

    @MainActor private func interruptedRedraft(_ ledger: ConsumableLedger, saved: Bool) throws -> Game {
        var state = try ledger.deliver(id: 72, product: Store.prefix + "redraw10", quantity: 1, revoked: false)
        var original = try Game(code: ChallengeCode("804K24"))
        try original.apply(.draw)
        try original.apply(.collect(line: 1), savingTo: ledger.runURL)
        var refreshed = original
        try refreshed.apply(.redraft)
        let bytes = try refreshed.snapshot()
        state.balances[Item.redraft.rawValue] = 9
        state.reservation = .init(item: Item.redraft.rawValue, after: Data(SHA256.hash(data: bytes)))
        try JSONEncoder().encode(state).write(to: ledger.url, options: .atomic)
        if saved { try bytes.write(to: ledger.runURL, options: .atomic) }
        return saved ? refreshed : original
    }

    @MainActor func testSkipSettlesPendingRefreshBeforeReplacingEitherRun() throws {
        for saved in [false, true] {
            try fixture { ledger in
                var expected = try interruptedRedraft(ledger, saved: saved)
                let model = GameModel(directory: ledger.runURL.deletingLastPathComponent(), reduceMotion: true,
                                      meta: Meta(store: ledger.defaults), beforeRunChange: { _ = try ledger.read() })
                XCTAssertEqual(model.game, expected)
                try expected.apply(.pick(nil))
                model.pick(nil)
                XCTAssertNil(model.moveError)
                XCTAssertEqual(model.game, expected)
                XCTAssertEqual(model.state?.itemsUsed, saved ? 1 : 0)

                let settled = try JSONDecoder().decode(ConsumableLedger.Snapshot.self, from: Data(contentsOf: ledger.url))
                XCTAssertNil(settled.reservation)
                XCTAssertEqual(settled.counts[.redraft], saved ? 9 : 10)
                let reopened = ConsumableLedger(url: ledger.url, defaults: ledger.defaults)
                for _ in 0..<2 {
                    XCTAssertEqual(try reopened.read(), settled)
                    XCTAssertEqual(try Game(restoring: Data(contentsOf: ledger.runURL)), expected)
                }
            }
        }
    }

    @MainActor private func assertBlockedRunChange(_ change: @MainActor (GameModel) -> Void) throws {
        try fixture { ledger in
            let original = try interruptedRedraft(ledger, saved: true)
            let runBytes = try Data(contentsOf: ledger.runURL)
            let ledgerBytes = try Data(contentsOf: ledger.url)
            var attempted = false
            let model = GameModel(directory: ledger.runURL.deletingLastPathComponent(), reduceMotion: true,
                                  meta: Meta(store: ledger.defaults), beforeRunChange: {
                attempted = true
                throw CocoaError(.fileWriteNoPermission)
            })
            XCTAssertEqual(model.game, original)
            change(model)
            XCTAssertTrue(attempted)
            XCTAssertEqual(model.game, original)
            XCTAssertEqual(try Data(contentsOf: ledger.runURL), runBytes)
            XCTAssertEqual(try Data(contentsOf: ledger.url), ledgerBytes)
        }
    }

    @MainActor func testSettlementFailureBlocksSkip() throws {
        try assertBlockedRunChange { model in
            model.pick(nil)
            XCTAssertNotNil(model.moveError)
        }
    }

    @MainActor func testSettlementFailureBlocksSameCodeRestart() throws {
        try assertBlockedRunChange { model in
            XCTAssertFalse(model.newRun(code: "804K24"))
            XCTAssertTrue(model.startFailed)
        }
    }

    @MainActor func testSettlementFailureBlocksGoingHome() throws {
        try assertBlockedRunChange { model in
            model.goHome()
            XCTAssertNotNil(model.moveError)
        }
    }

    #if DEBUG
    @MainActor func testMalformedReservationNeverRefundsOrRewritesTheLedger() throws {
        try fixture { ledger in
            var state = try ledger.read()
            state.reservation = .init(item: Item.redraft.rawValue, after: Data())
            let bad = try JSONEncoder().encode(state)
            try bad.write(to: ledger.url, options: .atomic)
            XCTAssertThrowsError(try ledger.read())
            XCTAssertEqual(try Data(contentsOf: ledger.url), bad)
        }
    }

    @MainActor func testAReadFailureAtLaunchDoesNotOverwriteThePaidRun() throws {
        try fixture { ledger in
            let expected = try interruptedRedraft(ledger, saved: true)
            let original = try Data(contentsOf: ledger.runURL)
            try FileManager.default.removeItem(at: ledger.runURL)
            try FileManager.default.createDirectory(at: ledger.runURL, withIntermediateDirectories: false)
            let model = GameModel(directory: ledger.runURL.deletingLastPathComponent(), reduceMotion: true,
                                  meta: Meta(store: ledger.defaults), beforeRunChange: { _ = try ledger.read() })
            XCTAssertNil(model.game)
            try FileManager.default.removeItem(at: ledger.runURL)
            try original.write(to: ledger.runURL, options: .atomic)
            XCTAssertFalse(model.newRun(code: "800057"))
            XCTAssertEqual(model.game, expected)
            XCTAssertEqual(try Data(contentsOf: ledger.runURL), original)
            XCTAssertEqual(try ledger.read().counts[.redraft], 9)
        }
    }

    @MainActor func testStoreClosesAnOutstandingSpendBeforeTheNextPick() throws {
        try fixture { ledger in
            let funded = try ledger.deliver(id: 73, product: Store.prefix + "redraw10", quantity: 1, revoked: false)
            XCTAssertEqual(funded.counts[.redraft], 10)
            let reopened = ConsumableLedger(url: ledger.url, defaults: ledger.defaults)
            let store = Store(testLedger: ledger)
            let model = GameModel(directory: ledger.runURL.deletingLastPathComponent(), reduceMotion: true,
                                  meta: Meta(store: ledger.defaults), beforeRunChange: { try store.settleBeforeRunChange() })

            XCTAssertTrue(model.newRun(code: "AC1J0Y"))
            model.cast(); model.select(line: 1); model.collectSelected()
            let caught = try XCTUnwrap(model.game)
            XCTAssertNotNil(caught.mods.noDraft)
            XCTAssertEqual(caught.state.history.count, 1)
            XCTAssertEqual(caught.state.phase, .ready)
            XCTAssertTrue(caught.state.offer.isEmpty && caught.refreshPreview.isEmpty)
            XCTAssertEqual(caught.state.itemsUsed, 0)
            XCTAssertFalse(model.busy)
            XCTAssertFalse(model.hasFreeRedraw(store))
            XCTAssertEqual(store.count(.redraft), 10)
            let runBytes = try Data(contentsOf: ledger.runURL)
            let ledgerBytes = try Data(contentsOf: ledger.url)
            model.use(.redraft, from: store)
            XCTAssertNil(model.moveError)
            XCTAssertFalse(model.showShop)
            XCTAssertEqual(model.game, caught)
            XCTAssertEqual(store.count(.redraft), 10)
            XCTAssertEqual(try Data(contentsOf: ledger.runURL), runBytes)
            XCTAssertEqual(try Data(contentsOf: ledger.url), ledgerBytes)
            XCTAssertEqual(try reopened.read(), funded)

            XCTAssertTrue(model.newRun(code: "804K24"))
            model.cast(); model.select(line: 1); model.collectSelected()
            let preview = try XCTUnwrap(model.game).refreshPreview
            XCTAssertEqual(preview, ["sturgeon", "tilapia", "arrow"])
            XCTAssertEqual(model.state?.itemsUsed, 0)
            XCTAssertEqual(store.count(.redraft), 10)
            model.use(.redraft, from: store)
            XCTAssertEqual(store.count(.redraft), 9)
            XCTAssertNil(model.moveError)
            XCTAssertEqual(model.state?.offer, preview)
            XCTAssertEqual(model.state?.itemsUsed, 1)
            var pending = try JSONDecoder().decode(ConsumableLedger.Snapshot.self, from: Data(contentsOf: ledger.url))
            let paid = try Data(contentsOf: ledger.runURL)
            XCTAssertNil(pending.reservation)
            XCTAssertEqual(pending.counts[.redraft], 9)
            XCTAssertEqual(pending.processed, funded.processed)
            XCTAssertEqual(try Game(restoring: paid), model.game)
            XCTAssertEqual(try reopened.read(), pending)

            pending.reservation = .init(item: Item.redraft.rawValue, after: Data(SHA256.hash(data: paid)))
            let encoded = try JSONEncoder().encode(pending)
            try FileManager.default.removeItem(at: ledger.url)
            try FileManager.default.createDirectory(at: ledger.url, withIntermediateDirectories: false)
            model.pick(nil)
            XCTAssertNotNil(model.moveError)
            XCTAssertEqual(try Data(contentsOf: ledger.runURL), paid)
            XCTAssertEqual(model.state?.phase, .draft)
            try FileManager.default.removeItem(at: ledger.url)
            try encoded.write(to: ledger.url, options: .atomic)
            model.pick(nil)
            XCTAssertNil(model.moveError)
            XCTAssertNotEqual(try Data(contentsOf: ledger.runURL), paid)
            XCTAssertEqual(try ledger.read().counts[.redraft], 9)
            XCTAssertEqual(store.count(.redraft), 9)
            XCTAssertEqual(model.state?.itemsUsed, 1)
        }
    }

    @MainActor func testCorruptInventoryCannotLockOrdinaryPlayOrRegrantLegacyItems() throws {
        for malformed in [false, true] {
            try fixture { ledger in
                var broken = try ledger.read()
                broken.balances[Item.redraft.rawValue] = -1
                let encoded = try JSONEncoder().encode(broken)
                let bytes = malformed ? Data([0]) : encoded
                try bytes.write(to: ledger.url, options: .atomic)
                ledger.defaults.set(10, forKey: "item.redraft")
                let store = Store(testLedger: ledger)
                let model = GameModel(directory: ledger.runURL.deletingLastPathComponent(), reduceMotion: true,
                                      meta: Meta(store: ledger.defaults), beforeRunChange: { try store.settleBeforeRunChange() })
                XCTAssertNotNil(store.problem)
                XCTAssertTrue(model.newRun(code: "804K24"))
                model.cast(); model.select(line: 1); model.collectSelected(); model.pick(nil)
                XCTAssertEqual(model.state?.phase, .ready)
                XCTAssertEqual(store.count(.redraft), 0)
                XCTAssertThrowsError(try store.use(.redraft, saving: Data([1]), to: ledger.runURL))
                model.goHome()
                XCTAssertNil(model.game)
                XCTAssertEqual(try Data(contentsOf: ledger.url), bytes)
                XCTAssertEqual(ledger.defaults.integer(forKey: "item.redraft"), 10)
            }
        }
    }

    @MainActor func testFreeRodUsesTheRunNotAnOutOfDatePreference() throws {
        try fixture { ledger in
            _ = try ledger.deliver(id: 74, product: Store.prefix + "redraw10", quantity: 1, revoked: false)
            let store = Store(testLedger: ledger, goldRod: true)
            let folder = ledger.runURL.deletingLastPathComponent(), meta = Meta(store: ledger.defaults)
            let model = GameModel(directory: folder, reduceMotion: true, meta: meta,
                                  beforeRunChange: { try store.settleBeforeRunChange() })
            XCTAssertTrue(model.newRun(code: "804K24"))
            model.cast(); model.select(line: 1); model.collectSelected()
            XCTAssertTrue(model.hasFreeRedraw(store))
            let preview = try XCTUnwrap(model.game).refreshPreview
            model.use(.redraft, from: store)
            XCTAssertEqual(model.state?.offer, preview)
            XCTAssertEqual(store.count(.redraft), 10)
            meta.freeRedrawTide = nil
            let resumed = GameModel(directory: folder, reduceMotion: true, meta: meta,
                                    beforeRunChange: { try store.settleBeforeRunChange() })
            XCTAssertFalse(resumed.hasFreeRedraw(store))
            resumed.use(.redraft, from: store)
            XCTAssertEqual(try ledger.read().counts[.redraft], 9)
            XCTAssertEqual(resumed.goldRodUsedTide, 1)
            XCTAssertTrue(resumed.newRun(code: "804K24"))
            XCTAssertTrue(resumed.hasFreeRedraw(store))
        }
    }
    #endif
}
