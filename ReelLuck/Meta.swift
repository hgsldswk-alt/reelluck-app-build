import SwiftUI
import ReelLuckEngine

struct Meta {
    private let store: UserDefaults
    #if DEBUG
    static let testing = ProcessInfo.processInfo.arguments.contains { ["-reset", "-demoitems", "-unlockall", "-demowin"].contains($0) }
    #else
    static let testing = false
    #endif
    static let runDirectory = URL.applicationSupportDirectory.appendingPathComponent(testing ? "ReelLuckUITests" : "ReelLuck", isDirectory: true)
    init(store: UserDefaults = Meta.testing ? UserDefaults(suiteName: "ReelLuckUITests")! : .standard) { self.store = store }

    private var unlockAll: Bool { Self.testing && ProcessInfo.processInfo.arguments.contains("-unlockall") }

    var caught: Set<String> {
        get { Set(store.stringArray(forKey: "meta.caught") ?? []) }
        nonmutating set { store.set(newValue.sorted(), forKey: "meta.caught") }
    }
    var shiny: Set<String> {
        get { Set(store.stringArray(forKey: "meta.shiny") ?? []) }
        nonmutating set { store.set(newValue.sorted(), forKey: "meta.shiny") }
    }
    var seen: Set<String> {
        get { Set(store.stringArray(forKey: "meta.seen") ?? []) }
        nonmutating set { store.set(newValue.sorted(), forKey: "meta.seen") }
    }
    func see(_ ids: [String]) {
        let known = seen
        if !known.isSuperset(of: ids) { seen = known.union(ids) }
    }
    var tutorialDone: Bool {
        get { store.bool(forKey: "meta.tutorialDone") }
        nonmutating set { store.set(newValue, forKey: "meta.tutorialDone") }
    }
    var dailyCode: String? {
        get { store.string(forKey: "meta.dailyCode") }
        nonmutating set { store.set(newValue, forKey: "meta.dailyCode") }
    }
    var freeRedrawTide: String? {
        get { store.string(forKey: "item.freeRedraw") }
        nonmutating set { store.set(newValue, forKey: "item.freeRedraw") }
    }
    var lastSpot: Int {
        get { store.integer(forKey: "meta.lastSpot") }
        nonmutating set { store.set(newValue, forKey: "meta.lastSpot") }
    }
    var lastDifficulty: Int {
        get { store.integer(forKey: "meta.lastDifficulty") }
        nonmutating set { store.set(newValue, forKey: "meta.lastDifficulty") }
    }

    func wins(_ spot: Int) -> Int { store.integer(forKey: "meta.wins.\(spot)") }
    func spotOpen(_ spot: Int) -> Bool { unlockAll || spot == 0 || wins(spot - 1) > 0 }
    func topDifficulty(_ spot: Int) -> Int { unlockAll ? 7 : min(7, wins(spot)) }
    var hasChoice: Bool { spotOpen(1) || topDifficulty(0) > 0 }

    func recordWin(spot: Int, difficulty: Int) -> String? {
        let before = wins(spot)
        guard difficulty + 1 > before else { return nil }
        store.set(difficulty + 1, forKey: "meta.wins.\(spot)")
        if before == 0 && spot < 3 { return locf("%@ is open!", Catalog.spot(spot + 1)) }
        return difficulty < 7 ? locf("Level %d is open!", difficulty + 2) : loc("You mastered these waters!")
    }


    var art: [FishArt] {
        get { store.data(forKey: "meta.art").flatMap { try? JSONDecoder().decode([FishArt].self, from: $0) } ?? [] }
        nonmutating set {
            let kept = Array(newValue.prefix(30))
            store.set(try? JSONEncoder().encode(kept), forKey: "meta.art")
            Skins.reload(kept)
        }
    }
    func keepArt(_ fish: FishArt) {
        var list = art
        if fish.on {
            for i in list.indices where list[i].target == fish.target { list[i].on = false }
        }
        if let i = list.firstIndex(where: { $0.id == fish.id }) { list[i] = fish } else { list.insert(fish, at: 0) }
        art = list
    }

