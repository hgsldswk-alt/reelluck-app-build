import XCTest
@testable import ReelLuck

final class EntitlementTests: XCTestCase {
    @MainActor private func record(_ id: UInt64, at time: TimeInterval, revoked: Bool = false) -> RodEntitlement.Record {
        .init(id: id, purchased: Date(timeIntervalSince1970: time), revoked: revoked)
    }

    @MainActor func testOnlySuccessfulExplicitSyncCanClearOnEmpty() async throws {
        let rod = RodEntitlement()
        var writes: [Bool] = []
        let boot = try await rod.refresh(read: { .empty }, apply: { writes.append($0) })
        XCTAssertFalse(boot)
        XCTAssertTrue(writes.isEmpty)

        var synced = false
        let restored = try await rod.refresh(sync: { synced = true }, read: {
            XCTAssertTrue(synced)
            return .empty
        }, apply: { writes.append($0) })
        XCTAssertTrue(restored)
        XCTAssertEqual(writes, [false])
    }

    @MainActor func testVerifiedOwnershipRefundAndRepurchase() async throws {
        let rod = RodEntitlement()
        let first = record(90, at: 10)
        let refund = record(90, at: 10, revoked: true)
        let replacement = record(12, at: 20)
        var writes: [Bool] = []
        _ = try await rod.refresh(sync: {}, read: { .verified(first) }, apply: { writes.append($0) })
        _ = try await rod.refresh(event: refund, read: { .verified(refund) }, apply: { writes.append($0) })
        _ = try await rod.refresh(event: first, read: { .verified(first) }, apply: { writes.append($0) })
        _ = try await rod.refresh(event: replacement, read: { .verified(replacement) }, apply: { writes.append($0) })
        let replay = try await rod.refresh(event: refund, read: { .verified(refund) }, apply: { writes.append($0) })
        XCTAssertTrue(replay, "A confirmed newer entitlement already settles this old transaction")
        _ = try await rod.refresh(read: { .verified(refund) }, apply: { writes.append($0) })
        XCTAssertEqual(writes, [true, false, true])
    }

    @MainActor func testANewerRefundDoesNotSettleAnotherPurchase() async throws {
        let rod = RodEntitlement()
        let refund = record(7, at: 20, revoked: true)
        let other = record(8, at: 10)
        var writes: [Bool] = []
        _ = try await rod.refresh(read: { .verified(refund) }, apply: { writes.append($0) })
        let unproven = try await rod.refresh(event: other, read: { .verified(refund) }, apply: { writes.append($0) })
        XCTAssertFalse(unproven)
        let delivered = try await rod.refresh(event: other, read: { .verified(other) }, apply: { writes.append($0) })
        XCTAssertTrue(delivered)
        XCTAssertEqual(writes, [false, true])
    }

    @MainActor func testAnotherPurchasesRefundDoesNotFinishThisOne() async throws {
        let rod = RodEntitlement()
        let refund = record(7, at: 20, revoked: true)
        let delivered = try await rod.refresh(event: record(8, at: 10), read: { .verified(refund) }) { _ in
            XCTFail("Applied another purchase's refund")
        }
        XCTAssertFalse(delivered)
    }

    @MainActor func testNotificationAloneAndUnverifiedSnapshotDoNotChangeCache() async throws {
        let rod = RodEntitlement()
        let purchase = record(1, at: 10)
        let attempted = try await rod.refresh(event: purchase, read: { .empty }) { _ in XCTFail("Event granted ownership") }
        XCTAssertFalse(attempted)
        let restored = try await rod.refresh(sync: {}, read: { .unverified }) { _ in XCTFail("Unverified isn't empty") }
        XCTAssertFalse(restored)
    }

    @MainActor func testOnlyUnverifiedManualRestoreRequestsRetry() async throws {
        let rod = RodEntitlement()
        var retries = 0
        var writes: [Bool] = []
        _ = try await rod.refresh(onUnverifiedRestore: { XCTFail("Passive read") }, read: { .unverified }) { writes.append($0) }
        _ = try await rod.refresh(sync: {}, onUnverifiedRestore: { retries += 1 }, read: { .unverified }) { writes.append($0) }
        XCTAssertEqual(retries, 1)
        XCTAssertTrue(writes.isEmpty)
        _ = try await rod.refresh(sync: {}, onUnverifiedRestore: { XCTFail("Empty restore") }, read: { .empty }) { writes.append($0) }
        XCTAssertEqual(writes, [false])
    }

    @MainActor func testFailedOrCancelledSyncNeverReadsEntitlements() async {
        enum Failure: Error { case offline }
        let rod = RodEntitlement()
        let failures: [Error] = [Failure.offline, CancellationError()]
        for failure in failures {
            do {
                _ = try await rod.refresh(sync: { throw failure }, read: {
                    XCTFail("Read after failed sync")
                    return .empty
                }, apply: { _ in XCTFail("Changed cache after failed sync") })
                XCTFail("Expected sync error")
            } catch {
                XCTAssertEqual(error is Failure, failure is Failure)
                XCTAssertEqual(error is CancellationError, failure is CancellationError)
            }
        }
    }

