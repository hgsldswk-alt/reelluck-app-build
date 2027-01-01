import XCTest
import ReelLuckEngine
@testable import ReelLuck

final class ReviveResumeTests: XCTestCase {
    @MainActor func testResumePendingReviveWithoutReplayingSettlement() throws {
        let key = UUID().uuidString
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let prefs = try XCTUnwrap(UserDefaults(suiteName: key))
        defer {
            try? FileManager.default.removeItem(at: dir)
            prefs.removePersistentDomain(forName: key)
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("run.json")
        let meta = Meta(store: prefs)
        let open = { @MainActor in GameModel(directory: dir, reduceMotion: true, meta: meta) }
        var run = try Game(code: ChallengeCode("800057"))
        for attempt in 0...1 {
            for _ in 0..<4 {
                try run.apply(.draw)
                try run.apply(.collect(line: 1))
                try run.apply(.pick(nil))
            }
            let plan = AutoPlan.best(for: run)
            try run.apply(.finish(plan), savingTo: url)
            XCTAssertEqual(run.state.phase, .lost)
            if attempt == 0 {
                let bytes = try Data(contentsOf: url)
                let resumed = open()
                XCTAssertEqual(resumed.game, run)
                XCTAssertTrue(try XCTUnwrap(open().game).canRevive)
                XCTAssertEqual(try Data(contentsOf: url), bytes)
                XCTAssertNil(prefs.object(forKey: "meta.bestScore"))
                resumed.goHome()
                XCTAssertNil(open().game)
                try bytes.write(to: url, options: .atomic)
                run = try XCTUnwrap(open().game)
                try run.apply(.revive, savingTo: url)
                XCTAssertEqual(open().game, run)
                XCTAssertEqual(run.state.itemsUsed, 1)
            } else {
                XCTAssertFalse(run.canRevive)
                XCTAssertNil(open().game)
            }
        }
    }
}
