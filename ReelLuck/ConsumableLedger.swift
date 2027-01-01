import CryptoKit
import Foundation

@MainActor
struct ConsumableLedger {
    enum Failure: Error { case invalidQuantity, invalidPack, invalidInventory, overflow, empty }

    struct Reservation: Codable, Equatable {
        let item: String
        let after: Data
    }

    struct Snapshot: Codable, Equatable {
        var balances: [String: Int]
        var processed: Set<String>
        var reservation: Reservation? = nil

        var counts: [Item: Int] {
            Dictionary(uniqueKeysWithValues: Item.allCases.map { ($0, balances[$0.rawValue, default: 0]) })
        }
    }

    let url: URL
    let defaults: UserDefaults
    var runURL: URL { url.deletingLastPathComponent().appendingPathComponent("run.json") }

    func read() throws -> Snapshot {
        var result: Snapshot
        var imported = false
        do {
            let data = try Data(contentsOf: url)
            result = try JSONDecoder().decode(Snapshot.self, from: data)
        } catch let e as CocoaError where e.code == .fileReadNoSuchFile {
            let old = Item.allCases.map { ($0.rawValue, defaults.integer(forKey: "item.\($0.rawValue)")) }
            result = Snapshot(balances: Dictionary(uniqueKeysWithValues: old),
                              processed: Set(defaults.stringArray(forKey: "item.granted") ?? []))
            imported = true
        }
        guard Item.allCases.allSatisfy({ (result.balances[$0.rawValue] ?? -1) >= 0 }) else {
            throw Failure.invalidInventory
        }
        if imported { try commit(result) }
        if let pending = result.reservation {
            let current: Data?
            do { current = try Data(contentsOf: runURL) }
            catch let e as CocoaError where e.code == .fileReadNoSuchFile { current = nil }
            guard pending.after.count == SHA256.Digest.byteCount,
                  let count = result.balances[pending.item], count < Int.max,
                  Item(rawValue: pending.item) != nil else { throw Failure.invalidInventory }
            if current.map({ Data(SHA256.hash(data: $0)) }) != pending.after {
                result.balances[pending.item] = count + 1
            }
            result.reservation = nil
            try commit(result)
        }
        return result
    }

    private func commit(_ snapshot: Snapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        for (item, value) in snapshot.counts { defaults.set(value, forKey: "item.\(item.rawValue)") }
        defaults.set(snapshot.processed.sorted(), forKey: "item.granted")
    }

    func deliver(id: UInt64, product: String, quantity: Int, revoked: Bool) throws -> Snapshot {
        guard let pack = Store.packs.first(where: { $0.id == product }), !pack.grants.isEmpty else {
            throw Failure.invalidPack
        }
        guard quantity > 0 else { throw Failure.invalidQuantity }
        var next = try read()
        guard next.processed.insert(String(id)).inserted else { return next }
        if !revoked {
            for (item, units) in pack.grants {
                let (delta, multiplied) = units.multipliedReportingOverflow(by: quantity)
                let (total, added) = next.balances[item.rawValue, default: 0].addingReportingOverflow(delta)
                guard !multiplied, !added, delta > 0 else { throw Failure.overflow }
                next.balances[item.rawValue] = total
            }
        }
        try commit(next)
        return next
    }

    func spend(_ item: Item, saving run: Data) throws -> Snapshot {
        let previous = try read()
        var next = previous
        guard next.balances[item.rawValue, default: 0] > 0 else { throw Failure.empty }
        let old = try Data(contentsOf: runURL)
        guard run != old else { throw Failure.invalidInventory }
        next.balances[item.rawValue, default: 0] -= 1
        next.reservation = Reservation(item: item.rawValue, after: Data(SHA256.hash(data: run)))
        try commit(next)
        do {
            try run.write(to: runURL, options: .atomic)
        } catch {
            try? commit(previous)
            throw error
        }
        next.reservation = nil
        try? commit(next)
        return next
    }
}
