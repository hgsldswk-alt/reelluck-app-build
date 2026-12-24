import XCTest
import ReelLuckEngine
@testable import ReelLuck

final class AutoPlanTests: XCTestCase {
    func testPlansAreAlwaysLegalAcrossSeeds() throws {
        var delivered = 0
        for seed in UInt16(0)..<UInt16(200) {
            var game = try Game(seed: seed, version: Rules.latestVersion)
            while game.state.phase == .ready, game.state.cast < game.castsAllowed {
                try game.apply(.draw)
                let best = Game.lines.indices.max { a, b in
                    ((try? game.preview(line: a).fish.count) ?? 0) < ((try? game.preview(line: b).fish.count) ?? 0)
                } ?? 0
                try game.apply(.collect(line: best))
                if game.state.phase == .draft { try game.apply(.pick(game.state.offer.first)) }
            }
            let plan = AutoPlan.best(for: game)
            XCTAssertNoThrow(try game.bill(plan), "seed \(seed)")
            delivered += plan.count
        }
        XCTAssertGreaterThan(delivered, 0)
    }

    func testChallengeCodeRoundTripsThroughTheModel() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = await GameModel(directory: dir)
        let ok = await model.newRun(code: "40000B")
        XCTAssertTrue(ok)
        let text = await model.challengeText
        XCTAssertEqual(text, "40000B")
        let bad = await model.newRun(code: "20000Q")
        XCTAssertFalse(bad, "version-1 codes must be rejected after the v2 rules")
        await model.newRun(seed: 0)
        let latest = await model.challengeText
        XCTAssertEqual(latest.first, "8", "new runs use the v4 rules")
    }
}
