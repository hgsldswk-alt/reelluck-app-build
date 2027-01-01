import StoreKit
import SwiftUI
import ReelLuckEngine

enum Art {
    static func tint(_ color: String) -> Color {
        switch color {
        case "red": return Color(red: 0.89, green: 0.34, blue: 0.24)
        case "blue": return Color(red: 0.23, green: 0.53, blue: 0.78)
        case "gold": return Color(red: 0.94, green: 0.71, blue: 0.16)
        case "wild": return Color(red: 0.20, green: 0.60, blue: 0.50)
        default: return Color(red: 0.36, green: 0.30, blue: 0.24)
        }
    }

    static let dusk = LinearGradient(colors: [Color(red: 0.98, green: 0.62, blue: 0.33), Color(red: 0.42, green: 0.23, blue: 0.43),
                                              Color(red: 0.07, green: 0.14, blue: 0.22)], startPoint: .top, endPoint: .bottom)
    static let ink = Color(red: 0.035, green: 0.17, blue: 0.25)
    static let foam = Color(red: 0.54, green: 0.94, blue: 0.84)
    static let wood = Color(red: 0.45, green: 0.29, blue: 0.17)
    static let plank = Color(red: 0.62, green: 0.42, blue: 0.24)
    static let paper = Color(red: 0.96, green: 0.90, blue: 0.76)
    static let brass = Color(red: 0.80, green: 0.61, blue: 0.25)
    static func pixel(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .monospaced) }
}

struct WoodButton: View {
    let title: String
    var big = false
    var gold = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(Art.pixel(big ? 22 : 16))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 6)
                .foregroundStyle(Art.paper)
                .frame(maxWidth: .infinity, minHeight: big ? 60 : 48)
                .background(gold ? Art.brass : Art.plank)
                .overlay(Rectangle().strokeBorder(gold ? Color.yellow : Art.wood, lineWidth: 4))
                .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4)
        }
        .buttonStyle(Squash())
    }
}

struct Squash: ButtonStyle {
    @Environment(\.pondReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed && !reduceMotion ? 1.06 : 1, y: configuration.isPressed && !reduceMotion ? 0.88 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.45), value: configuration.isPressed)
    }
}

struct RootView: View {
    @StateObject private var store = Store()
    var body: some View { RunRoot(store: store) }
}

private struct RunRoot: View {
    @Environment(\.pondReduceMotion) private var reduceMotion
    @StateObject private var model: GameModel
    @ObservedObject var store: Store

    init(store: Store) {
        self.store = store
        _model = StateObject(wrappedValue: GameModel(beforeRunChange: { try store.settleBeforeRunChange() }))
    }

    var body: some View {
        ZStack {
            Art.dusk.ignoresSafeArea()
            Color.clear.overlay(Image("bg_dock").interpolation(.none).resizable().scaledToFill())
                .overlay(Color.black.opacity(0.18)).clipped().ignoresSafeArea().accessibilityHidden(true)
            if let state = model.state {
                switch state.phase {
                case .ready, .board: TableView(model: model)
                case .draft:
                    TableView(model: model).allowsHitTesting(false).accessibilityHidden(true)
                    DraftView(model: model)
                case .charm: CharmPickView(model: model)
                case .shop: ShopView(model: model)
                case .won, .lost: ResultView(model: model)
                }
            } else {
                HomeView(model: model)
            }
        }
        .overlay(alignment: .top) {
            if let trophy = model.trophy {
                let fishing = model.state?.phase == .ready || model.state?.phase == .board
                TrophyToast(trophy: trophy)
                    .padding(.top, fishing ? 124 : 6)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: model.trophy)
        .onChange(of: reduceMotion, initial: true) { _, enabled in model.setReduceMotion(enabled) }
        .sheet(isPresented: $model.showShop) { TackleShop().environmentObject(store) }
        .alert(loc("Could not start a run."), isPresented: $model.startFailed) { Button(loc("OK"), role: .cancel) {} }
        .alert(model.moveError ?? "", isPresented: Binding(get: { model.moveError != nil }, set: { if !$0 { model.moveError = nil } })) {
            Button(loc("OK"), role: .cancel) {}
        }
        .environmentObject(store)
    }
}

struct HomeView: View {
    @ObservedObject var model: GameModel
    @State private var code = ""
    @State private var codeFailed = false
    @State private var imported: String?
    @State private var showBook = false
    @State private var showSpots = false
    @State private var showChallenges = false
    @State private var showTrophies = false

