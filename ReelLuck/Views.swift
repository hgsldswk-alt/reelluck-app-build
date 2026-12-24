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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed ? 1.06 : 1, y: configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.45), value: configuration.isPressed)
    }
}

struct RootView: View {
    @StateObject private var model = GameModel()
    @StateObject private var store = Store()
    var body: some View {
        ZStack {
            Art.dusk.ignoresSafeArea()
            Color.clear.overlay(Image("bg_dock").interpolation(.none).resizable().scaledToFill())
                .overlay(Color.black.opacity(0.18)).clipped().ignoresSafeArea().accessibilityHidden(true)
            if let state = model.state {
                switch state.phase {
                case .ready, .board: TableView(model: model)
                case .draft:
                    TableView(model: model)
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
                TrophyToast(trophy: trophy).padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: model.trophy)
        .sheet(isPresented: $model.showShop) { TackleShop().environmentObject(store) }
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
        guard model.newRun(code: text) else { return false }
        if let code = model.state?.code, code.version != 5 { Meta().keep(code.text, name: loc("Friend's challenge")) }
        return true
    }

    var body: some View {
        let meta = Meta()
        let streak = meta.streak()
        let known = meta.seen.union(meta.caught).intersection(Book.all).count
        VStack(spacing: 16) {
            Image("title_sign").interpolation(.none).resizable().scaledToFit()
                .frame(maxWidth: 360).padding(.top, 40).accessibilityLabel("ReelLuck")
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
    @State private var banner = false
    var body: some View {
        if let s = model.state, let game = model.game {
            GeometryReader { screen in
                ScrollView {
                    VStack(spacing: 10) {
                        HStack {
                            Text(s.tide > game.rules.tides ? locf("ENDLESS %d", game.endlessTide)
                                 : locf("TIDE %1$d/%2$d", s.tide, game.rules.tides)).font(Art.pixel(15))
                            Spacer()
                            Text(locf("CASTS %d", model.castsLeft)).font(Art.pixel(15)).accessibilityIdentifier("table.casts")
                            Spacer()
                            CoinLabel(value: s.coins, size: 15).spot("coins")
                        }
                        .foregroundStyle(Art.paper)
                        GoalCard(orders: s.orders, basket: s.basket, ready: AutoPlan.best(for: game).count,
                                 need: game.need, boss: tideBoss(game, s),
                                 bossCaught: s.boss, outOfCasts: s.phase == .ready && model.castsLeft <= 0)
                        if game.rules.version == 4 && s.tide >= game.rules.tides {
                            BossBanner(key: game.bossKey, mod: game.mods)
                        } else if let n = model.challengeIndex {
                            ChallengeBanner(index: n)
                        }
                        if !Meta().tutorialDone { TutorialHint(phase: s.phase, cast: s.cast) }
                        OrdersRow(orders: s.orders, basket: s.basket)
                        if !s.charms.isEmpty { CharmBar(charms: s.charms) }
                        ReelGrid(model: model)
                            .overlay { CatchOverlay(model: model) }
                            .modifier(Shake(trigger: model.shakeCount))
                            .animation(.linear(duration: 0.32), value: model.shakeCount)
                        BasketRow(basket: s.basket, hits: model.basketHits).spot("basket")
                        if let rod = model.rodMode {
                            Text(Catalog.rod(rod) + " — " + loc("tap a glowing square")).font(Art.pixel(12))
                                .foregroundStyle(.yellow).multilineTextAlignment(.center)
                        } else if let message = model.message {
                            Text(message).font(Art.pixel(12)).foregroundStyle(Art.paper)
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 10) {
                            RodBar(model: model)
                            if s.phase == .board {
                                WoodButton(title: loc(model.selectedLine == nil ? "Pick a line" : "Reel it in"), big: true) {
                                    model.collectSelected()
                                }
                                .disabled(model.selectedLine == nil || model.celebration != nil)
                                .accessibilityIdentifier("table.collect")
                            } else if s.phase == .ready && model.castsLeft > 0 {
                                HStack(spacing: 8) {
                                    WoodButton(title: loc("Cast"), big: true, gold: store.hasGoldRod) { model.cast() }
                                        .accessibilityIdentifier("table.cast")
                                    Button { showSonar = true } label: {
                                        Text("%").font(Art.pixel(24)).foregroundStyle(Art.paper)
                                            .frame(width: 60, height: 60).background(Art.plank)
                                            .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 4))
                                            .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4)
                                    }
                                    .buttonStyle(Squash())
                                    .accessibilityLabel(loc("FISH SONAR"))
                                    .accessibilityIdentifier("table.sonar")
                                }
                            } else if game.canExtraCast {
                                ItemButton(item: .extraCast, title: loc("+1 cast")) { model.use(.extraCast, from: store) }
                            }
                            if model.canFinish && model.celebration == nil {
                                WoodButton(title: loc("Deliver orders")) { model.finish() }
                                    .accessibilityIdentifier("table.finish")
                            }
                        }
                        .spot("button")
                    }
                    .padding(14)
                    .effectLayer(model.effects)
                    .frame(minHeight: screen.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .sheet(isPresented: $showSonar) { SonarView(game: game) }
            .overlay {
                if banner {
                    TideBanner(title: s.tide > game.rules.tides ? locf("ENDLESS %d", game.endlessTide)
                                      : locf("TIDE %1$d/%2$d", s.tide, game.rules.tides),
                               need: game.need, boss: tideBoss(game, s))
                        .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                removal: .scale(scale: 0.7).combined(with: .opacity)))
                }
            }
            .task(id: s.tide) { [fresh = s.phase == .ready && s.cast == 0] in
                guard fresh else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) { banner = true }
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeIn(duration: 0.25)) { banner = false }
            }
        }
    }

