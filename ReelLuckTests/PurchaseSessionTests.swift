import StoreKit
import StoreKitTest
import XCTest
@testable import ReelLuck

final class PurchaseSessionTests: XCTestCase {
    @MainActor func testLocalCatalogRecoveryAndRefund() async throws {
        let unique = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(unique)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: unique))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: unique)
            try? FileManager.default.removeItem(at: directory)
        }
        let file = directory.appendingPathComponent("Local.storekit")
        let products: [[String: Any]] = Store.packs.enumerated().map { offset, pack -> [String: Any] in
            ["displayPrice": String(pack.base.dropFirst()), "familyShareable": false,
             "internalID": String(8100000000 + offset), "productID": pack.id, "referenceName": pack.title,
             "type": pack.id == Store.goldRod ? "NonConsumable" : "Consumable",
             "localizations": [["locale":"en_US", "displayName":pack.title, "description":pack.detail]]]
        }
        let config: [String: Any] = ["identifier": unique, "version": ["major":3, "minor":0],
                                     "products": products, "subscriptionGroups": [], "nonRenewingSubscriptions": [],
                                     "settings": ["_locale":"en_US", "_storefront":"USA"]]
        try JSONSerialization.data(withJSONObject: config).write(to: file, options: .atomic)
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer { session.clearTransactions(); session.resetToDefaultState() }

        let ledger = ConsumableLedger(url: directory.appendingPathComponent("purchases.json"), defaults: defaults)
        let ids = Store.packs.map(\.id)
        let catalog = try await Product.products(for: ids)
        try XCTSkipIf(catalog.isEmpty, "Local StoreKit testing is unavailable on this runner")
        XCTAssertEqual(Set(catalog.map(\.id)), Set(ids))
        let items: [Item] = [.extraCast, .redraft, .coinPurse, .revive]
        let increments: [String: [Int]] = [
            Store.prefix + "casts5": [5, 0, 0, 0],
            Store.prefix + "redraw10": [0, 10, 0, 0],
            Store.prefix + "purse5": [0, 0, 5, 0],
            Store.prefix + "revive3": [0, 0, 0, 3],
            Store.prefix + "captain": [20, 40, 20, 12]
        ]
        XCTAssertEqual(Set(ids.filter { $0 != Store.goldRod }), Set(increments.keys))
        for pack in Store.packs where pack.id != Store.goldRod {
            let before = try ledger.read()
            let expectedDelta = try XCTUnwrap(increments[pack.id], pack.id)
            let bought = try await session.buyProduct(identifier: pack.id)
            guard bought.environment == .xcode, bought.productType == .consumable else {
                return XCTFail("Expected a local consumable")
            }
            var pending: StoreKit.Transaction?
            for _ in 0..<100 where pending == nil {
                for await result in StoreKit.Transaction.unfinished {
                    if case .verified(let transaction) = result, transaction.id == bought.id { pending = transaction }
                }
                if pending == nil { try await Task.sleep(for: .milliseconds(100)) }
            }
            let receipt = try XCTUnwrap(pending, pack.id)
            XCTAssertEqual(receipt.productID, pack.id)
            XCTAssertEqual(receipt.purchasedQuantity, 1, pack.id)
            XCTAssertNil(receipt.revocationDate, pack.id)
            let receiptID = String(receipt.id)
            XCTAssertFalse(before.processed.contains(receiptID), pack.id)
            let first = try ledger.deliver(id: receipt.id, product: receipt.productID,
                                           quantity: receipt.purchasedQuantity, revoked: receipt.revocationDate != nil)
            XCTAssertEqual(first.processed, before.processed.union([receiptID]), pack.id)
            let prior = before.counts, current = first.counts
            XCTAssertEqual(items.map { current[$0, default: 0] - prior[$0, default: 0] }, expectedDelta, pack.id)
            XCTAssertEqual(try ledger.read(), first, pack.id)
            let retry = try ledger.deliver(id: receipt.id, product: pack.id, quantity: 1, revoked: false)
            XCTAssertEqual(retry, first)
            await receipt.finish()
        }
        let expected = try ledger.read()
        XCTAssertEqual(expected.counts, [.extraCast:25, .redraft:50, .coinPurse:25, .revive:15])
        XCTAssertEqual(expected.processed.count, 5)
        let rod = try await session.buyProduct(identifier: Store.goldRod)
        guard rod.environment == .xcode, rod.productType == .nonConsumable else { return XCTFail("Not a local rod") }
        for _ in 0..<100 {
            if case .verified(let record) = await Store.rodSnapshot(), !record.revoked { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let state = RodEntitlement()
        var ownership: [Bool] = []
        let read: @MainActor () async -> RodEntitlement.Snapshot = { await Store.rodSnapshot() }
        let restored = try await state.refresh(sync: {}, read: read) { ownership.append($0) }
        XCTAssertTrue(restored)
        XCTAssertEqual(ownership, [true])
        await rod.finish()
        let sales = session.allTransactions().filter { $0.productIdentifier == Store.goldRod }
        let sale = try XCTUnwrap(sales.last)
        try session.refundTransaction(identifier: sale.identifier)
        for _ in 0..<50 {
            guard case .verified(let record) = await Store.rodSnapshot(), !record.revoked else { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let removed = try await state.refresh(sync: {}, read: read) { ownership.append($0) }
        XCTAssertTrue(removed)
        XCTAssertEqual(ownership, [true, false])
        XCTAssertEqual(try ledger.read(), expected, "Restoring the rod must never reissue consumables")
        #if DEBUG
        let store = Store(testLedger: ledger)
        let model = GameModel(directory: directory, reduceMotion: true, meta: Meta(store: defaults),
                              beforeRunChange: { try store.settleBeforeRunChange() })
        XCTAssertTrue(model.newRun(code: "804K24"))
        model.cast(); model.select(line: 1); model.collectSelected()
        let preview = try XCTUnwrap(model.game).refreshPreview
        XCTAssertFalse(preview.isEmpty)
        XCTAssertEqual(store.count(.redraft), 50)
        model.use(.redraft, from: store)
        XCTAssertNil(model.moveError)
        XCTAssertEqual(model.state?.offer, preview)
        XCTAssertEqual(store.count(.redraft), 49)
        let reopened = try ConsumableLedger(url: ledger.url, defaults: defaults).read()
        XCTAssertEqual(reopened.counts, [.extraCast: 25, .redraft: 49, .coinPurse: 25, .revive: 15])
        XCTAssertEqual(reopened.processed, expected.processed)
        let resumed = GameModel(directory: directory, reduceMotion: true, meta: Meta(store: defaults))
        XCTAssertEqual(resumed.state?.itemsUsed, 1)
        XCTAssertEqual(resumed.state?.offer, preview)
        #endif
    }
}