    private func playShared(_ text: String) -> Bool {
        guard model.newRun(code: text) else { return model.startFailed }
        if let code = model.state?.code, code.version != 5 { Meta().keep(code.text, name: loc("Friend's challenge")) }
        return true
    }

    var body: some View {
        let meta = Meta()
        let streak = meta.streak()
        let known = meta.seen.union(meta.caught).intersection(Book.all).count
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                SymbolIcon(kind: "king", size: 56)
                Text(verbatim: "PondQuest").font(Art.pixel(34))
                    .lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(Art.paper)
            }
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(Art.wood, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Art.brass, lineWidth: 4))
            .shadow(color: .black.opacity(0.42), radius: 0, x: 0, y: 5)
            .accessibilityElement(children: .ignore).accessibilityLabel("PondQuest")
            Spacer()
            WoodButton(title: loc("Cast off"), big: true) {
                if meta.hasChoice { showSpots = true } else { model.newRun(spot: 0, difficulty: 0) }
            }
            .accessibilityIdentifier("home.start")
            WoodButton(title: streak > 0 ? loc("Daily catch") + " 🔥\(streak)" : loc("Daily catch")) { model.dailyRun() }
                .accessibilityIdentifier("home.daily")
            HStack(spacing: 10) {
                WoodButton(title: locf("Challenges %1$d/%2$d", meta.challengesWon.count, Challenges.all.count)) {
                    showChallenges = true
                }
                .accessibilityIdentifier("home.challenges")
                WoodButton(title: loc("Trophies")) { showTrophies = true }.accessibilityIdentifier("home.trophies")
            }
            HStack(spacing: 10) {
                WoodButton(title: locf("Fish book %1$d/%2$d", known, Book.all.count)) { showBook = true }
                    .accessibilityIdentifier("home.book")
                WoodButton(title: loc("Tackle shop")) { model.showShop = true }.accessibilityIdentifier("home.tackle")
            }
            HStack {
                TextField(loc("Code"), text: $code).font(Art.pixel(18)).textInputAutocapitalization(.characters)
                    .padding(10).background(Art.paper).foregroundStyle(.black)
                    .accessibilityIdentifier("home.code")
                Button {
                    let text = UIPasteboard.general.string ?? ""
                    if let art = FishArt(shareText: text) {
                        Meta().keepArt(art)
                        imported = art.name
                        codeFailed = false
                    } else {
                        codeFailed = !Viral.codes(in: text).contains { playShared($0) }
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard").font(.system(size: 20, weight: .black))
                        .foregroundStyle(Art.paper).frame(width: 48, height: 48).background(Art.plank)
                }
                .accessibilityLabel(loc("Paste")).accessibilityIdentifier("home.paste")
                WoodButton(title: loc("Play code")) { codeFailed = !playShared(code) }.frame(width: 130)
            }
            if let imported {
                Text(locf("Your new fish: %@", imported)).font(Art.pixel(13)).foregroundStyle(.yellow)
                    .accessibilityIdentifier("home.imported")
            }
            if codeFailed {
                Text(loc("No valid code found.")).font(Art.pixel(13)).foregroundStyle(Art.paper)
            }
            Link(loc("Feedback"), destination: URL(string: "mailto:2522855586@qq.com")!)
                .font(Art.pixel(13)).foregroundStyle(Art.paper.opacity(0.85))
        }
        .padding(24)
        .sheet(isPresented: $showBook) { FishBook() }
        .sheet(isPresented: $showSpots) { SpotPicker(model: model) }
        .sheet(isPresented: $showChallenges) { ChallengeList(model: model) }
        .sheet(isPresented: $showTrophies) { TrophyList() }
    }
}

