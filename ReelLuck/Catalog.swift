import Foundation
import ReelLuckEngine

func loc(_ key: String) -> String { NSLocalizedString(key, comment: "") }

func locf(_ key: String, _ args: CVarArg...) -> String { String(format: loc(key), locale: .current, arguments: args) }

enum Catalog {
    static let rules = try? Rules.lake(version: Rules.latestVersion)

    private static let english: [String: String] = {
        var out: [String: String] = [:]
        for s in rules?.symbols ?? [] { out[s.id] = s.name }
        for c in rules?.charms ?? [] { out[c.id] = c.name }
        for r in rules?.rods ?? [] { out[r.id.rawValue] = r.name }
        return out
    }()

    private static let names: [String: String] = {
        guard let language = Bundle.main.preferredLocalizations.first,
              let url = Bundle.main.url(forResource: "names", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return all[language] ?? [:]
    }()

    static func name(_ key: String) -> String { names[key] ?? english[key] ?? key }

    static let spotNames = ["Still Lake", "Rushing River", "Open Sea", "The Abyss"]
    static func spot(_ n: Int) -> String { loc(spotNames[max(0, min(3, n))]) }

    static func difficulty(_ level: Int) -> String {
        let steps = ["Calm water", "Shop prices +1", "Missed orders cost 2 more", "Two junk pieces in your pond",
                     "Start with 0 coins and carry 3 fewer", "One fewer shop special",
                     "One fewer cast in the boss tide", "One fewer free choice"]
        return loc(steps[max(0, min(7, level))])
    }

    static func rod(_ rod: Rod) -> String {
        switch rod {
        case .reroll: return loc("Respin one square")
        case .hold: return loc("Keep one square for the next cast")
        case .double: return loc("Add one fish from a second line")
        case .grow: return loc("Make a fish one size bigger")
        case .recast: return loc("Cast the whole net again")
        case .swap: return loc("Swap two squares")
        case .sweep: return loc("Throw junk, birds or drains out")
        case .clone: return loc("Copy a fish into your pond")
        }
    }

    static func effect(_ s: SymbolRule) -> String {
        var parts: [String] = []
        if let n = s.school { parts.append(locf("+%1$d for each other %2$@ in the line", n, name(s.id))) }
        if let set = s.set { parts.append(locf("+%1$d with %2$d %3$@ in the line", set.bonus, set.count, colorFish(set.color))) }
        if let spot = s.spot {
            parts.append(locf(spot.corner ? "+%d when caught in a corner" : "+%d when caught in the center", spot.bonus))
        }
        if let n = s.lone { parts.append(locf("+%d if it is the only fish in the line", n)) }
        if let spawn = s.spawn { parts.append(locf("%1$d%% to leave a %2$@ behind", spawn.percent, name(spawn.id))) }
        if s.ripen != nil { parts.append(loc("Grows while it waits on the reels")) }
        if let faces = s.dice { parts.append(locf("Worth 1–%d, rolled every cast", faces)) }
        if s.color == "wild" { parts.append(loc("Counts as any color")) }
        if let t = s.eats { parts.append(locf("Eats %@ for twice its price", target(t))) }
        let power = s.power ?? 0
        switch s.effect {
        case .add: parts.append(locf("%1$@ +%2$d", s.target.map(target) ?? loc("every fish"), power))
        case .multiply: parts.append(locf("%1$@ ×%2$d", s.target.map(target) ?? loc("every fish"), power))
        case .bird:
            let prey = s.target.map(target) ?? loc("any fish")
            parts.append(locf("Eats %1$@ and pays %2$d coins", prey, power))
            if s.growSelf != nil { parts.append(loc("pays one more each time")) }
        case .grow: parts.append(locf("Fish in the line grow +%d", power))
        case .chest: parts.append(s.fry != nil ? loc("Opens into fish and junk, then gone") : locf("%d coins, then gone", power))
        case .timer: parts.append(locf("%1$d coins every %2$d times it shows up", power, s.every ?? 3))
        case .dice: parts.append(locf("1–%d coins when in the line", power))
        case .arrow: parts.append(locf("Pulls in the fish it points at, ×%d", power))
        case .drain: parts.append(locf("Every fish in the line −%d", power))
        case .junk: parts.append(loc("Takes up space"))
        case .boss: parts.append(loc("Catch it in the last tide to win"))
        case .fish, .grass, .tool: break
        }
        parts += (s.abilities ?? []).map { ability($0, own: s) }
        guard !parts.isEmpty else { return loc("A plain fish") }
        let text = parts.joined(separator: " · ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func charm(_ c: CharmRule) -> String {
        var parts = (c.abilities ?? []).map { ability($0, own: nil) }
        for (key, n) in (c.flags ?? [:]).sorted(by: { $0.key < $1.key }) { parts.append(flag(key, n)) }
        return parts.joined(separator: " · ")
    }

    static func ability(_ a: Ability, own: SymbolRule?) -> String {
        let self_ = (own?.size ?? 0) > 0
        let to = a.to.map(target) ?? loc(self_ ? "this fish" : "every fish")
        var main: [String] = []
        if let v = a.price { main.append(locf(v >= 0 ? "%1$@ +%2$d" : "%1$@ −%2$d", to, abs(v))) }
        if let v = a.times { main.append(locf("%1$@ ×%2$d", to, v)) }
        if let v = a.grow { main.append(locf("%1$@ grows +%2$d", to, v)) }
        if let v = a.coins { main.append(locf("+%d coins", v)) }
        if let v = a.points { main.append(locf("+%d pts", v)) }
        if let s = a.spawn { main.append(locf("%1$d%% to add a %2$@", s.percent, name(s.id))) }
        let per = a.per.map(perText) ?? ""
        var conds = (a.cond ?? []).compactMap { condition($0, skipping: a.to) }
        if a.on == "tide" { conds.append(loc("after each tide")) }
        let text = locf("%1$@ %2$@ %3$@", main.joined(separator: loc(", ")), per, conds.joined(separator: loc(", ")))
        let line = text.split(separator: " ").joined(separator: " ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    private static func perText(_ per: String) -> String {
        switch per {
        case "water": return loc("per open-water cell")
        case "tool": return loc("per other tool")
        case "drain": return loc("per junk piece")
        case "same": return loc("per matching piece")
        case "fish": return loc("per other fish")
        case "red", "blue", "gold": return locf("per other %@", colorFish(per))
        case "big": return loc("per other big fish")
        case "order": return loc("per order")
        default: break
        }
        let halves = per.split(separator: ":").map(String.init)
        let rest = halves.count == 2 ? halves[1].split(separator: "/").map(String.init) : []
        guard rest.count == 2, let step = Int(rest[1]) else { return "" }
        let what: String
        switch rest[0] {
        case "species": what = loc("species")
        case "all": what = loc("pieces")
        case "fish": what = loc("fish")
        case "junk": what = loc("junk")
        case "size1", "size2", "size3": what = locf("size-%d fish", Int(rest[0].dropFirst(4)) ?? 1)
        default: what = colorFish(rest[0])
        }
        return locf(halves[0] == "basket" ? "per %1$d %2$@ in the basket" : "per %1$d %2$@ in the pond", step, what)
    }

    private static func condition(_ c: String, skipping to: Target?) -> String? {
        let split = c.split(separator: ":", maxSplits: 1).map(String.init)
        let arg = split.count > 1 ? split[1] : ""
        let n = Int(arg) ?? 0
        switch split.first ?? "" {
        case "row": return loc("on a row")
        case "col": return loc("on a column")
        case "diag": return loc("on a diagonal")
        case "top": return loc("on the top row")
        case "middle": return loc("on the middle row")
        case "bottom": return loc("on the bottom row")
        case "first": return loc("on the first cast")
        case "last": return loc("on the last cast")
        case "odd": return loc("on odd casts")
        case "even": return loc("on even casts")
        case "full": return loc("with 3 fish")
        case "lone": return loc("with only 1 fish")
        case "trio": return loc("with 3 different colors")
        case "mono": return loc("with 3 fish of one color")
        case "pair": return loc("with a matching pair")
        case "samesize": return loc("with 3 fish of one size")
        case "water": return loc("with open water in the line")
        case "tool": return loc("with another tool in the line")
        case "junk": return loc("with junk in the line")
        case "red", "blue", "gold": return locf("with 2+ %@", colorFish(split[0]))
        case "has": return to?.kind == "kind" && to?.value == arg ? nil : locf("with %@ in the line", name(arg))
        case "center": return loc("in the center")
        case "corner": return loc("in a corner")
        case "edge": return loc("on an edge")
        case "pondMax": return locf("while the pond has %d pieces or fewer", n)
        case "pondMin": return locf("while the pond has %d pieces or more", n)
        case "coinsMax": return locf("with %d coins or fewer", n)
        case "coinsMin": return locf("with %d coins or more", n)
        case "basketMin": return locf("with %d+ fish in the basket", n)
        default: return nil
        }
    }

    private static func colorFish(_ color: String) -> String {
        switch color {
        case "red": return loc("red fish")
        case "blue": return loc("blue fish")
        case "gold": return loc("gold fish")
        default: return loc("fish")
        }
    }

    static func target(_ t: Target) -> String {
        switch t.kind {
        case "color": return colorFish(t.value)
        case "size": return locf("size-%d fish", Int(t.value) ?? 1)
        case "any": return loc("every fish")
        case "pos":
            return loc(t.value == "corner" ? "corner fish" : t.value == "center" ? "the center fish" : "edge fish")
        case "other": return loc("other fish")
        default: return name(t.value)
        }
    }

    private static func flag(_ key: String, _ n: Int) -> String {
        switch key {
        case "noDrain": return loc("Drains no longer lower prices")
        case "noBirds": return loc("Birds never take your fish")
        case "carry": return locf("Carry %d more coins between tides", n)
        case "discount": return locf("Shop prices −%d", n)
        case "releaseFree": return loc("Letting pieces go is free")
        case "skip": return locf("+%d coins when you skip a free choice", n)
        case "sale": return locf("+%d coins per fish sold", n)
        case "birdCoins": return locf("Birds pay +%d coins", n)
        case "chestCoins": return locf("Chests pay +%d coins", n)
        case "offer": return locf("+%d free choice after each cast", n)
        case "redraw": return locf("%d free redraw per tide", n)
        case "shopStock": return locf("+%d special in the bait shop", n)
        case "charmOffer": return locf("+%d charm choice after each tide", n)
        case "pack": return locf("Schools bring +%d more", n)
        case "copy": return locf("%d%% to get one extra of a free piece", n)
        case "finalCast": return locf("+%d cast in the boss tide", n)
        case "predator": return locf("Predators earn +%d× their prey", n)
        case "predatorCoins": return locf("+%d coins when a predator eats", n)
        case "birdShy": return loc("Birds only hunt full lines")
        case "birdPoints": return locf("+%d pts when a bird eats", n)
        case "birdFry": return loc("Birds leave a small fish behind")
        case "birdTwice": return loc("Birds eat twice")
        case "orderRed": return locf("Red orders +%d pts", n)
        case "orderBlue": return locf("Blue orders +%d pts", n)
        case "orderGold": return locf("Gold orders +%d pts", n)
        case "orderSize": return locf("Size orders +%d pts", n)
        case "orderPair": return locf("Pair orders +%d pts", n)
        case "penalty": return locf("Missed orders cost %d less", n)
        case "expressBonus": return locf("+%d pts for delivering 2+ orders", n)
        case "perfectBonus": return locf("+%d pts for delivering every order", n)
        case "orderCoins": return locf("+%d coins per order delivered", n)
        case "tidePoints": return locf("+%d pts for each tide cleared", n)
        default: return key
        }
    }

    static func boss(_ m: BossMod) -> String {
        var parts: [String] = []
        if let n = m.casts { parts.append(locf("Casts %+d", n)) }
        if let n = m.junk { parts.append(locf("%d junk pieces join the pond", n)) }
        if let n = m.drain { parts.append(locf("%d drains join the pond", n)) }
        if let n = m.birds { parts.append(locf("%d birds join the pond", n)) }
        if m.noCenter != nil { parts.append(loc("The center square is sealed")) }
        if m.noTools != nil { parts.append(loc("Tools stop working")) }
        switch m.halve {
        case "big"?: parts.append(loc("Big fish are worth half"))
        case "small"?: parts.append(loc("Small fish are worth half"))
        case let color?: parts.append(locf("%@ are worth half", colorFish(color)))
        case nil: break
        }
        switch m.lines {
        case "straight"?: parts.append(loc("Only rows and columns"))
        case "slant"?: parts.append(loc("Only diagonals and middle lines"))
        case "rows"?: parts.append(loc("Only rows"))
        default: break
        }
        if m.noRods != nil { parts.append(loc("Your rods are tangled")) }
        if m.noCoins != nil { parts.append(loc("No coins from the reels")) }
        if m.penalty != nil { parts.append(loc("Missed orders cost double")) }
        if m.noDraft != nil { parts.append(loc("No free pieces")) }
        if m.noCorners != nil { parts.append(loc("Corner fish are worth nothing")) }
        if let n = m.tax { parts.append(locf("Lose %d coin after each cast", n)) }
        if m.noCharms != nil { parts.append(loc("Your charms fall silent")) }
        if m.loner != nil { parts.append(loc("A lone fish slips away")) }
        if m.twoMost != nil { parts.append(loc("At most 2 fish per cast")) }
        if let n = m.capPrice { parts.append(locf("Fish are worth %d at most", n)) }
        if m.noGrow != nil { parts.append(loc("Fish can't grow")) }
        if m.rot != nil { parts.append(loc("Fish left on the reels lose value")) }
        if let n = m.need { parts.append(locf("Deliver at least %d orders", n)) }
        return parts.isEmpty ? loc("Catch it to win") : parts.joined(separator: " · ")
    }
}
