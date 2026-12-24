import Foundation
import UIKit
import ReelLuckEngine

@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var game: Game?
    @Published var selectedLine: Int?
    @Published var message: String?
    @Published var lastBill: Bill?
    @Published var celebration: Celebration?
    @Published var shakeCount: CGFloat = 0
    @Published var effects: [Effect] = []
    @Published var leapt: Set<Int> = []
    @Published var basketHits = 0
    @Published var showShop = false
    @Published var rodMode: Rod?
    @Published var swapFirst: Int?
    @Published var extraCell: Int?
    @Published var unlocked: String?
    @Published var trophy: Trophy?

    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }

    private var playTask: Task<Void, Never>?
    private let meta = Meta()
    private let saveURL: URL

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("ReelLuck", isDirectory: true)) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        saveURL = directory.appendingPathComponent("run.json")
        if let data = try? Data(contentsOf: saveURL), let restored = try? Game(restoring: data),
           restored.state.phase != .won, restored.state.phase != .lost {
            game = restored
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demowin") { demoWin() }
        #endif
    }

    #if DEBUG
    private func demoWin() {
        func value(_ g: Game, _ line: Int) -> Int {
            (try? g.preview(line: line)).map { h in h.fish.reduce(h.bonus) { $0 + $1.price } } ?? 0
        }
        for seed in UInt16(1)...200 {
            guard var g = try? Game(seed: seed, version: Rules.latestVersion) else { return }
            while g.state.phase != .won && g.state.phase != .lost {
                let action: Action
                switch g.state.phase {
                case .ready: action = g.state.cast < g.castsAllowed ? .draw : .finish(AutoPlan.best(for: g))
                case .board: action = .collect(line: g.linesAllowed.max { value(g, $0) < value(g, $1) } ?? 0)
                case .draft: action = .pick(nil)
                case .charm: action = .pickCharm(g.state.charmOffer.first)
                default: action = .close
                }
                if (try? g.apply(action)) == nil { break }
            }
            if g.state.phase == .won { start(g); return }
        }
    }
    #endif

    var state: GameState? { game?.state }

    func newRun(spot: Int? = nil, difficulty: Int? = nil, seed: UInt16? = nil) {
        let fixed = ProcessInfo.processInfo.arguments.firstIndex(of: "-seed")
            .flatMap { i in ProcessInfo.processInfo.arguments.dropFirst(i + 1).first }
            .flatMap(UInt16.init)
        let spot = spot ?? meta.lastSpot
        let difficulty = difficulty ?? meta.lastDifficulty
        do {
            let code = try ChallengeCode(seed: seed ?? fixed ?? UInt16.random(in: 0...UInt16.max),
                                         version: Rules.latestVersion, location: UInt8(spot + 4 * difficulty))
            start(try Game(code: code))
        } catch {
            message = loc("Could not start a run.")
        }
    }

    var challengeIndex: Int? { state.flatMap { $0.code.version == 5 ? Int($0.code.location) : nil } }

    func startChallenge(_ n: Int) {
        guard let code = Challenges.code(n), let next = try? Game(code: code) else {
            message = loc("Could not start a run.")
            return
        }
        start(next)
    }

    func keepFishing() {
        unlocked = nil
        perform(.endless)
    }

    func newRun(code text: String) -> Bool {
        guard let code = try? ChallengeCode(text.uppercased().trimmingCharacters(in: .whitespaces)),
              let next = try? Game(code: code) else { return false }
        start(next)
        return true
    }

    private func start(_ next: Game) {
        stopPlayback()
        game = next
        selectedLine = nil; lastBill = nil; message = nil; rodMode = nil; extraCell = nil; unlocked = nil
        try? next.snapshot().write(to: saveURL, options: .atomic)
        see(next.state)
    }

    private func stopPlayback() {
        playTask?.cancel()
        celebration = nil
        effects = []
        leapt = []
    }

    func spawn(_ kind: Effect.Kind, after delay: Double = 0, for duration: Double) {
        guard !calm else { return }
        let effect = Effect(kind: kind, start: Date().addingTimeInterval(delay), duration: duration)
        effects.append(effect)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay + duration + 0.05))
            self?.effects.removeAll { $0.id == effect.id }
        }
    }

    func burst(home: Bool) {
        for i in 0..<16 { spawn(.coin(i, home: home), after: Double(i) * 0.025, for: 0.75) }
    }

    private var tideKey: String { "\(challengeText).\(state?.tide ?? 0)" }

    func hasFreeRedraw(_ store: Store) -> Bool {
        store.hasGoldRod && UserDefaults.standard.string(forKey: "item.freeRedraw") != tideKey
    }

    func use(_ item: Item, from store: Store) {
        let free = item == .redraft && hasFreeRedraw(store)
        guard free || store.count(item) > 0 else { showShop = true; return }
        let action: Action
        switch item {
        case .extraCast: action = .extraCast
        case .redraft: action = .redraft
        case .coinPurse: action = .coinPurse
        case .revive: action = .revive
        }
        guard perform(action) else { return }
        if free { UserDefaults.standard.set(tideKey, forKey: "item.freeRedraw") } else { store.use(item) }
        SoundKit.shared.fanfare()
        Haptics.success()
    }

    @discardableResult private func perform(_ action: Action) -> Bool {
        guard var next = game else { return false }
        do {
            try next.apply(action, savingTo: saveURL)
            game = next
            message = nil
            see(next.state)
            if next.state.endless { meta.record("meta.endlessBest", next.state.passed - next.rules.tides) }
            if next.state.phase == .won || next.state.phase == .lost { ended(next.state) }
            checkTrophies()
            return true
        } catch {
            message = loc("That move isn't available right now.")
            return false
        }
    }

    private func see(_ s: GameState) {
        meta.see(s.board.map(\.kind).filter { !$0.isEmpty } + s.rods.map(\.rawValue) + s.charms)
    }

    private func ended(_ s: GameState) {
        meta.record("meta.bestScore", s.score)
        meta.recordCustom(s.code.text, s.score)
        if s.phase == .won {
            SoundKit.shared.win()
            meta.rodsWon = meta.rodsWon.union(s.rods.map(\.rawValue))
            if let n = challengeIndex {
                let before = meta.challengesWon
                meta.challengesWon = before.union([n])
                if !before.contains(n), Challenges.all.indices.contains(before.count + 3) {
                    unlocked = locf("Challenge %d is open!", before.count + 4)
                }
            } else if let game {
                unlocked = meta.recordWin(spot: game.spot, difficulty: game.difficulty)
            }
        } else {
            SoundKit.shared.lose()
        }
        if s.code.text == meta.dailyCode { meta.finishedDaily() }
        CloudSync.merge()
    }

    private func checkTrophies() {
        guard let new = Trophies.unlockNew(meta).first else { return }
        trophy = new
        SoundKit.shared.fanfare()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            if self?.trophy == new { self?.trophy = nil }
        }
    }

    var spinKinds: [String] {
        let kinds = Set((state?.pond ?? []).map(\.kind))
        return kinds.sorted()
    }

    func goHome() {
        game = nil
        try? FileManager.default.removeItem(at: saveURL)
    }

    func dailyRun() {
        let seed = Meta.dailySeed()
        newRun(spot: Int(seed % 4), difficulty: 0, seed: seed)
        meta.dailyCode = challengeText
    }

    func cast() {
        guard celebration == nil else { return }
        selectedLine = nil; rodMode = nil; extraCell = nil
        let before = state?.cast
        perform(.draw)
        if state?.cast != before {
            spawn(.bobber, for: 0.45)
            spawn(.splash, after: 0.45, for: 0.5)
        }
    }


    func select(line: Int) {
        if line != selectedLine { extraCell = nil }
        selectedLine = line
    }

    private func secondLine(for line: Int, extra: Int) -> Int? {
        game.flatMap { g in g.linesAllowed.first { g.extraCandidates(line: line, second: $0).contains(extra) } }
    }

    func preview(line: Int) -> Haul? {
        if line == selectedLine, let extra = extraCell, let second = secondLine(for: line, extra: extra) {
            return try? game?.preview(line: line, second: second, extra: extra)
        }
        return try? game?.preview(line: line)
    }


    func tapRod(_ rod: Rod) {
        guard celebration == nil, let game, game.canUse(rod) else { return }
        if rod == .recast {
            selectedLine = nil; rodMode = nil; extraCell = nil
            if perform(.recast) { spawn(.splash, for: 0.5) }
            return
        }
        if rod == .double && selectedLine == nil {
            message = loc("Pick a line first")
            return
        }
        swapFirst = nil
        rodMode = rodMode == rod ? nil : rod
    }

    var rodTargets: Set<Int> {
        guard let game, let rod = rodMode, game.state.board.count == 9 else { return [] }
        let board = game.state.board
        let cells = 0..<9
        switch rod {
        case .reroll: return Set(cells.filter { board[$0].id != 0 })
        case .grow: return Set(cells.filter { board[$0].isFish && board[$0].size < game.rules.maxSize })
        case .hold: return Set(game.holdCandidates)
        case .swap: return Set(cells.filter { !(game.mods.noCenter != nil && $0 == 4) && $0 != swapFirst })
        case .sweep: return Set(cells.filter { game.sweepable(board[$0]) })
        case .clone: return Set(cells.filter { board[$0].isFish && board[$0].effect == .fish })
        case .double:
            guard let line = selectedLine else { return [] }
            return Set(game.linesAllowed.flatMap { game.extraCandidates(line: line, second: $0) })
        case .recast: return []
        }
    }

    func tapCell(_ cell: Int) {
        guard let rod = rodMode, rodTargets.contains(cell) else { return }
        let action: Action
        switch rod {
        case .reroll: action = .reroll(cell)
        case .grow: action = .grow(cell)
        case .hold: action = .hold(cell)
        case .sweep: action = .sweep(cell)
        case .clone: action = .clone(cell)
        case .swap:
            guard let first = swapFirst else { swapFirst = cell; return }
            action = .swap(first, cell)
        case .double:
            extraCell = cell
            rodMode = nil
            SoundKit.shared.thunk()
            return
        case .recast: return
        }
        if perform(action) {
            SoundKit.shared.thunk()
            Haptics.tap(.medium)
        }
        rodMode = nil
        swapFirst = nil
    }

    func isShiny(_ piece: Piece) -> Bool {
        guard let s = state, piece.isFish else { return false }
        return Meta.isShiny(code: s.code.text, tide: s.tide, cast: s.cast, id: piece.id)
    }

    func collectSelected() {
        guard celebration == nil, let line = selectedLine, let haul = preview(line: line), let s = state else { return }
        let extra = extraCell
        let second = extra.flatMap { secondLine(for: line, extra: $0) }
        var cells = Game.lines[line]
        for f in haul.fish {
            if let i = s.board.firstIndex(where: { $0.id == f.id }), !cells.contains(i) { cells.append(i) }
        }
        let price = Dictionary(haul.fish.map { ($0.id, $0.price) }, uniquingKeysWith: { a, _ in a })
        let shiny = Set(haul.fish.filter { isShiny($0) }.map(\.kind)).sorted()
        var c = Celebration(line: line, cells: cells, values: cells.map { price[s.board[$0].id] ?? 0 },
                            total: haul.fish.reduce(0) { $0 + $1.price } + haul.bonus,
                            banner: Celebration.banner(haul), shiny: shiny,
                            caught: Set(cells.filter { price[s.board[$0].id] != nil }), bonus: haul.bonus)
        c.second = second
        c.extra = second == nil ? nil : extra
        var sizes = meta.sizes
        var newFish: String?, record: String?
        for f in haul.fish {
            let cm = FishSize.roll(f)
            guard cm > sizes[f.kind, default: 0] else { continue }
            if !meta.caught.contains(f.kind) {
                newFish = newFish ?? locf("NEW FISH! %@ %d cm", Catalog.name(f.kind), cm)
            } else if sizes[f.kind] != nil {
                record = locf("NEW RECORD! %@ %d cm", Catalog.name(f.kind), cm)
            }
            sizes[f.kind] = cm
        }
        meta.sizes = sizes
        c.note = newFish ?? record
        celebration = c
        rodMode = nil
        meta.record("meta.bestCast", c.total)
        meta.caught = meta.caught.union(haul.fish.map(\.kind))
        meta.shiny = meta.shiny.union(shiny)
        playTask = Task { [weak self] in await self?.play() }
    }

    private func play() async {
        guard let c = celebration else { return }
        let board = state?.board ?? []
        for (i, cell) in c.cells.enumerated() {
            try? await Task.sleep(for: .milliseconds(i == 0 ? 90 : 270))
            guard !Task.isCancelled else { return }
            celebration?.step = i + 1
            if c.caught.contains(cell), board.indices.contains(cell) {
                leapt.insert(cell)
                spawn(.leap(board[cell].kind, cell: cell), for: 0.45)
                spawn(.price(c.values[i], cell: cell), after: 0.1, for: 0.75)
                Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(450))
                    self?.basketHits += 1
                }
            }
            SoundKit.shared.coin(i)
            Haptics.tap()
        }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        celebration?.showBanner = true
        if c.note != nil { Haptics.success() }
        if !c.shiny.isEmpty || c.big {
            SoundKit.shared.fanfare()
            Haptics.success()
            if !calm { shakeCount += 1 }
        } else if c.banner == loc("CHOMP!") {
            SoundKit.shared.chomp()
        }
        if c.banner != nil || c.big { burst(home: c.bonus > 0) }
        try? await Task.sleep(for: .milliseconds(c.big ? 1100 : c.banner == nil && c.note == nil ? 300 : 900))
        guard !Task.isCancelled else { return }
        commitCatch()
    }

    func skipCelebration() {
        playTask?.cancel()
        effects = []
        commitCatch()
    }

    private func commitCatch() {
        guard let c = celebration else { return }
        celebration = nil
        leapt = []
        selectedLine = nil
        extraCell = nil
        perform(.collect(line: c.line, second: c.second, extra: c.extra))
    }

    var castsLeft: Int { (game?.castsAllowed ?? 0) - (state?.cast ?? 0) }

    var canFinish: Bool {
        guard let s = state, let game else { return false }
        return (s.phase == .ready && castsLeft <= 0)
            || (game.canStopEarly && AutoPlan.best(for: game).count >= game.need)
    }

    func finish() {
        guard let game else { return }
        let plan = AutoPlan.best(for: game)
        lastBill = try? game.bill(plan)
        rodMode = nil; selectedLine = nil; extraCell = nil
        perform(.finish(plan))
    }

    func pick(_ key: String?) { perform(.pick(key)) }
    func redraw() { if perform(.redraw) { SoundKit.shared.thunk() } }
    func pickCharm(_ key: String?) {
        if perform(.pickCharm(key)), key != nil {
            SoundKit.shared.fanfare()
            Haptics.success()
        }
    }
    func buy(_ key: String, replacing: Rod? = nil) {
        if perform(.buy(key, replacing: replacing)) { SoundKit.shared.coin(3); Haptics.tap() }
    }
    func buyCharm(_ key: String) {
        if perform(.buyCharm(key)) { SoundKit.shared.fanfare(); Haptics.success() }
    }
    func release(_ id: Int) { if perform(.release(id)) { SoundKit.shared.thunk() } }
    func exchange(_ id: Int) { if perform(.exchange(id)) { SoundKit.shared.fanfare() } }
    func closeShop() { lastBill = nil; meta.tutorialDone = true; perform(.close) }

    var challengeText: String { state?.code.text ?? "" }
}