struct TableView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store
    @State private var showSonar = false

    var body: some View {
        GeometryReader { container in
            table(compact: container.size.height < 730)
        }
    }

    @ViewBuilder private func table(compact: Bool) -> some View {
        if let s = model.state, let game = model.game {
            VStack(spacing: compact ? 4 : 8) {
                let goal = TideGoal(game: game)
                GoalCard(goal: goal, coins: s.coins)
                ScrollView {
                    VStack(spacing: compact ? 4 : 7) {
                        if game.rules.version == 4 && s.tide >= game.rules.tides {
                            BossBanner(key: game.bossKey, mod: game.mods)
                        } else if let n = model.challengeIndex {
                            ChallengeBanner(index: n)
                        }
                        if !Meta().tutorialDone && !(s.phase == .ready && goal.met) {
                            TutorialHint(phase: s.phase, cast: s.cast)
                        }
                        OrdersRow(orders: s.orders, basket: s.basket, compact: compact && s.orders.count == 2)
                        if !s.charms.isEmpty { CharmBar(charms: s.charms) }
                        PondView(model: model)
                        BasketRow(basket: s.basket).spot("basket")
                        if let rod = model.rodMode {
                            Text(Catalog.rod(rod) + " — " + loc("tap a glowing square")).font(Art.pixel(12))
                                .foregroundStyle(.white).multilineTextAlignment(.center)
                        } else if let message = model.message {
                            Text(message).font(Art.pixel(12)).foregroundStyle(Art.paper)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier("table.scroll")
                actions(s, game: game, compact: compact).spot("button")
            }
            .fishingMotion(reveal: model.reveal, catchInfo: model.celebration)
            .padding(.horizontal, 12).padding(.vertical, compact ? 4 : 6)
            .sheet(isPresented: $showSonar) { SonarView(game: game) }
        }
    }

    @ViewBuilder private func actions(_ s: GameState, game: Game, compact: Bool) -> some View {
        let canFinish = model.canFinish
        let sideBySide = compact && s.phase == .board && s.rods.count == 1 && !canFinish
        let layout = sideBySide ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            RodBar(model: model, alongsideNet: sideBySide)
            if s.phase == .board {
                WoodButton(title: loc(model.selectedLine == nil ? "Choose a net" : "Haul in"), big: !sideBySide) {
                    model.collectSelected()
                }
                .disabled(model.selectedLine == nil || model.busy)
                .accessibilityIdentifier("table.collect")
            } else if s.phase == .ready && model.castsLeft > 0 {
                HStack(spacing: 8) {
                    Button { model.cast() } label: {
                        HStack(spacing: 10) {
                            SymbolIcon(kind: "hold", size: 36)
                            Text(loc("Cast")).font(Art.pixel(21))
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(Art.ink)
                        .background(store.hasGoldRod ? Color(red: 0.98, green: 0.82, blue: 0.43) : Art.foam, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(store.hasGoldRod ? Art.brass : Art.ink, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(loc("Cast")).accessibilityIdentifier("table.cast")
                    Button { showSonar = true } label: {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 22)).foregroundStyle(Art.foam)
                            .frame(width: 56, height: 56).background(Art.ink, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(loc("FISH SONAR")).accessibilityIdentifier("table.sonar")
                }
            } else if game.canExtraCast {
                ItemButton(item: .extraCast, title: loc("+1 cast")) { model.use(.extraCast, from: store) }
            }
            if canFinish {
                WoodButton(title: loc("Deliver orders")) { model.finish() }
                    .disabled(model.busy).accessibilityIdentifier("table.finish")
            }
        }
    }
}

struct OrdersRow: View {
    let orders: [Order]
    let basket: [Piece]
    var compact = false

    var body: some View {
        let fields = compact ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(spacing: 2))
        HStack(spacing: 8) {
            ForEach(Array(orders.enumerated()), id: \.offset) { _, order in
                let candidates = basket.filter(order.matches)
                let held = order.kind == .pair
                    ? (Dictionary(grouping: candidates, by: \.net).values.map(\.count).max() ?? 0)
                    : candidates.count
                let done = order.satisfied(by: basket)
                VStack(spacing: compact ? 0 : 2) {
                    fields {
                        SymbolIcon(kind: icon(order), size: compact ? 20 : 30)
                        Text(label(order)).font(Art.pixel(13))
                            .lineLimit(compact ? 1 : nil).minimumScaleFactor(compact ? 0.75 : 1)
                    }
                    fields {
                        Text("\(min(held, order.count))/\(order.count)").font(Art.pixel(compact ? 14 : 16))
                        if !done && order.kind != .pair && held > 0 && held == order.count - 1 {
                            Text(loc("1 MORE!") + "  +\(order.points)").font(Art.pixel(12)).foregroundStyle(.red)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        } else {
                            Text(done ? "✓ +\(order.points)" : "+\(order.points)").font(Art.pixel(12))
                        }
                    }
                }
                .foregroundStyle(.black)
                .padding(.horizontal, compact ? 6 : 0)
                .frame(maxWidth: .infinity).padding(.vertical, compact ? 4 : 8)
                .background(done ? Color(red: 0.74, green: 0.88, blue: 0.62) : Art.paper)
                .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 3))
            }
        }
    }

    private func icon(_ o: Order) -> String {
        switch o.kind {
        case .pair: return o.target
        case .size: return o.target == "3" ? "pike" : "carp"
        case .color: return o.target == "red" ? "minnow" : o.target == "blue" ? "perch" : "tench"
        }
    }

    private func label(_ o: Order) -> String {
        switch o.kind {
        case .color: return loc(o.target == "red" ? "RED" : o.target == "blue" ? "BLUE" : "GOLD")
        case .size: return locf("SIZE %@+", o.target)
        case .pair: return loc("PAIR")
        }
    }
}

struct BasketRow: View {
    let basket: [Piece]
    var body: some View {
        HStack {
            Text(loc("BASKET")).font(Art.pixel(12))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(basket) { SymbolIcon(kind: $0.kind, size: 24) }
                }
            }
            Spacer(minLength: 4)
            Text("\(basket.count)").font(Art.pixel(14)).accessibilityIdentifier("table.basketCount")
        }
        .foregroundStyle(Art.paper).padding(8).background(.black.opacity(0.35))
    }
}