    var custom: [CustomChallenge] {
        get { store.data(forKey: "meta.custom").flatMap { try? JSONDecoder().decode([CustomChallenge].self, from: $0) } ?? [] }
        nonmutating set { store.set(try? JSONEncoder().encode(Array(newValue.prefix(30))), forKey: "meta.custom") }
    }
    func keep(_ code: String, name: String) {
        if !custom.contains(where: { $0.code == code }) { custom = [CustomChallenge(code: code, name: name)] + custom }
    }
    func forget(_ code: String) { custom = custom.filter { $0.code != code } }
    func recordCustom(_ code: String, _ score: Int, withItems: Bool) {
        custom = custom.map { c in
            var c = c
            if c.code == code && (score > c.best || (score == c.best && (c.bestWithItems == nil || !withItems))) {
                c.best = score
                c.bestWithItems = withItems
            }
            return c
        }
    }

    var challengesWon: Set<Int> {
        get { Set((store.stringArray(forKey: "meta.challengesWon") ?? []).compactMap(Int.init)) }
        nonmutating set { store.set(newValue.sorted().map(String.init), forKey: "meta.challengesWon") }
    }
    func challengeOpen(_ n: Int) -> Bool { unlockAll || n < 3 + challengesWon.count }
    var rodsWon: Set<String> {
        get { Set(store.stringArray(forKey: "meta.rodsWon") ?? []) }
        nonmutating set { store.set(newValue.sorted(), forKey: "meta.rodsWon") }
    }
    var trophies: Set<String> {
        get { Set(store.stringArray(forKey: "meta.trophies") ?? []) }
        nonmutating set { store.set(newValue.sorted(), forKey: "meta.trophies") }
    }
    var sizes: [String: Int] {
        get { store.dictionary(forKey: "meta.sizes") as? [String: Int] ?? [:] }
        nonmutating set { store.set(newValue, forKey: "meta.sizes") }
    }
    var bestScore: Int { store.integer(forKey: "meta.bestScore") }
    var bestCast: Int { store.integer(forKey: "meta.bestCast") }
    var endlessBest: Int { store.integer(forKey: "meta.endlessBest") }
    var bestStreak: Int { store.integer(forKey: "meta.bestStreak") }

    func record(_ key: String, _ value: Int) {
        if value > store.integer(forKey: key) { store.set(value, forKey: key) }
    }

    var lastDaily: String? { store.string(forKey: "meta.lastDaily") }

    func streak(today: Date = .now) -> Int {
        guard let last = lastDaily, last == Self.day(today) || last == Self.day(today.addingTimeInterval(-86_400)) else { return 0 }
        return store.integer(forKey: "meta.streak")
    }

    func finishedDaily(today: Date = .now) {
        guard lastDaily != Self.day(today) else { return }
        let next = streak(today: today) + 1
        store.set(next, forKey: "meta.streak")
        store.set(Self.day(today), forKey: "meta.lastDaily")
        record("meta.bestStreak", next)
    }

    static func day(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    static func dailySeed(_ date: Date = .now) -> UInt16 {
        UInt16(truncatingIfNeeded: hash("daily " + day(date)))
    }

    static func isShiny(code: String, tide: Int, cast: Int, id: Int) -> Bool {
        hash("\(code).\(tide).\(cast).\(id)") % 25 == 0
    }
}

enum Book {
    static let pieces: [[String]] = {
        var used = Set<String>()
        var pages: [[String]] = (0..<4).map { spot in
            guard let r = try? Rules.v4(location: UInt8(spot)) else { return [] }
            var ids: [String] = r.start
            ids += r.draftPool ?? []
            ids += r.specials
            ids += r.guaranteed.keys.sorted()
            ids += [r.refund, r.exchange] + [r.junk, r.bird, r.drain].compactMap { $0 }
            ids += r.bosses ?? []
            let born = ids.flatMap { id -> [String] in
                guard let s = r.symbol(id) else { return [] }
                var out: [String] = s.fry ?? []
                if let spawn = s.spawn { out.append(spawn.id) }
                out += (s.abilities ?? []).compactMap { $0.spawn?.id }
                return out
            }
            ids += born
            return ids.filter { (r.symbol($0)?.effect != .boss || $0 == "king") && used.insert($0).inserted }
        }
        let rest = (Catalog.rules?.symbols ?? []).filter { ($0.effect != .boss || $0.id == "king") && !used.contains($0.id) }
        if !pages.isEmpty { pages[0] += rest.map(\.id) }
        return pages
    }()

    static let charms = (Catalog.rules?.charms ?? []).map(\.id)
    static let rods = Rod.allCases.map(\.rawValue)
    static let all = Set(pieces.flatMap { $0 } + charms + rods)
}

struct FishBook: View {
    @Environment(\.dismiss) var dismiss
    @State private var page = 0
    @State private var picked: String?
    @State private var painting = false
    @State private var repaints = 0