enum AutoPlan {
    static func best(for game: Game) -> Allocation {
        let s = game.state
        let ranked = s.orders.indices.sorted { a, b in
            (s.orders[a].points + s.orders[a].penalty) > (s.orders[b].points + s.orders[b].penalty)
        }
        var plan = fill(game, ranked, keepFlexible: false)
        if plan.count < game.need {
            for sequence in permutations(ranked) {
                let other = fill(game, sequence, keepFlexible: true)
                if other.count > plan.count { plan = other }
            }
        }
        return plan
    }

    private static func permutations(_ items: [Int]) -> [[Int]] {
        guard items.count > 1 else { return [items] }
        return items.indices.flatMap { i -> [[Int]] in
            var rest = items
            let head = rest.remove(at: i)
            return permutations(rest).map { [head] + $0 }
        }
    }

    private static func fill(_ game: Game, _ sequence: [Int], keepFlexible: Bool) -> Allocation {
        let s = game.state
        var plan: Allocation = [:]
        var used = Set<Int>()
        func uses(_ fish: Piece) -> Int { keepFlexible ? s.orders.filter { $0.matches(fish) }.count : 0 }
        for i in sequence {
            let order = s.orders[i]
            let pool = s.basket.filter { !used.contains($0.id) && order.matches($0) }
            var pick: [Piece] = []
            if order.kind == .pair {
                let groups = Dictionary(grouping: pool, by: { $0.net })
                pick = groups.values.first(where: { $0.count >= order.count }).map { Array($0.prefix(order.count)) } ?? []
            } else {
                pick = Array(pool.sorted { (uses($0), $0.price) < (uses($1), $1.price) }.prefix(order.count))
            }
            guard pick.count == order.count else { continue }
            var trial = plan
            trial[i] = pick.map(\.id)
            if (try? game.bill(trial)) != nil {
                plan = trial
                pick.forEach { used.insert($0.id) }
            }
        }
        return plan
    }
}