struct ShopView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store
    @State private var newRod: String?

    private func describe(_ key: String, _ rules: Rules) -> String {
        if let rod = Rod(rawValue: key) { return Catalog.rod(rod) }
        return rules.symbol(key).map(Catalog.effect) ?? ""
    }
    var body: some View {
        if let s = model.state, let game = model.game {
            let rules = game.rules
            ScrollView {
                VStack(spacing: 14) {
                    if !Meta().tutorialDone { TutorialHint(phase: s.phase, cast: s.cast) }
                    if let bill = model.lastBill {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(loc("RECEIPT")).font(Art.pixel(18))
                            Text(locf("Orders %+d", bill.net)).font(Art.pixel(15))
                            HStack(spacing: 4) { Text(locf("Fish sold +%d", bill.sales)); SymbolIcon(kind: "coin", size: 18) }
                                .font(Art.pixel(15))
                        }
                        .foregroundStyle(.black).frame(maxWidth: .infinity, alignment: .leading).padding(14).background(Art.paper)
                        .accessibilityIdentifier("shop.receipt")
                    }
                    if rules.version == 4 && s.tide + 1 >= rules.tides {
                        let boss = game.boss(forTide: s.tide + 1)
                        BossBanner(key: boss, mod: rules.bossMods?[boss] ?? BossMod())
                    }
                    HStack { Text(loc("BAIT SHOP")).font(Art.pixel(20)); Spacer(); CoinLabel(value: s.coins, size: 18) }
                        .foregroundStyle(Art.paper)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(s.stock.keys.sorted(), id: \.self) { key in
                            let cost = game.price(of: key) ?? 0
                            let left = s.stock[key] ?? 0
                            Button {
                                if let rod = Rod(rawValue: key), s.rods.count >= rules.maxRods {
                                    newRod = rod.rawValue
                                } else {
                                    model.buy(key)
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    SymbolIcon(kind: key, size: 40)
                                    Text(Catalog.name(key)).font(Art.pixel(12))
                                    Text(describe(key, rules))
                                        .font(.system(size: 11)).lineLimit(3)
                                        .multilineTextAlignment(.center).padding(.horizontal, 4)
                                    HStack(spacing: 3) {
                                        CoinLabel(value: cost, size: 11)
                                        Text("· " + locf("%d left", left)).font(Art.pixel(11))
                                    }
                                }
                                .foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 96).background(Art.paper)
                                .opacity(left > 0 && s.coins >= cost ? 1 : 0.45)
                            }
                            .buttonStyle(.plain).disabled(left == 0 || s.coins < cost)
                            .accessibilityIdentifier("shop.buy.\(key)")
                        }
                    }
                    if !s.charmStock.isEmpty {
                        Text(loc("CHARMS")).font(Art.pixel(16)).foregroundStyle(Art.paper)
                        ForEach(s.charmStock, id: \.self) { key in
                            if let charm = rules.charm(key) {
                                let cost = game.price(of: key) ?? 0
                                Button { model.buyCharm(key) } label: { CharmCard(charm: charm, cost: cost) }
                                    .buttonStyle(Squash())
                                    .disabled(s.coins < cost).opacity(s.coins >= cost ? 1 : 0.5)
                                    .accessibilityIdentifier("shop.charm.\(key)")
                            }
                        }
                    }
                    ItemButton(item: .coinPurse, title: loc("+10 coins")) { model.use(.coinPurse, from: store) }
                    PondSection(model: model)
                    Text(loc("NEXT TIDE")).font(Art.pixel(14)).foregroundStyle(Art.paper)
                    OrdersRow(orders: s.upcoming, basket: [])
                    WoodButton(title: loc("Next tide"), big: true) { model.closeShop() }.accessibilityIdentifier("shop.close")
                }
                .padding(18)
            }
            .confirmationDialog(loc("Which rod should it replace?"), isPresented: Binding(
                get: { newRod != nil }, set: { if !$0 { newRod = nil } }), titleVisibility: .visible, presenting: newRod) { target in
                ForEach(s.rods, id: \.self) { old in
                    Button(Catalog.name(old.rawValue)) { model.buy(target, replacing: old) }
                }
            }
        }
    }
}