    var body: some View {
        let meta = Meta()
        let seen = meta.seen.union(meta.caught), shiny = meta.shiny
        let items = page < 4 ? Book.pieces[page] : page == 4 ? Book.charms : Book.rods
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(loc("FISH BOOK")).font(Art.pixel(24))
                    Spacer()
                    Text("\(seen.intersection(Book.all).count)/\(Book.all.count)  ✨\(shiny.count)").font(Art.pixel(16))
                        .accessibilityIdentifier("book.count")
                }
                .foregroundStyle(Art.paper)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(0..<6, id: \.self) { n in
                        Button { page = n; picked = nil } label: {
                            Text(n < 4 ? Catalog.spot(n) : n == 4 ? loc("Charms") : loc("Rods"))
                                .font(Art.pixel(12)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity).padding(.horizontal, 4).padding(.vertical, 8)
                                .background(page == n ? Art.brass : Art.paper)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("book.page.\(n)")
                    }
                }
                WoodButton(title: loc("MY FISH"), gold: true) { painting = true }.accessibilityIdentifier("book.mine")
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(items, id: \.self) { id in
                            let known = seen.contains(id)
                            Button { picked = known ? id : nil } label: {
                                VStack(spacing: 4) {
                                    SymbolIcon(kind: id, size: 48)
                                        .saturation(known ? 1 : 0)
                                        .brightness(known ? 0 : -0.9)
                                    Text(known ? Catalog.name(id) : "???").font(Art.pixel(11)).lineLimit(1)
                                        .minimumScaleFactor(0.6)
                                    Text(shiny.contains(id) ? "✨" : " ").font(.system(size: 11))
                                }
                                .foregroundStyle(.black).frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(picked == id ? Color.yellow : Art.paper)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let picked {
                    VStack(spacing: 4) {
                        Text(Catalog.name(picked)).font(Art.pixel(14))
                        Text(describe(picked)).font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.center)
                        if let cm = meta.sizes[picked] {
                            Text(locf("Best: %d cm", cm)).font(Art.pixel(13)).accessibilityIdentifier("book.size")
                        }
                    }
                    .foregroundStyle(.black).frame(maxWidth: .infinity).padding(10).background(Art.paper)
                    .accessibilityIdentifier("book.detail")
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("book.close")
            }
            .padding(18)
            .id(repaints)
            .sheet(isPresented: $painting, onDismiss: { repaints += 1 }) { MyFishList() }
        }
    }

    private func describe(_ id: String) -> String {
        if let rod = Rod(rawValue: id) { return Catalog.rod(rod) }
        if let charm = Catalog.rules?.charm(id) { return Catalog.charm(charm) }
        return Catalog.rules?.symbol(id).map(Catalog.effect) ?? ""
    }
}

struct ShareCard: View {
    let score, passed, tides: Int
    let won: Bool
    let items: Bool
    let code, spot: String
    let level: Int
    let fish: [String]
    let best: CastRecord?

    var body: some View {
        VStack(spacing: 10) {
            Text(won ? loc("CAUGHT THE BOSS!") : "PondQuest").font(Art.pixel(22)).foregroundStyle(Art.paper)
            Text("\(spot) · \(locf("Lv %d", level + 1))").font(Art.pixel(14)).foregroundStyle(Art.paper)
            Text((passed > tides ? locf("%1$d pts · %2$d endless tides", score, passed - tides)
                  : locf("%1$d pts · %2$d/%3$d tides", score, passed, tides)) + (items ? " ✨" : ""))
                .font(Art.pixel(18)).foregroundStyle(.yellow)
            HStack(spacing: 4) {
                ForEach(fish.prefix(6), id: \.self) { SymbolIcon(kind: $0, size: 40) }
            }
            if let best, best.points > 0 {
                Text(locf("Best cast +%d", best.points)).font(Art.pixel(14)).foregroundStyle(Art.paper)
                MiniBoard(cast: best, size: 34)
            }
            Text(code).font(Art.pixel(34)).foregroundStyle(.black).padding(.horizontal, 16).padding(.vertical, 6)
                .background(Art.brass)
            Text(loc("Same code, same water. Beat me?")).font(Art.pixel(13)).foregroundStyle(Art.paper)
            StoreQR()
            Text(verbatim: Viral.hashtag).font(Art.pixel(13)).foregroundStyle(Art.paper)
        }
        .padding(24).frame(width: 340)
        .background(Art.dusk)
    }
}
