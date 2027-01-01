import StoreKit
import SwiftUI

enum Item: String, CaseIterable {
    case extraCast, redraft, coinPurse, revive
}

struct Pack: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let base: String
    let grants: [Item: Int]
}

enum StoreMode: Equatable {
    case live, isolated, demo

    static var isTestHost: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil || NSClassFromString("XCTestCase") != nil
    }

    init(arguments: [String], testHost: Bool) {
        #if DEBUG
        if arguments.contains("-demoitems") { self = .demo; return }
        #endif
        let isolated = arguments.contains { ["-reset", "-demowin", "-unlockall", "-demoitems"].contains($0) }
        self = testHost || isolated ? .isolated : .live
    }
}

@MainActor
final class RodEntitlement {
    struct Record: Equatable {
        let id: UInt64
        let purchased: Date
        let revoked: Bool

        func predates(_ other: Record) -> Bool {
            if id == other.id { return !revoked && other.revoked }
            if purchased != other.purchased { return purchased < other.purchased }
            return revoked && !other.revoked
        }
    }

    enum Snapshot {
        case verified(Record), empty, unverified
    }
    typealias Sync = @MainActor () async throws -> Void
    private var reads = 0
    private var settled = 0
    private var newest: Record?
    private var confirmed: Record?

    func refresh(event: Record? = nil, sync: Sync? = nil,
                 onUnverifiedRestore: @MainActor () -> Void = {},
                 read: @MainActor () async -> Snapshot,
                 apply: @MainActor (Bool) -> Void) async throws -> Bool {
        try Task.checkCancellation()
        if let event {
            if let newest, event.predates(newest) {
                guard newest.revoked, !event.revoked, event.id != newest.id else { return confirmed == newest }
            } else {
                newest = event
            }
        }
        if let sync {
            try await sync()
            try Task.checkCancellation()
        }
        reads += 1
        let order = reads
        let snapshot = await read()
        try Task.checkCancellation()
        guard order > settled else { return false }
        switch snapshot {
        case .verified(let record):
            if let event, record.revoked, record.id != event.id { return false }
            if sync == nil, let newest, record.predates(newest), record.revoked || record.id == newest.id {
                return false
            }
            newest = record
            confirmed = record
            apply(!record.revoked)
        case .empty where sync != nil:
            newest = nil
            confirmed = nil
            apply(false)
        case .unverified where sync != nil:
            onUnverifiedRestore()
            return false
        case .unverified, .empty:
            return false
        }
        settled = order
        return true
    }
}

@MainActor
final class Store: ObservableObject {
    static let prefix = "com.hgsldswk.reelluck."
    static let goldRod = prefix + "goldrod"
    static let packs: [Pack] = [
        Pack(id: prefix + "casts5", title: "Extra Casts ×5", detail: "One more cast when a tide runs out.",
             icon: "worm", base: "$0.99", grants: [.extraCast: 5]),
        Pack(id: prefix + "redraw10", title: "Redraws ×10", detail: "Random refresh. Choices may repeat.",
             icon: "reroll", base: "$0.99", grants: [.redraft: 10]),
        Pack(id: prefix + "purse5", title: "Coin Purses ×5", detail: "+10 coins at the bait shop.",
             icon: "coin", base: "$0.99", grants: [.coinPurse: 5]),
        Pack(id: prefix + "revive3", title: "Revives ×3", detail: "Retry once per tide. Fish return to the pond.",
             icon: "bottle", base: "$1.99", grants: [.revive: 3]),
        Pack(id: prefix + "captain", title: "Captain's Chest", detail: "20 casts, 40 redraws, 20 purses, 12 revives.",
             icon: "wreck", base: "$4.99", grants: [.extraCast: 20, .redraft: 40, .coinPurse: 20, .revive: 12]),
        Pack(id: goldRod, title: "Golden Rod", detail: "Permanent: gold cast button. One free refresh per tide with choices.",
             icon: "double", base: "$2.99", grants: [:]),
    ]

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var counts: [Item: Int] = [:]
    @Published private(set) var hasGoldRod = false
    @Published private(set) var transacting = false
    @Published var problem: String?