struct ResultView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store
    @Environment(\.requestReview) private var requestReview
    @State private var card: Image?

    var body: some View {
        if let s = model.state, let game = model.game {
            let score = s.passed > game.rules.tides
                ? locf("%1$d pts · %2$d endless tides", s.score, s.passed - game.rules.tides)
                : locf("%1$d pts · %2$d/%3$d tides", s.score, s.passed, game.rules.tides)
            GeometryReader { screen in
            ScrollView {
            VStack(spacing: 18) {
                Spacer()
                Text(loc(s.phase == .won ? "CAUGHT!" : "THE LINE SNAPPED")).font(Art.pixel(32)).foregroundStyle(Art.paper)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("result.title")
                if let n = model.challengeIndex, Challenges.all.indices.contains(n) {
                    Text(locf("Challenge %d", n + 1) + " · " + loc(Challenges.all[n].name))
                        .font(Art.pixel(16)).foregroundStyle(Art.paper).multilineTextAlignment(.center)
                }
                if game.rules.version == 4 {
                    Text("\(Catalog.spot(game.spot)) · " + locf("Lv %d", game.difficulty + 1))
                        .font(Art.pixel(16)).foregroundStyle(Art.paper)
                }
                Text(score + (s.itemsUsed > 0 ? " ✨" : "")).font(Art.pixel(20)).foregroundStyle(Art.paper)
                if let best = s.history.max(by: { $0.points < $1.points }), best.points > 0 {
                    VStack(spacing: 6) {
                        Text(locf("Best cast +%d", best.points)).font(Art.pixel(16)).foregroundStyle(.yellow)
                        MiniBoard(cast: best, size: 26)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("result.best")
                }
                if let unlocked = model.unlocked {
                    Text(unlocked).font(Art.pixel(20)).foregroundStyle(.yellow).multilineTextAlignment(.center)
                        .accessibilityIdentifier("result.unlocked")
                }
                Text(model.challengeText).font(Art.pixel(40)).foregroundStyle(.black)
                    .padding(.horizontal, 18).padding(.vertical, 8).background(Art.brass)
                Spacer()
                if game.canRevive {
                    ItemButton(item: .revive, title: loc("Revive")) { model.use(.revive, from: store) }
                }
                if let card {
                    let note = s.itemsUsed > 0 ? " " + loc("(with items)") : ""
                    ShareLink(item: card, message: Text(locf("PondQuest %1$d pts%2$@ — code %3$@. Can you beat me?",
                                                             s.score, note, model.challengeText)
                                                        + " " + Viral.hashtag + "\n" + Viral.storeURL),
                              preview: SharePreview(locf("PondQuest %d pts", s.score), image: card)) {
                        Text(loc("SHARE CARD")).font(Art.pixel(18)).foregroundStyle(Art.paper)
                            .frame(maxWidth: .infinity, minHeight: 56).background(Art.plank)
                    }
                    .accessibilityIdentifier("result.share")
                }
                if s.phase == .won && game.rules.version == 4 {
                    WoodButton(title: loc("Keep fishing ∞"), big: true, gold: true) { model.keepFishing() }
                        .accessibilityIdentifier("result.endless")
                }
                if let n = model.challengeIndex {
                    let won = s.phase == .won && Challenges.all.indices.contains(n + 1)
                    WoodButton(title: loc(won ? "Next challenge" : "Try again"), big: true) {
                        model.startChallenge(won ? n + 1 : n)
                    }
                    .accessibilityIdentifier("result.again")
                } else {
                    WoodButton(title: loc("New run"), big: true) { model.newRun() }.accessibilityIdentifier("result.again")
                }
                WoodButton(title: loc("Home")) { model.goHome() }.accessibilityIdentifier("result.home")
            }
            .padding(24)
            .frame(minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            }
            .onAppear { card = render(s, game: game) }
            .task {
                let meta = Meta()
                guard s.phase == .won, Viral.shouldAskReview(wins: (0..<4).reduce(0) { $0 + meta.wins($1) }) else { return }
                try? await Task.sleep(for: .seconds(2))
                requestReview()
            }
        }
    }

    @MainActor private func render(_ s: GameState, game: Game) -> Image? {
        let fish = Set(s.history.flatMap { $0.haul.fish.map(\.kind) }).sorted()
        let renderer = ImageRenderer(content: ShareCard(score: s.score, passed: s.passed, tides: game.rules.tides,
                                                        won: s.phase == .won, items: s.itemsUsed > 0, code: model.challengeText,
                                                        spot: Catalog.spot(game.spot),
                                                        level: game.difficulty, fish: fish,
                                                        best: s.history.max { $0.points < $1.points }))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