    private func tideBoss(_ game: Game, _ s: GameState) -> String? {
        guard s.tide >= game.rules.tides else { return nil }
        return game.rules.version == 4 ? game.bossKey : game.rules.boss
    }
}

struct OrdersRow: View {
    let orders: [Order]
    let basket: [Piece]
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(orders.enumerated()), id: \.offset) { _, order in
                let held = basket.filter(order.matches).count
                let done = order.satisfied(by: basket)
                VStack(spacing: 2) {
                    SymbolIcon(kind: icon(order), size: 30)
                    Text(label(order)).font(Art.pixel(13))
                    Text("\(min(held, order.count))/\(order.count)").font(Art.pixel(16))
                    if !done && order.kind != .pair && held > 0 && held == order.count - 1 {
                        Text(loc("1 MORE!")).font(Art.pixel(12)).foregroundStyle(.red).modifier(Pulse())
                    } else {
                        Text(done ? "✓ +\(order.points)" : "+\(order.points)").font(Art.pixel(12))
                    }
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(done ? Color(red: 0.74, green: 0.88, blue: 0.62) : Art.paper)
                .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 3))
                .keyframeAnimator(initialValue: 1.0, trigger: done) { card, scale in
                    card.scaleEffect(scale)
                } keyframes: { _ in
                    CubicKeyframe(1.12, duration: 0.15)
                    CubicKeyframe(1.0, duration: 0.15)
                }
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

struct Pulse: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
        content.scaleEffect(on ? 1.2 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.35).repeatCount(7, autoreverses: true)) { on = true } }
    }
}

struct ReelGrid: View {
    @ObservedObject var model: GameModel
    @State private var stopped = 3
    @State private var lands = [0, 0, 0]
    private let names = ["Top row", "Middle row", "Bottom row", "Left column", "Middle column", "Right column", "Diagonal ↘", "Diagonal ↙"].map(loc)