    private let demo: Bool
    private let defaults: UserDefaults?
    private let ledger: ConsumableLedger?
    private var needsSettlement = false
    private let rod = RodEntitlement()
    private var updates: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, arguments: [String] = ProcessInfo.processInfo.arguments) {
        let mode = StoreMode(arguments: arguments, testHost: StoreMode.isTestHost)
        demo = mode == .demo
        self.defaults = mode == .live ? defaults : nil
        ledger = mode == .live ? ConsumableLedger(url: Meta.runDirectory.appendingPathComponent("purchases.json"),
                                                  defaults: defaults) : nil
        guard let ledger else {
            for item in Item.allCases { counts[item] = demo ? 3 : 0 }
            return
        }
        loadInventory()
        hasGoldRod = defaults.bool(forKey: "item.goldRod")
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self, !Task.isCancelled else { return }
                await self.handle(result)
            }
        }
        Task { [weak self] in await self?.load() }
    }

    deinit { updates?.cancel() }

    #if DEBUG
    init(testLedger: ConsumableLedger, goldRod: Bool = false) {
        precondition(StoreMode.isTestHost && testLedger.defaults !== UserDefaults.standard)
        precondition(testLedger.runURL.deletingLastPathComponent().standardizedFileURL.path != Meta.runDirectory.standardizedFileURL.path)
        demo = false
        defaults = nil
        ledger = testLedger
        loadInventory()
        hasGoldRod = goldRod
    }
    #endif

    private func loadInventory() {
        guard let ledger else { return }
        do { counts = try ledger.read().counts }
        catch {
            needsSettlement = true
            problem = loc("The store isn't available right now. Try again later.")
        }
    }

    func count(_ item: Item) -> Int { counts[item] ?? 0 }

    func settleBeforeRunChange() throws {
        guard needsSettlement, let ledger else { return }
        do {
            let recovered = try ledger.read()
            if counts != recovered.counts { counts = recovered.counts }
        } catch is DecodingError {
            quarantineInventory()
        } catch ConsumableLedger.Failure.invalidInventory {
            quarantineInventory()
        }
        needsSettlement = false
    }

    private func quarantineInventory() {
        counts = [:]
        problem = loc("The store isn't available right now. Try again later.")
    }

    func use(_ item: Item, saving run: Data, to url: URL) throws {
        if let ledger {
            guard url.standardizedFileURL == ledger.runURL.standardizedFileURL else {
                throw ConsumableLedger.Failure.invalidInventory
            }
            needsSettlement = true
            counts = try ledger.spend(item, saving: run).counts
        } else {
            guard demo, count(item) > 0 else { throw ConsumableLedger.Failure.empty }
            try run.write(to: url, options: .atomic)
            counts[item] = count(item) - 1
        }
    }

    func price(_ pack: Pack) -> String {
        products[pack.id]?.displayPrice ?? (demo ? pack.base : "…")
    }

    private func load() async {
        guard defaults != nil, !Task.isCancelled else { return }
        await refreshRod()
        await loadProducts()
        guard !Task.isCancelled else { return }
        for await result in StoreKit.Transaction.unfinished {
            guard !Task.isCancelled else { return }
            await handle(result)
        }
    }

    private func loadProducts() async {
        guard defaults != nil, !Task.isCancelled else { return }
        let list = (try? await Product.products(for: Self.packs.map(\.id))) ?? []
        guard !Task.isCancelled else { return }
        products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    func buy(_ pack: Pack) async {
        guard defaults != nil, !Task.isCancelled, !transacting, pack.id != Self.goldRod || !hasGoldRod else { return }
        if pack.id != Self.goldRod, let ledger {
            do { counts = try ledger.read().counts }
            catch { problem = loc("The store isn't available right now. Try again later."); return }
        }
        transacting = true
        defer { transacting = false }
        guard let product = products[pack.id] else {
            problem = loc("The store isn't available right now. Try again later.")
            await loadProducts()
            return
        }
        do {
            if case .success(let result) = try await product.purchase() { await handle(result) }
        } catch {
            if !Task.isCancelled { problem = loc("The purchase didn't go through.") }
        }
    }

    func restore() async {
        guard defaults != nil, !Task.isCancelled, !transacting else { return }
        transacting = true
        defer { transacting = false }
        await refreshRod(sync: { try await AppStore.sync() })
    }

    private static func rodRecord(_ transaction: StoreKit.Transaction) -> RodEntitlement.Record {
        .init(id: transaction.id, purchased: transaction.purchaseDate, revoked: transaction.revocationDate != nil)
    }

    static func rodSnapshot() async -> RodEntitlement.Snapshot {
        let current = await StoreKit.Transaction.currentEntitlement(for: goldRod)
        let result: VerificationResult<StoreKit.Transaction>
        if let current {
            result = current
        } else {
            guard !Task.isCancelled, let latest = await StoreKit.Transaction.latest(for: goldRod) else { return .empty }
            result = latest
        }
        guard case .verified(let transaction) = result, transaction.productID == goldRod,
              transaction.productType == .nonConsumable else { return .unverified }
        if current == nil && transaction.revocationDate == nil { return .empty }
        return .verified(rodRecord(transaction))
    }

    @discardableResult
    private func refreshRod(event: RodEntitlement.Record? = nil, sync: RodEntitlement.Sync? = nil) async -> Bool {
        guard let defaults else { return false }
        do {
            return try await rod.refresh(event: event, sync: sync, onUnverifiedRestore: {
                if self.problem == nil { self.problem = loc("The store isn't available right now. Try again later.") }
            }, read: { await Self.rodSnapshot() }) { owned in
                defaults.set(owned, forKey: "item.goldRod")
                self.hasGoldRod = owned
            }
        } catch StoreKitError.userCancelled { return false }
        catch is CancellationError { return false }
        catch {
            if !Task.isCancelled { problem = loc("The store isn't available right now. Try again later.") }
            return false
        }
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard let ledger, !Task.isCancelled, case .verified(let transaction) = result,
              let pack = Self.packs.first(where: { $0.id == transaction.productID }) else { return }
        if pack.id == Self.goldRod {
            guard transaction.productType == .nonConsumable,
                  await refreshRod(event: Self.rodRecord(transaction)) else { return }
        } else {
            guard transaction.productType == .consumable else { return }
            do {
                counts = try ledger.deliver(id: transaction.id, product: pack.id,
                                            quantity: transaction.purchasedQuantity,
                                            revoked: transaction.revocationDate != nil).counts
            } catch {
                problem = loc("The store isn't available right now. Try again later.")
                return
            }
        }
        await transaction.finish()
    }
}

