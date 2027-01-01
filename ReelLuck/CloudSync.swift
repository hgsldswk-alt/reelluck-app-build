import Foundation

enum CloudSync {
    private static let sets = ["meta.caught", "meta.shiny", "meta.seen", "meta.rodsWon", "meta.challengesWon", "meta.trophies"]
    private static let records = ["meta.wins.0", "meta.wins.1", "meta.wins.2", "meta.wins.3",
                                  "meta.bestScore", "meta.bestCast", "meta.endlessBest", "meta.bestStreak"]

    static func start() {
        guard !Meta.testing else { return }
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: NSUbiquitousKeyValueStore.default, queue: .main) { _ in merge() }
        NSUbiquitousKeyValueStore.default.synchronize()
        merge()
    }

    static func merge(local: UserDefaults = .standard) {
        guard !Meta.testing else { return }
        let cloud = NSUbiquitousKeyValueStore.default
        for key in sets {
            let mine = Set(local.stringArray(forKey: key) ?? []), theirs = Set(cloud.array(forKey: key) as? [String] ?? [])
            let union = mine.union(theirs).sorted()
            if union.count != mine.count { local.set(union, forKey: key) }
            if union.count != theirs.count { cloud.set(union, forKey: key) }
        }
        for key in records {
            let mine = local.integer(forKey: key), theirs = Int(cloud.longLong(forKey: key))
            if theirs > mine { local.set(theirs, forKey: key) }
            if mine > theirs { cloud.set(Int64(mine), forKey: key) }
        }
        let mySizes = local.dictionary(forKey: "meta.sizes") as? [String: Int] ?? [:]
        let theirSizes = cloud.dictionary(forKey: "meta.sizes") as? [String: Int] ?? [:]
        let sizes = mySizes.merging(theirSizes) { max($0, $1) }
        if sizes != mySizes { local.set(sizes, forKey: "meta.sizes") }
        if sizes != theirSizes { cloud.set(sizes, forKey: "meta.sizes") }
        let mine = local.string(forKey: "meta.lastDaily"), theirs = cloud.string(forKey: "meta.lastDaily")
        if number(theirs) > number(mine) {
            local.set(theirs, forKey: "meta.lastDaily")
            local.set(Int(cloud.longLong(forKey: "meta.streak")), forKey: "meta.streak")
        } else if let mine, number(mine) > number(theirs) {
            cloud.set(mine, forKey: "meta.lastDaily")
            cloud.set(Int64(local.integer(forKey: "meta.streak")), forKey: "meta.streak")
        }
    }

    private static func number(_ day: String?) -> Int {
        let p = (day ?? "").split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? p[0] * 10_000 + p[1] * 100 + p[2] : 0
    }
}
