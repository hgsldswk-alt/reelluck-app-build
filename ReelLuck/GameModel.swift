import Foundation
import UIKit
import ReelLuckEngine

struct RunSnapshot: Encodable {
    struct Bonus: Codable {
        let goldRodUsedTide: Int?
    }
    let state: GameState
    let usedTide: Int

    func encode(to encoder: Encoder) throws {
        try state.encode(to: encoder)
        try Bonus(goldRodUsedTide: usedTide).encode(to: encoder)
    }
}

@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var game: Game?
    @Published var selectedLine: Int?
    @Published var message: String?
    @Published private(set) var celebration: Celebration?
    @Published private(set) var reveal: PondReveal?
    var busy: Bool { reveal != nil || celebration != nil }
    @Published var showShop = false
    @Published var startFailed = false
    @Published var moveError: String?
    @Published var rodMode: Rod?
    @Published var swapFirst: Int?
    @Published var extraCell: Int?
    @Published var unlocked: String?
    @Published var trophy: Trophy?

    private var calm: Bool

    func setReduceMotion(_ enabled: Bool) {
        calm = enabled
        if enabled && busy { skipPlayback() }
    }

    private var playTask: Task<Void, Never>?
    private let meta: Meta
    private let saveURL: URL
    private let beforeRunChange: @MainActor () throws -> Void
    private(set) var goldRodUsedTide = 0
    private var runReadFailed = false

    init(directory: URL = Meta.runDirectory,
         reduceMotion: Bool? = nil, meta: Meta = Meta(),
         beforeRunChange: @escaping @MainActor () throws -> Void = {}) {
        self.meta = meta
        self.beforeRunChange = beforeRunChange
        calm = reduceMotion ?? UIAccessibility.isReduceMotionEnabled
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        saveURL = directory.appendingPathComponent("run.json")
        restoreRun()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demowin") { demoWin() }
        #endif
    }

    private func restoreRun() {
        let data: Data
        runReadFailed = false
        do { data = try Data(contentsOf: saveURL) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return }
        catch { runReadFailed = true; return }
        if let restored = try? Game(restoring: data),
           restored.state.phase != .won, restored.state.phase != .lost || restored.canRevive {
            if let used = try? JSONDecoder().decode(RunSnapshot.Bonus.self, from: data).goldRodUsedTide {
                goldRodUsedTide = used
            } else if meta.freeRedrawTide == "\(restored.state.code.text).\(restored.state.tide)" {
                goldRodUsedTide = restored.state.tide
            }
            game = restored
        }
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
    var lastBill: Bill? {
        guard let state, state.phase == .charm || state.phase == .shop else { return nil }
        return state.bills.last
    }

    @discardableResult func newRun(spot: Int? = nil, difficulty: Int? = nil, seed: UInt16? = nil) -> Bool {
        let fixed = ProcessInfo.processInfo.arguments.firstIndex(of: "-seed")
            .flatMap { i in ProcessInfo.processInfo.arguments.dropFirst(i + 1).first }
            .flatMap(UInt16.init)
        let spot = spot ?? meta.lastSpot
        let difficulty = difficulty ?? meta.lastDifficulty
        do {
            let code = try ChallengeCode(seed: seed ?? fixed ?? UInt16.random(in: 0...UInt16.max),
                                         version: Rules.latestVersion, location: UInt8(spot + 4 * difficulty))
            return start(try Game(code: code))
        } catch {
            startFailed = true
            return false
        }
    }

    var challengeIndex: Int? { state.flatMap { $0.code.version == 5 ? Int($0.code.location) : nil } }

    func startChallenge(_ n: Int) {
        guard let code = Challenges.code(n), let next = try? Game(code: code) else {
            startFailed = true
            return
        }
        start(next)
    }

    func keepFishing() {
        if perform(.endless) { unlocked = nil }
    }

    func newRun(code text: String) -> Bool {
        guard let code = try? ChallengeCode(text.uppercased().trimmingCharacters(in: .whitespaces)),
              let next = try? Game(code: code) else { return false }
        return start(next)
    }

    @discardableResult private func start(_ next: Game) -> Bool {
        if runReadFailed {
            restoreRun()
            if runReadFailed || game != nil { startFailed = true; return false }
        }
        do {
            try beforeRunChange()
            try JSONEncoder().encode(RunSnapshot(state: next.state, usedTide: 0)).write(to: saveURL, options: .atomic)
        }
        catch { startFailed = true; return false }
        startFailed = false
        moveError = nil
        stopPlayback()
        goldRodUsedTide = 0
        meta.freeRedrawTide = nil
        nextRefreshTime = nil
        nextPurseTime = nil
        game = next
        swapFirst = nil
        selectedLine = nil; message = nil; rodMode = nil; extraCell = nil; unlocked = nil
        see(next.state)
        return true
    }

    private func stopPlayback() {
        playTask?.cancel()
        playTask = nil
        celebration = nil
        reveal = nil
    }

    private func present(_ motion: PondReveal) {
        guard !calm else { return }
        reveal = motion
        scheduleEnd(after: motion.duration)
    }

    private func scheduleEnd(after duration: Double) {
        playTask?.cancel()
        playTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) }
            catch { return }
            guard !Task.isCancelled else { return }
            self?.skipPlayback()
        }
    }

    func skipPlayback() {
        let pending = celebration
        stopPlayback()
        guard let pending else { return }
        if perform(.collect(line: pending.line, second: pending.second, extra: pending.extra), catchInfo: pending) {
            selectedLine = nil
            extraCell = nil
        }
    }

    private var tideKey: String { "\(challengeText).\(state?.tide ?? 0)" }

    func hasFreeRedraw(_ store: Store) -> Bool {
        guard let state else { return false }
        return store.hasGoldRod && goldRodUsedTide != state.tide
    }

    func use(_ item: Item, from store: Store) {
        guard !busy, let game else { return }
        if item == .revive && !game.canRevive { return }
        if item == .extraCast && (!game.canExtraCast || castsLeft > 0) { return }
        if item == .redraft && game.state.phase != .draft { return }
        if item == .coinPurse && game.state.phase != .shop { return }
        if item == .coinPurse, let nextPurseTime, ContinuousClock.now < nextPurseTime { return }
        if item == .redraft, let nextRefreshTime, ContinuousClock.now < nextRefreshTime { return }
        let free = item == .redraft && hasFreeRedraw(store)
        guard free || store.count(item) > 0 else { showShop = true; return }
        let action: Action
        switch item {
        case .extraCast: action = .extraCast
        case .redraft: action = .redraft
        case .coinPurse: action = .coinPurse
        case .revive: action = .revive
        }
        guard perform(action, spending: free ? nil : (store, item), freeRefresh: free) else { return }
        if item == .coinPurse { nextPurseTime = ContinuousClock.now.advanced(by: .milliseconds(600)) }
        if free { meta.freeRedrawTide = tideKey }
        SoundKit.shared.fanfare()
        Haptics.success()
        if item == .redraft { nextRefreshTime = ContinuousClock.now.advanced(by: .milliseconds(600)) }
        if item == .coinPurse { nextPurseTime = ContinuousClock.now.advanced(by: .milliseconds(600)) }
    }

    private var nextPurseTime: ContinuousClock.Instant?
    private var nextRefreshTime: ContinuousClock.Instant?
    @discardableResult private func perform(_ action: Action, catchInfo: Celebration? = nil,
                                            spending: (Store, Item)? = nil, freeRefresh: Bool = false) -> Bool {
        guard var next = game else { return false }
        let refreshing = action == .redraft || action == .redraw
        if refreshing, let nextRefreshTime, ContinuousClock.now < nextRefreshTime { return false }
        do {
            try next.apply(action)
            let usedTide = freeRefresh ? next.state.tide : goldRodUsedTide
            let data = try JSONEncoder().encode(RunSnapshot(state: next.state, usedTide: usedTide))
            if case let (store, item)? = spending {
                try store.use(item, saving: data, to: saveURL)
            } else {
                try beforeRunChange()
                try data.write(to: saveURL, options: .atomic)
            }
            goldRodUsedTide = usedTide
            if refreshing { nextRefreshTime = ContinuousClock.now.advanced(by: .milliseconds(600)) }
            game = next
            if let catchInfo {
                meta.sizes = meta.sizes.merging(catchInfo.sizes) { max($0, $1) }
                meta.record("meta.bestCast", catchInfo.total)
                meta.caught = meta.caught.union(catchInfo.fish.map(\.kind))
                meta.shiny = meta.shiny.union(catchInfo.shiny)
            }
            message = nil
            moveError = nil
            see(next.state)
            if next.state.endless { meta.record("meta.endlessBest", next.state.passed - next.rules.tides) }
            if next.state.phase == .won || next.state.phase == .lost { ended(next.state) }
            checkTrophies()
            return true
        } catch {
            moveError = error is EngineError ? loc("That move isn't available right now.") : loc("Could not save this move. Try again.")
            return false
        }
    }

    private func see(_ s: GameState) {
        meta.see(s.board.map(\.kind).filter { !$0.isEmpty } + s.rods.map(\.rawValue) + s.charms)
    }

    private func ended(_ s: GameState) {
        meta.record("meta.bestScore", s.score)
        meta.recordCustom(s.code.text, s.score, withItems: s.itemsUsed > 0)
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

    func goHome() {
        guard !runReadFailed else { moveError = loc("Could not save this move. Try again."); return }
        do {
            try beforeRunChange()
            do { try FileManager.default.removeItem(at: saveURL) }
            catch let error as CocoaError where error.code == .fileNoSuchFile { }
        } catch {
            moveError = loc("Could not save this move. Try again.")
            return
        }
        stopPlayback()
        game = nil
    }

    func dailyRun() {
        let seed = Meta.dailySeed()
        if newRun(spot: Int(seed % 4), difficulty: 0, seed: seed) { meta.dailyCode = challengeText }
    }

    func cast() {
        guard !busy, state?.phase == .ready else { return }
        let held = state?.lockedCell
        selectedLine = nil; rodMode = nil; extraCell = nil; swapFirst = nil
        if perform(.draw) { present(PondReveal(keeping: held)) }
    }

    func select(line: Int) {
        guard !busy, state?.phase == .board, game?.linesAllowed.contains(line) == true else { return }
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
        guard !busy, let game, game.canUse(rod) else { return }
        if rod == .recast {
            swapFirst = nil
            selectedLine = nil; rodMode = nil; extraCell = nil
            if perform(.recast) { present(PondReveal()) }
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
        guard !busy, let rod = rodMode, rodTargets.contains(cell) else { return }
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
            if rod == .reroll { present(PondReveal(only: cell)) }
            else { Haptics.tap() }
        }
        rodMode = nil
        swapFirst = nil
    }

    func isShiny(_ piece: Piece) -> Bool {
        guard let s = state, piece.isFish else { return false }
        return Meta.isShiny(code: s.code.text, tide: s.tide, cast: s.cast, id: piece.id)
    }

    func collectSelected() {
        guard !busy, let line = selectedLine, let haul = preview(line: line), let s = state else { return }
        let extra = extraCell
        let second = extra.flatMap { secondLine(for: line, extra: $0) }
        let shiny = Set(haul.fish.filter { isShiny($0) }.map(\.kind))
        let fish = haul.fish.compactMap { piece -> Celebration.Fish? in
            guard let cell = s.board.firstIndex(where: { $0.id == piece.id }) else { return nil }
            return Celebration.Fish(cell: cell, kind: piece.kind)
        }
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
        rodMode = nil
        swapFirst = nil
        let total = haul.fish.reduce(haul.bonus) { $0 + $1.price }
        let firstShiny = shiny.sorted().first.map { locf("✨ SHINY %@! ✨", Catalog.name($0)) }
        let note = newFish ?? record ?? firstShiny
        let info = Celebration(line: line, second: second, extra: second == nil ? nil : extra,
                               fish: fish, note: note, total: total, bonus: haul.bonus, points: haul.points,
                               sizes: sizes, shiny: shiny, start: Date())
        celebration = info
        if calm { skipPlayback() } else { scheduleEnd(after: info.duration) }
    }

    var castsLeft: Int { (game?.castsAllowed ?? 0) - (state?.cast ?? 0) }

    var canFinish: Bool {
        guard let s = state, let game else { return false }
        return (s.phase == .ready && castsLeft <= 0)
            || (game.canStopEarly && AutoPlan.best(for: game).count >= game.need)
    }

    func finish() {
        guard !busy, let game else { return }
        let plan = AutoPlan.best(for: game)
        rodMode = nil; selectedLine = nil; extraCell = nil; swapFirst = nil
        perform(.finish(plan))
    }

    func pick(_ key: String?) { perform(.pick(key)) }
    func redraw() {
        guard perform(.redraw) else { return }
        SoundKit.shared.thunk()
        nextRefreshTime = ContinuousClock.now.advanced(by: .milliseconds(600))
    }
    func pickCharm(_ key: String?) {
        if perform(.pickCharm(key)), key != nil {
            SoundKit.shared.fanfare()
            Haptics.success()
        }
    }
    func buy(_ key: String, replacing: Rod? = nil) {
        if perform(.buy(key, replacing: replacing)) { Haptics.tap() }
    }
    func buyCharm(_ key: String) {
        if perform(.buyCharm(key)) { SoundKit.shared.fanfare(); Haptics.success() }
    }
    func release(_ id: Int) { if perform(.release(id)) { SoundKit.shared.thunk() } }
    func exchange(_ id: Int) { if perform(.exchange(id)) { SoundKit.shared.fanfare() } }
    func closeShop() { if perform(.close) { meta.tutorialDone = true } }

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