struct ItemButton: View {
    let item: Item
    let title: String
    let action: () -> Void
    @EnvironmentObject var store: Store

    var body: some View {
        WoodButton(title: store.count(item) > 0 ? "\(title) ×\(store.count(item))" : "\(title) 🛒", action: action)
            .accessibilityIdentifier("item.\(item.rawValue)")
    }
}

struct TackleShop: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    Text(loc("TACKLE SHOP")).font(Art.pixel(24)).foregroundStyle(Art.paper)
                    Spacer()
                    if store.transacting { ProgressView().tint(Art.paper) }
                    Button { dismiss() } label: { Text("✕").font(Art.pixel(22)).foregroundStyle(Art.paper).frame(width: 44, height: 44) }
                        .accessibilityIdentifier("tackle.close")
                }
                ScrollView {
                    VStack(spacing: 10) {
                        Text(loc("Refresh odds per piece: choices ÷ eligible types. Still Lake: 3/24. Other waters: 3/29. Lv 8: −1 choice. Active Wide Net: +1. Owned unique pieces are excluded (0%). Preview before use. No choices, no refresh."))
                            .font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(Art.paper).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Art.ink).accessibilityIdentifier("tackle.refreshOdds")
                        ForEach(Store.packs) { pack in row(pack) }
                    }
                }
                .accessibilityIdentifier("tackle.packs")
                Text(loc("Items used in a run add a ✨ to its score, so shared codes stay fair."))
                    .font(.system(size: 12)).foregroundStyle(Art.paper).multilineTextAlignment(.center)
                Button(loc("Restore purchases")) { Task { await store.restore() } }
                    .font(Art.pixel(13)).foregroundStyle(Art.paper)
                    .disabled(store.transacting)
                    .accessibilityIdentifier("tackle.restore")
            }
            .padding(18)
        }
        .alert(store.problem ?? "", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button(loc("OK")) {}
        }
    }

    private func row(_ pack: Pack) -> some View {
        let owned = pack.id == Store.goldRod && store.hasGoldRod
        return HStack(spacing: 10) {
            SymbolIcon(kind: pack.icon, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(loc(pack.title)).font(Art.pixel(15))
                Text(loc(pack.detail)).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button { Task { await store.buy(pack) } } label: {
                Text(owned ? loc("OWNED") : store.price(pack)).font(Art.pixel(14)).foregroundStyle(Art.paper)
                    .padding(.horizontal, 10).frame(minWidth: 72, minHeight: 40)
                    .background(owned ? Art.wood : Art.plank)
                    .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 3))
            }
            .buttonStyle(Squash())
            .disabled(owned || store.transacting)
            .accessibilityIdentifier("tackle.buy.\(pack.id.dropFirst(Store.prefix.count))")
        }
        .foregroundStyle(.black).padding(10)
        .background(pack.id == Store.goldRod || pack.id.hasSuffix("captain") ? Color(red: 0.99, green: 0.87, blue: 0.52) : Art.paper)
        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
    }
}
