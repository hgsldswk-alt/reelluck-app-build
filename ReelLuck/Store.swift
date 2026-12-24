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

@MainActor
final class Store: ObservableObject {
    static let prefix = "com.hgsldswk.reelluck."
    static let goldRod = prefix + "goldrod"
    static let packs: [Pack] = [
        Pack(id: prefix + "casts5", title: "Extra Casts ×5", detail: "One more cast when a tide runs out.",
             icon: "worm", base: "$0.99", grants: [.extraCast: 5]),
        Pack(id: prefix + "redraw10", title: "Redraws ×10", detail: "Swap the three free pieces for new ones.",
             icon: "reroll", base: "$0.99", grants: [.redraft: 10]),
        Pack(id: prefix + "purse5", title: "Coin Purses ×5", detail: "+10 coins at the bait shop.",
             icon: "coin", base: "$0.99", grants: [.coinPurse: 5]),
        Pack(id: prefix + "revive3", title: "Revives ×3", detail: "Line snapped? Keep your catch and try the tide again.",
             icon: "bottle", base: "$1.99", grants: [.revive: 3]),
        Pack(id: prefix + "captain", title: "Captain's Chest", detail: "20 casts, 40 redraws, 20 purses, 12 revives.",
             icon: "wreck", base: "$4.99", grants: [.extraCast: 20, .redraft: 40, .coinPurse: 20, .revive: 12]),
        Pack(id: goldRod, title: "Golden Rod", detail: "Forever: one free redraw every tide, golden cast.",
             icon: "double", base: "$2.99", grants: [:]),
    ]

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var counts: [Item: Int] = [:]
    @Published private(set) var hasGoldRod = false
    @Published var problem: String?

    let demo = ProcessInfo.processInfo.arguments.contains("-demoitems")
    private let defaults: UserDefaults
    private var updates: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for item in Item.allCases {
            counts[item] = demo ? 3 : defaults.integer(forKey: "item.\(item.rawValue)")
        }
        hasGoldRod = defaults.bool(forKey: "item.goldRod")
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { await load() }
    }

    func count(_ item: Item) -> Int { counts[item] ?? 0 }

    private func add(_ item: Item, _ n: Int) {
        counts[item] = count(item) + n
        if !demo { defaults.set(count(item), forKey: "item.\(item.rawValue)") }
    }

    func use(_ item: Item) {
        if count(item) > 0 { add(item, -1) }
    }

    func price(_ pack: Pack) -> String {
        products[pack.id]?.displayPrice ?? (demo ? pack.base : "…")
    }

    func load() async {
        let list = (try? await Product.products(for: Self.packs.map(\.id))) ?? []
        products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        for await result in StoreKit.Transaction.unfinished { await handle(result) }
        for await result in StoreKit.Transaction.currentEntitlements { await handle(result) }
    }

    func buy(_ pack: Pack) async {
        guard let product = products[pack.id] else {
            problem = loc("The store isn't available right now. Try again later.")
            await load()
            return
        }
        do {
            if case .success(let result) = try await product.purchase() { await handle(result) }
        } catch {
            problem = loc("The purchase didn't go through.")
        }
    }

    func restore() async {
        try? await AppStore.sync()
        for await result in StoreKit.Transaction.currentEntitlements { await handle(result) }
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == Self.goldRod {
            hasGoldRod = transaction.revocationDate == nil
            defaults.set(hasGoldRod, forKey: "item.goldRod")
        } else if let pack = Self.packs.first(where: { $0.id == transaction.productID }), transaction.revocationDate == nil {
            var granted = defaults.stringArray(forKey: "item.granted") ?? []
            let key = String(transaction.id)
            if !granted.contains(key) {
                for (item, n) in pack.grants { add(item, n) }
                granted.append(key)
                defaults.set(granted, forKey: "item.granted")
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
                    Button { dismiss() } label: { Text("✕").font(Art.pixel(22)).foregroundStyle(Art.paper).frame(width: 44, height: 44) }
                        .accessibilityIdentifier("tackle.close")
                }
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Store.packs) { pack in row(pack) }
                    }
                }
                Text(loc("Items used in a run add a ✨ to its score, so shared codes stay fair."))
                    .font(.system(size: 12)).foregroundStyle(Art.paper).multilineTextAlignment(.center)
                Button(loc("Restore purchases")) { Task { await store.restore() } }
                    .font(Art.pixel(13)).foregroundStyle(Art.paper)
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
            .disabled(owned)
            .accessibilityIdentifier("tackle.buy.\(pack.id.dropFirst(Store.prefix.count))")
        }
        .foregroundStyle(.black).padding(10)
        .background(pack.id == Store.goldRod || pack.id.hasSuffix("captain") ? Color(red: 0.99, green: 0.87, blue: 0.52) : Art.paper)
        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
    }
}