    @MainActor func testTaskCancelledDuringReadCannotClear() async throws {
        let rod = RodEntitlement()
        let operation = Task { @MainActor in
            try await rod.refresh(sync: {}, read: {
                withUnsafeCurrentTask { $0?.cancel() }
                return .empty
            }, apply: { _ in XCTFail("Committed a cancelled snapshot") })
        }
        do {
            _ = try await operation.value
            XCTFail("Expected cancellation")
        } catch is CancellationError { }
    }

    @MainActor func testNewPurchaseWinsAgainstInFlightRestore() async throws {
        let rod = RodEntitlement()
        let purchase = record(2, at: 20)
        var writes: [Bool] = []
        let stale = try await rod.refresh(sync: {}, read: {
            let fresh = try? await rod.refresh(event: purchase, read: { .verified(purchase) }, apply: { writes.append($0) })
            XCTAssertEqual(fresh, true)
            return .empty
        }, apply: { writes.append($0) })
        XCTAssertFalse(stale)
        XCTAssertEqual(writes, [true])
    }

    @MainActor func testRestoreReadsAfterItsSyncAndKeepsWhatArrivedMeanwhile() async throws {
        let rod = RodEntitlement()
        let purchase = record(3, at: 30)
        var writes: [Bool] = []
        let restored = try await rod.refresh(sync: {
            _ = try await rod.refresh(event: purchase, read: { .verified(purchase) }, apply: { writes.append($0) })
        }, read: { .verified(purchase) }, apply: { writes.append($0) })
        XCTAssertTrue(restored)
        XCTAssertEqual(writes, [true, true])
    }

    @MainActor func testInconclusiveNotificationDuringSyncDoesNotDiscardTheRestore() async throws {
        let rod = RodEntitlement()
        let pending = record(5, at: 50)
        var writes: [Bool] = []
        let restored = try await rod.refresh(sync: {
            let early = try await rod.refresh(event: pending, read: { .empty }, apply: { writes.append($0) })
            XCTAssertFalse(early)
        }, read: { .empty }, apply: { writes.append($0) })
        XCTAssertTrue(restored)
        XCTAssertEqual(writes, [false])
    }

    @MainActor func testFailedRestoreDoesNotDiscardAnInFlightPurchase() async throws {
        enum Failure: Error { case offline }
        let rod = RodEntitlement()
        let purchase = record(4, at: 40)
        var writes: [Bool] = []
        let delivered = try await rod.refresh(event: purchase, read: {
            _ = try? await rod.refresh(sync: { throw Failure.offline }, read: { .empty }, apply: { writes.append($0) })
            return .verified(purchase)
        }, apply: { writes.append($0) })
        XCTAssertTrue(delivered)
        XCTAssertEqual(writes, [true])
    }

    @MainActor func testLaunchModeWithoutDependingOnHostFlags() {
        XCTAssertEqual(StoreMode(arguments: [], testHost: false), .live)
        XCTAssertEqual(StoreMode(arguments: [], testHost: true), .isolated)
        for flag in ["-reset", "-demowin", "-unlockall"] {
            XCTAssertEqual(StoreMode(arguments: [flag], testHost: false), .isolated)
        }
        #if DEBUG
        XCTAssertEqual(StoreMode(arguments: ["-reset", "-demoitems"], testHost: false), .demo)
        #endif
    }

    @MainActor func testHostAndDemoNeverUsePersistentInventoryOrStoreKit() async throws {
        guard StoreMode.isTestHost else { return XCTFail("XCTest host not detected") }
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        let run = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            prefs.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: run)
        }
        prefs.set(true, forKey: "item.goldRod")
        prefs.set(["77"], forKey: "item.granted")
        for item in Item.allCases { prefs.set(9, forKey: "item.\(item.rawValue)") }
        let pack = try XCTUnwrap(Store.packs.first)
        let launches: [[String]] = [[], ["-reset"], ["-demowin"], ["-unlockall"], ["-demoitems", "-reset"]]
        for args in launches {
            let store = Store(defaults: prefs, arguments: args)
            #if DEBUG
            let demo = args.contains("-demoitems")
            #else
            let demo = false
            #endif
            XCTAssertFalse(store.hasGoldRod)
            XCTAssertEqual(store.price(pack), demo ? pack.base : "…")
            for item in Item.allCases {
                XCTAssertEqual(store.count(item), demo ? 3 : 0)
                if demo {
                    try store.use(item, saving: Data([1]), to: run)
                } else {
                    XCTAssertThrowsError(try store.use(item, saving: Data([2]), to: run))
                }
                XCTAssertEqual(store.count(item), demo ? 2 : 0)
                XCTAssertEqual(prefs.integer(forKey: "item.\(item.rawValue)"), 9)
            }
            await store.buy(pack)
            await store.restore()
            XCTAssertTrue(store.products.isEmpty)
            XCTAssertFalse(store.transacting)
            XCTAssertNil(store.problem)
            XCTAssertTrue(prefs.bool(forKey: "item.goldRod"))
            XCTAssertEqual(prefs.stringArray(forKey: "item.granted"), ["77"])
        }
    }
}
