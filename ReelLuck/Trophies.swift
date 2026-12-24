import SwiftUI
import ReelLuckEngine

struct Trophy: Identifiable, Equatable {
    let id: String
    let title: String
    let icon: String
    let value, goal: Int
    var done: Bool { value >= goal }
}

enum Trophies {
    static func all(_ meta: Meta = Meta()) -> [Trophy] {
        let seen = meta.seen.union(meta.caught).intersection(Book.all)
        let fish = meta.caught.filter { Catalog.rules?.symbol($0)?.effect == .fish }.count
        let wins = (0..<4).map { meta.wins($0) }
        let bosses = Book.pieces.indices.flatMap { spot in
            (try? Rules.v4(location: UInt8(spot)))?.bosses ?? []
        }
        let spotIcons = ["king", "b_taimen", "b_leviathan", "b_abyssangler"]
        var out: [Trophy] = []
        func add(_ key: String, _ goals: [Int], _ value: Int, _ icon: String, _ title: (Int) -> String) {
            for goal in goals {
                out.append(Trophy(id: "\(key).\(goal)", title: title(goal), icon: icon, value: min(value, goal), goal: goal))
            }
        }
        add("book", [25, 60, 120, 200, 300, 380], seen.count, "king") { locf("See %d things in the fish book", $0) }
        add("fish", [10, 30, 60, 90], fish, "carp") { locf("Land %d kinds of fish", $0) }
        add("shiny", [1, 5, 15, 40], meta.shiny.count, "minnow") { locf("Find %d shiny fish", $0) }
        for spot in 0..<4 {
            out.append(Trophy(id: "water.\(spot)", title: locf("Win at %@", Catalog.spot(spot)), icon: spotIcons[spot],
                              value: min(1, wins[spot]), goal: 1))
            out.append(Trophy(id: "master.\(spot)", title: locf("Master %@", Catalog.spot(spot)), icon: spotIcons[spot],
                              value: wins[spot], goal: 8))
        }
        add("level", [2, 4, 6], wins.max() ?? 0, "king") { locf("Win a run at level %d", $0) }
        for boss in bosses {
            out.append(Trophy(id: "boss.\(boss)", title: locf("Land %@", Catalog.name(boss)), icon: boss,
                              value: meta.caught.contains(boss) ? 1 : 0, goal: 1))
        }
        let rods = meta.rodsWon
        for rod in Rod.allCases {
            out.append(Trophy(id: "rod.\(rod.rawValue)", title: locf("Win while holding the %@", Catalog.name(rod.rawValue)),
                              icon: rod.rawValue, value: rods.contains(rod.rawValue) ? 1 : 0, goal: 1))
        }
        add("streak", [3, 7, 14, 30], meta.bestStreak, "perch") { locf("Daily catch %d days in a row", $0) }
        add("score", [80, 130, 200, 300], meta.bestScore, "pike") { locf("Score %d points in one run", $0) }
        add("cast", [20, 40, 60, 100], meta.bestCast, "coin") { locf("Take %d coins in one cast", $0) }
        add("endless", [1, 3, 5, 10], meta.endlessBest, "tench") { locf("Survive %d endless tides", $0) }
        add("challenge", [1, 5, 10, 20], meta.challengesWon.count, "b_sturgeon") { locf("Beat %d challenges", $0) }
        return out
    }

    static func unlockNew(_ meta: Meta = Meta()) -> [Trophy] {
        let known = meta.trophies
        let new = all(meta).filter { $0.done && !known.contains($0.id) }
        if !new.isEmpty { meta.trophies = known.union(new.map(\.id)) }
        return new
    }
}

struct TrophyList: View {
    @Environment(\.dismiss) private var dismiss
    @State var shared: Trophy?

    var body: some View {
        let all = Trophies.all()
        let list = all.filter(\.done) + all.filter { !$0.done }
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(loc("TROPHIES")).font(Art.pixel(22))
                    Spacer()
                    Text("\(list.filter(\.done).count)/\(list.count)").font(Art.pixel(16)).accessibilityIdentifier("trophy.count")
                }
                .foregroundStyle(Art.paper)
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(list) { trophy in
                            if trophy.done {
                                Button { shared = trophy } label: { row(trophy) }.buttonStyle(.plain)
                                    .accessibilityIdentifier("trophy.done")
                            } else {
                                row(trophy)
                            }
                        }
                    }
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("trophy.close")
            }
            .padding(18)
        }
        .sheet(item: $shared) { MilestoneSheet(trophy: $0) }
    }

    private func row(_ t: Trophy) -> some View {
        HStack(spacing: 10) {
            SymbolIcon(kind: t.icon, size: 34).saturation(t.done ? 1 : 0).opacity(t.done ? 1 : 0.6)
            VStack(alignment: .leading, spacing: 4) {
                Text(t.title).font(.system(size: 14, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                if t.goal > 1 {
                    HStack(spacing: 6) {
                        ProgressView(value: Double(t.value), total: Double(t.goal)).tint(Art.wood)
                        Text("\(t.value)/\(t.goal)").font(Art.pixel(11))
                    }
                }
            }
            Spacer(minLength: 0)
            if t.done {
                Text("★").font(.system(size: 22)).foregroundStyle(Art.brass)
                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .bold))
            }
        }
        .foregroundStyle(.black)
        .padding(10)
        .background(t.done ? Color(red: 0.99, green: 0.93, blue: 0.62) : Art.paper)
        .accessibilityElement(children: .combine)
    }
}

struct TrophyToast: View {
    let trophy: Trophy

    var body: some View {
        HStack(spacing: 10) {
            SymbolIcon(kind: trophy.icon, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc("Trophy unlocked!")).font(Art.pixel(13)).foregroundStyle(.yellow)
                Text(trophy.title).font(.system(size: 13, weight: .bold)).foregroundStyle(.white).lineLimit(2)
            }
        }
        .padding(10)
        .background(.black.opacity(0.85))
        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trophy.toast")
    }
}