    var body: some View {
        let board = model.state?.board ?? []
        let lit = litCells
        VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(0..<9, id: \.self) { i in
                    cell(i, board: board, lit: lit.contains(i))
                }
            }
            .padding(10).background(Art.wood).overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 5))
            if model.state?.phase == .board && stopped == 3 {
                lineButtons
            }
        }
        .onChange(of: model.state?.cast) { _, cast in
            if let cast, cast > 0 { spin() }
        }
    }

    private func cell(_ i: Int, board: [Piece], lit: Bool) -> some View {
        let piece = i < board.count ? board[i] : nil
        let spinning = i % 3 >= stopped
        return ReelCell(index: i, piece: piece, spinning: spinning, spinKinds: model.spinKinds, lit: lit,
                        mark: piece.flatMap { badge($0, at: i) }, gone: model.leapt.contains(i),
                        shiny: !spinning && (piece.map { model.isShiny($0) } ?? false), lands: lands[i % 3],
                        water: (model.game?.rules.water ?? 0) > 0, sealed: i == 4 && model.game?.mods.noCenter != nil,
                        target: !spinning && model.rodTargets.contains(i), picked: model.swapFirst == i || model.extraCell == i)
            .onTapGesture { model.tapCell(i) }
            .spot("cell.\(i)")
    }

    private var lineButtons: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
            ForEach(Game.lines.indices, id: \.self) { line in
                let haul = model.preview(line: line)
                let value = (haul?.fish.reduce(0) { $0 + $1.price } ?? 0) + (haul?.bonus ?? 0)
                let allowed = model.game?.linesAllowed.contains(line) ?? true
                Button { model.select(line: line) } label: {
                    VStack(spacing: 0) {
                        Text(names[line]).font(Art.pixel(11)).lineLimit(1).minimumScaleFactor(0.75)
                        Text("\(haul?.fish.count ?? 0)🐟 \(value)").font(Art.pixel(12))
                    }
                    .foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 40)
                    .background(model.selectedLine == line ? Color.yellow : Art.paper)
                }
                .buttonStyle(.plain)
                .disabled(model.celebration != nil || !allowed)
                .opacity(allowed ? 1 : 0.35)
                .accessibilityIdentifier("line.\(line)")
            }
        }
    }

    private func spin() {
        stopped = 0
        Task { @MainActor in
            for column in 1...3 {
                try? await Task.sleep(for: .milliseconds(column == 1 ? 750 : 350))
                withAnimation(.spring(response: 0.26, dampingFraction: 0.45)) { stopped = column }
                lands[column - 1] += 1
                SoundKit.shared.thunk()
                Haptics.tap(.medium)
            }
        }
    }

    private var litCells: Set<Int> {
        guard let line = model.selectedLine, let s = model.state else { return [] }
        var lit = Set(Game.lines[line])
        for cell in Game.lines[line] where s.board.indices.contains(cell) && s.board[cell].effect == .arrow {
            if let target = s.arrows[s.board[cell].id] { lit.insert(target) }
        }
        return lit
    }

    private func badge(_ p: Piece, at cell: Int) -> String? {
        guard let s = model.state, let rule = model.game?.rules.symbol(p.kind) else { return nil }
        if p.effect == .arrow, let target = s.arrows[p.id] {
            let dx = (target % 3 - cell % 3).signum(), dy = (target / 3 - cell / 3).signum()
            return ["↖", "↑", "↗", "←", "•", "→", "↙", "↓", "↘"][(dy + 1) * 3 + dx + 1]
        }
        if rule.dice != nil || p.effect == .dice, let roll = s.rolls[p.id] { return "🎲\(roll)" }
        if p.effect == .bird, let extra = s.grown[p.id], extra > 0 { return "+\(extra)" }
        if p.effect == .timer, let every = rule.every, let ticks = s.timers[p.id] {
            return "\((ticks - 1) % every + 1)/\(every)"
        }
        return nil
    }
}

struct ReelCell: View {
    let index: Int
    let piece: Piece?
    let spinning: Bool
    let spinKinds: [String]
    let lit: Bool
    let mark: String?
    let gone: Bool
    let shiny: Bool
    let lands: Int
    var water = false
    var sealed = false
    var target = false
    var picked = false

