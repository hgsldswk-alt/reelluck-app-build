import CoreImage
import SwiftUI
import XCTest
@testable import ReelLuck

final class ViralTests: XCTestCase {
    @MainActor func testSharedPicturesCarryAReadableStoreCode() throws {
        let cards: [(String, UIImage?)] = [
            ("score", render(ShareCard(score: 1280, passed: 5, tides: 5, won: true, items: false, code: "40000B",
                                       spot: "Still Lake", level: 0, fish: ["minnow", "carp"], best: nil))),
            ("painting", render(FishCard(art: FishArt(name: "Goldie", target: "carp", pixels: FishArt.shape))))
        ]
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        for (name, image) in cards {
            let picture = try XCTUnwrap(image?.cgImage, name)
            let codes = detector.features(in: CIImage(cgImage: picture)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            XCTAssertEqual(codes, [Viral.storeURL], name)
        }
    }

    @MainActor private func render(_ view: some View) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }

    func testReviewIsAskedOnceAfterTheSecondWin() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        XCTAssertFalse(Viral.shouldAskReview(wins: 1, store: store))
        XCTAssertTrue(Viral.shouldAskReview(wins: 2, store: store))
        XCTAssertFalse(Viral.shouldAskReview(wins: 3, store: store))
    }

    func testOwnChallengesKeepTheBestScoreAndForget() throws {
        let meta = Meta(store: try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString)))
        meta.keep("40000B", name: "Dock race")
        meta.keep("40000B", name: "again")
        XCTAssertEqual(meta.custom.map(\.name), ["Dock race"])
        meta.recordCustom("40000B", 90, withItems: true)
        meta.recordCustom("40000B", 10, withItems: false)
        XCTAssertEqual(meta.custom.first?.best, 90)
        let message = try XCTUnwrap(meta.custom.first?.message)
        XCTAssertTrue(message.contains("40000B") && message.contains(Viral.storeURL), message)
        XCTAssertEqual(Viral.codes(in: message), ["40000B"])
        XCTAssertTrue(message.contains(loc("(with items)")))
        meta.recordCustom("40000B", 90, withItems: false)
        meta.recordCustom("40000B", 90, withItems: true)
        XCTAssertEqual(meta.custom.first?.bestWithItems, false)
        meta.forget("40000B")
        XCTAssertTrue(meta.custom.isEmpty)
    }

    func testCodeIsFoundInsideAWholeMessage() {
        XCTAssertEqual(Viral.hashtag, "#PondQuest")
        let message = "PondQuest 120 pts — code 7K3F9Q. Can you beat me? \(Viral.hashtag)\nhttps://apps.apple.com/app/id6850933555"
        XCTAssertEqual(Viral.codes(in: message), ["7K3F9Q"])
        XCTAssertEqual(Viral.codes(in: "nothing to paste here"), [])
    }

    func testPaintingSurvivesAChatMessage() {
        let fish = FishArt(name: "Goldie", target: "carp", pixels: FishArt.shape)
        let pasted = "look at this!\n" + fish.shareCode + "\nhttps://apps.apple.com/app/id6850933555"
        let back = FishArt(shareText: pasted)
        XCTAssertEqual(back?.name, "Goldie")
        XCTAssertEqual(back?.target, "carp")
        XCTAssertEqual(back?.pixels, FishArt.shape)
        XCTAssertNil(FishArt(shareText: "RLFISH:not-a-fish"))
    }
}
