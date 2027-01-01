import SwiftUI
import ReelLuckEngine

struct SpotPicker: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var spot = Meta().lastSpot
    @State private var level = Meta().lastDifficulty
    private let icons = ["king", "b_taimen", "b_leviathan", "b_abyssangler"]

    var body: some View {
        let meta = Meta()
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(loc("PICK YOUR WATER")).font(Art.pixel(22)).foregroundStyle(Art.paper)
                    Spacer()
                    Button { dismiss() } label: { Text("✕").font(Art.pixel(22)).foregroundStyle(Art.paper).frame(width: 44, height: 44) }
                        .accessibilityIdentifier("spot.close")
                }
                ForEach(0..<4, id: \.self) { n in card(n, meta: meta) }
                HStack(spacing: 14) {
                    WoodButton(title: "−") { level = max(0, level - 1) }.frame(width: 60)
                        .accessibilityIdentifier("spot.easier")
                    VStack(spacing: 2) {
                        Text(locf("Lv %d", level + 1)).font(Art.pixel(20))
                        Text(Catalog.difficulty(level)).font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(Art.paper).frame(maxWidth: .infinity)
                    WoodButton(title: "+") { level = min(meta.topDifficulty(spot), level + 1) }.frame(width: 60)
                        .accessibilityIdentifier("spot.harder")
                }
                Spacer(minLength: 0)
                WoodButton(title: loc("Cast off"), big: true) {
                    meta.lastSpot = spot
                    meta.lastDifficulty = level
                    dismiss()
                    model.newRun(spot: spot, difficulty: level)
                }
                .accessibilityIdentifier("spot.go")
            }
            .padding(18)
        }
        .onAppear {
            if !meta.spotOpen(spot) { spot = 0 }
            level = min(level, meta.topDifficulty(spot))
        }
    }

    private func card(_ n: Int, meta: Meta) -> some View {
        let open = meta.spotOpen(n)
        let wins = meta.wins(n)
        return Button {
            spot = n
            level = min(level, meta.topDifficulty(n))
        } label: {
            HStack(spacing: 10) {
                SymbolIcon(kind: open ? icons[n] : "tile_lock", size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Catalog.spot(n)).font(Art.pixel(16))
                    Text(!open ? locf("Win %@ to open", Catalog.spot(n - 1))
                         : wins > 0 ? locf("Best: Lv %d", wins) : loc("Not won yet"))
                        .font(.system(size: 12, weight: .semibold))
                }
                Spacer()
            }
            .foregroundStyle(.black).padding(10)
            .background(spot == n ? Color.yellow : Art.paper)
            .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
            .opacity(open ? 1 : 0.55)
        }
        .buttonStyle(Squash())
        .disabled(!open)
        .accessibilityIdentifier("spot.\(n)")
    }
}

struct CharmCard: View {
    let charm: CharmRule
    var cost: Int?

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Rectangle().fill(charm.rarity == 3 ? Art.brass : charm.rarity == 2 ? Art.tint("blue") : Art.plank)
                SymbolIcon(kind: charm.id, size: 42)
            }
            .frame(width: 54, height: 54)
            .overlay(Rectangle().strokeBorder(charm.rarity == 3 ? Color.yellow : Art.brass, lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(Catalog.name(charm.id)).font(Art.pixel(14))
                    Spacer()
                    if let cost { CoinLabel(value: cost, size: 12) }
                }
                Text(Catalog.charm(charm)).font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Art.paper)
    }
}

struct CharmPickView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let s = model.state, let rules = model.game?.rules {
            ScrollView {
                VStack(spacing: 12) {
                    Text(loc("TIDE CLEARED!")).font(Art.pixel(26)).foregroundStyle(.yellow)
                        .shadow(color: .black, radius: 0, x: 3, y: 3).padding(.top, 20)
                    if let bill = model.lastBill {
                        HStack(spacing: 4) {
                            Text(locf("Orders %+d", bill.net) + "  ·  " + locf("Fish sold +%d", bill.sales))
                            SymbolIcon(kind: "coin", size: 18)
                        }
                        .font(Art.pixel(14)).foregroundStyle(Art.paper)
                    }
                    Text(loc("PICK A CHARM")).font(Art.pixel(18)).foregroundStyle(Art.paper)
                        .accessibilityIdentifier("charm.title")
                    ForEach(Array(s.charmOffer.enumerated()), id: \.element) { i, key in
                        if let charm = rules.charm(key) {
                            Button { model.pickCharm(key) } label: { CharmCard(charm: charm) }
                                .buttonStyle(Squash())
                                .modifier(Rise(delay: 0.1 + Double(i) * 0.1))
                                .accessibilityIdentifier("charm.card.\(key)")
                        }
                    }
                    WoodButton(title: loc("Skip")) { model.pickCharm(nil) }.accessibilityIdentifier("charm.skip")
                }
                .padding(18)
            }
        }
    }
}