    var body: some View {
        ZStack {
            Rectangle().fill(spinning || gone ? Art.wood : piece.map { Art.tint($0.color) } ?? Art.wood.opacity(0.6))
            if spinning && !spinKinds.isEmpty {
                blur
            } else if !gone {
                content.transition(.offset(y: -46))
            }
        }
        .frame(height: 76)
        .clipped()
        .keyframeAnimator(initialValue: 0.0, trigger: lands) { cell, white in
            cell.overlay(Color.white.opacity(white).allowsHitTesting(false))
        } keyframes: { _ in
            LinearKeyframe(0.6, duration: 0.01)
            LinearKeyframe(0, duration: 0.12)
        }
        .overlay(Rectangle().strokeBorder(lit || picked ? Color.yellow : Art.brass, lineWidth: lit || picked ? 5 : 3))
        .overlay { if target { TargetRing() } }
        .overlay(alignment: .topTrailing) { if shiny && !gone { Text("✨").font(.system(size: 18)) } }
        .keyframeAnimator(initialValue: 1.0, trigger: lit) { cell, scale in
            cell.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.08, duration: 0.12)
            CubicKeyframe(1.0, duration: 0.12)
            CubicKeyframe(1.05, duration: 0.12)
            CubicKeyframe(1.0, duration: 0.12)
        }
        .accessibilityIdentifier("cell.\(index)")
    }

    private var blur: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate * 12 + Double(index) * 0.37
            let phase = t - floor(t)
            let step = Int(floor(t)) + index * 3
            ZStack {
                ForEach(0..<2, id: \.self) { j in
                    let kind = spinKinds[abs(step - j) % spinKinds.count]
                    let y = (phase - Double(j)) * 76
                    SymbolIcon(kind: kind, size: 40).opacity(0.27).offset(y: y - 14)
                    SymbolIcon(kind: kind, size: 40).opacity(0.75).offset(y: y)
                }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if let p = piece, !p.kind.isEmpty {
                SymbolIcon(kind: p.kind, size: 40)
            } else if piece != nil && (sealed || water) {
                SymbolIcon(kind: sealed ? "tile_lock" : "tile_water", size: sealed ? 36 : 66).opacity(sealed ? 1 : 0.75)
            } else {
                Text(piece == nil ? "?" : "·").font(.system(size: 34))
            }
            if let p = piece, p.isFish { Text("\(p.size)").font(Art.pixel(11)).foregroundStyle(.white) }
            if let mark {
                Text(mark).font(Art.pixel(11)).foregroundStyle(.white).accessibilityIdentifier("badge.\(index)")
            }
        }
    }
}

struct TargetRing: View {
    @State private var on = false
    var body: some View {
        Rectangle().strokeBorder(style: StrokeStyle(lineWidth: 4, dash: [7, 4]))
            .foregroundStyle(.white)
            .opacity(on ? 1 : 0.35)
            .onAppear { withAnimation(.easeInOut(duration: 0.45).repeatCount(9, autoreverses: true)) { on = true } }
            .allowsHitTesting(false)
    }
}

struct BasketRow: View {
    let basket: [Piece]
    let hits: Int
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
        .keyframeAnimator(initialValue: 1.0, trigger: hits) { row, s in
            row.scaleEffect(x: 2 - s, y: s)
        } keyframes: { _ in
            CubicKeyframe(0.8, duration: 0.08)
            CubicKeyframe(1.08, duration: 0.05)
            CubicKeyframe(1.0, duration: 0.05)
        }
    }
}

struct ShopView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store
    @State private var rolled = false
    @State private var newRod: String?

    private func describe(_ key: String, _ rules: Rules) -> String {
        if let rod = Rod(rawValue: key) { return Catalog.rod(rod) }
        return rules.symbol(key).map(Catalog.effect) ?? ""
    }
    var body: some View {
        if let s = model.state, let game = model.game {
            let rules = game.rules
            let sales = model.lastBill?.sales ?? 0
            let coins = rolled ? s.coins : max(0, s.coins - sales)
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
                        .spot("receipt")
                    }
                    if rules.version == 4 && s.tide + 1 >= rules.tides {
                        let boss = game.boss(forTide: s.tide + 1)
                        BossBanner(key: boss, mod: rules.bossMods?[boss] ?? BossMod())
                    }
                    HStack { Text(loc("BAIT SHOP")).font(Art.pixel(20)); Spacer(); CoinLabel(value: coins, size: 18).spot("coins") }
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
            .effectLayer(model.effects)
            .confirmationDialog(loc("Which rod should it replace?"), isPresented: Binding(
                get: { newRod != nil }, set: { if !$0 { newRod = nil } }), titleVisibility: .visible) {
                ForEach(s.rods, id: \.self) { old in
                    Button(Catalog.name(old.rawValue)) { if let newRod { model.buy(newRod, replacing: old) } }
                }
            }
            .task { @MainActor in
                guard !rolled else { return }
                if sales > 0 { model.burst(home: true) }
                try? await Task.sleep(for: .milliseconds(600))
                rolled = true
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
                        .modifier(Slam())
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
                    ShareLink(item: card, message: Text(locf("ReelLuck %1$d pts%2$@ — code %3$@. Can you beat me?",
                                                             s.score, note, model.challengeText)
                                                        + " " + Viral.hashtag + "\n" + Viral.storeURL),
                              preview: SharePreview(locf("ReelLuck %d pts", s.score), image: card)) {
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