struct CharmBar: View {
    let charms: [String]
    @State private var open = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(charms, id: \.self) { SymbolIcon(kind: $0, size: 28) }
            }
            .padding(.horizontal, 8)
        }
        .frame(height: 36)
        .background(.black.opacity(0.35))
        .contentShape(Rectangle())
        .onTapGesture { open = true }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("table.charms")
        .sheet(isPresented: $open) { CharmList(charms: charms) }
    }
}

struct CharmList: View {
    let charms: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                Text(locf("MY CHARMS (%d)", charms.count)).font(Art.pixel(20)).foregroundStyle(Art.paper)
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(charms, id: \.self) { key in
                            if let charm = Catalog.rules?.charm(key) { CharmCard(charm: charm) }
                        }
                    }
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("charms.close")
            }
            .padding(18)
        }
    }
}

struct RodBar: View {
    @ObservedObject var model: GameModel
    var alongsideNet = false

    var body: some View {
        if let s = model.state, let game = model.game {
            HStack(spacing: 8) {
                ForEach(s.rods, id: \.self) { rod in
                    let usable = game.canUse(rod) && !model.busy
                    Button { model.tapRod(rod) } label: {
                        HStack(spacing: 4) {
                            SymbolIcon(kind: rod.rawValue, size: 30)
                            Text(Catalog.name(rod.rawValue)).font(Art.pixel(11)).lineLimit(2).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: alongsideNet ? 48 : 42)
                        .background(model.rodMode == rod ? Color.yellow : Art.paper)
                        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
                        .opacity(usable ? 1 : 0.45)
                    }
                    .buttonStyle(Squash())
                    .disabled(!usable)
                    .accessibilityIdentifier("rod.\(rod.rawValue)")
                }
            }
        }
    }
}

struct BossBanner: View {
    let key: String
    let mod: BossMod

    var body: some View {
        HStack(spacing: 8) {
            SymbolIcon(kind: key, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(locf("BOSS: %@", Catalog.name(key))).font(Art.pixel(13))
                Text(Catalog.boss(mod)).font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(8)
        .background(Color(red: 0.62, green: 0.16, blue: 0.14))
        .overlay(Rectangle().strokeBorder(Color.yellow, lineWidth: 3))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("table.boss")
    }
}

struct PondSection: View {
    @ObservedObject var model: GameModel
    @State private var chosen: String?

    var body: some View {
        if let s = model.state, let game = model.game {
            let groups = Dictionary(grouping: s.pond, by: \.kind)
            let fee = game.flag("releaseFree") > 0 ? 0 : game.rules.releaseCost
            VStack(alignment: .leading, spacing: 8) {
                Text(locf("MY POND (%d) · tap to let go", s.pond.count)).font(Art.pixel(13)).foregroundStyle(Art.paper)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(groups.keys.sorted(), id: \.self) { kind in
                        Button { chosen = kind } label: {
                            VStack(spacing: 0) {
                                SymbolIcon(kind: kind, size: 32)
                                Text("×\(groups[kind]?.count ?? 0)").font(Art.pixel(11))
                            }
                            .foregroundStyle(.black).frame(maxWidth: .infinity).padding(.vertical, 4).background(Art.paper)
                        }
                        .buttonStyle(Squash())
                        .accessibilityIdentifier("pond.\(kind)")
                    }
                }
            }
            .confirmationDialog(chosen.map(Catalog.name) ?? "", isPresented: Binding(
                get: { chosen != nil }, set: { if !$0 { chosen = nil } }), titleVisibility: .visible) {
                if let kind = chosen, let piece = groups[kind]?.first {
                    Button(locf("Let one go (−%d coins)", fee), role: .destructive) { model.release(piece.id) }
                        .disabled(s.coins < fee)
                    if let trade = game.exchangeCandidates.first(where: { $0.kind == kind }) {
                        Button(locf("Trade for %@", Catalog.name(game.rules.exchange))) { model.exchange(trade.id) }
                    }
                }
            } message: {
                if let kind = chosen, let rule = game.rules.symbol(kind) { Text(Catalog.effect(rule)) }
            }
        }
    }
}
