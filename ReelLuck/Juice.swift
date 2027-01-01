import AVFoundation
import SwiftUI
import UIKit
import ReelLuckEngine

@MainActor
final class SoundKit {
    static let shared = SoundKit()
    private var cache: [String: Data] = [:]
    private var players: [AVAudioPlayer] = []

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    func thunk() { play("thunk", [(150, 0.07)]) }
    func fanfare() { play("fanfare", [(523, 0.09), (659, 0.09), (784, 0.09), (1047, 0.25)]) }
    func win() { play("win", [(523, 0.12), (523, 0.06), (523, 0.06), (698, 0.18), (880, 0.35)]) }
    func lose() { play("lose", [(392, 0.18), (330, 0.18), (262, 0.4)]) }

    private func play(_ name: String, _ notes: [(Double, Double)]) {
        let data = cache[name] ?? Self.wav(notes)
        cache[name] = data
        guard let player = try? AVAudioPlayer(data: data) else { return }
        player.volume = 0.3
        players.removeAll { !$0.isPlaying }
        players.append(player)
        player.play()
    }

    private static func wav(_ notes: [(Double, Double)]) -> Data {
        let rate = 22050
        var samples: [Int16] = []
        for (freq, seconds) in notes {
            let n = Int(Double(rate) * seconds)
            for i in 0..<n {
                let t = Double(i) / Double(rate)
                let envelope = 1 - Double(i) / Double(n)
                let wave = sin(2 * Double.pi * freq * t) >= 0 ? 0.5 : -0.5
                samples.append(Int16(wave * envelope * Double(Int16.max)))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ x: T) { withUnsafeBytes(of: x.littleEndian) { data.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + size)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(size)
        samples.forEach { put($0) }
        return data
    }
}

enum Haptics {
    @MainActor static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    @MainActor static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

struct Celebration {
    struct Fish {
        let cell: Int
        let kind: String
    }
    let line: Int
    let second: Int?
    let extra: Int?
    let fish: [Fish]
    let note: String?
    let total: Int
    let bonus: Int
    let points: Int
    let sizes: [String: Int]
    let shiny: Set<String>
    let start: Date

    private static let stagger = 0.12, flight = 0.46
    var landedAt: Double { fish.isEmpty ? 0 : Self.flight + Double(fish.count - 1) * Self.stagger }
    var duration: Double { max(0.85, landedAt + (note == nil ? 0.36 : 0.85)) }

    func progress(cell: Int, at date: Date) -> Double {
        guard let i = fish.firstIndex(where: { $0.cell == cell }) else { return 0 }
        return min(1, max(0, (date.timeIntervalSince(start) - Double(i) * Self.stagger) / Self.flight))
    }
}

struct CatchReceipt: View {
    let info: Celebration
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                SymbolIcon(kind: "c_creel", size: 24)
                Text(loc("This tide's catch"))
                Text("×\(info.fish.count)")
                if info.bonus > 0 { CoinLabel(value: info.bonus, size: 12) }
                if info.points > 0 { Text(locf("+%d pts", info.points)) }
            }
            .font(Art.pixel(15)).lineLimit(1).minimumScaleFactor(0.75)
            if let note = info.note {
                Text(note).font(Art.pixel(13)).multilineTextAlignment(.center)
                    .accessibilityIdentifier("catch.note")
            }
        }
        .foregroundStyle(Art.paper)
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(Color.black.opacity(0.32))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("catch.receipt")
    }
}

struct TutorialHint: View {
    let phase: Phase
    let cast: Int

    var text: String {
        switch phase {
        case .ready: return loc(cast == 0 ? "Tap CAST: your pond jumps onto the squares." : "Fill the order tags, then deliver.")
        case .board: return loc("Pick 1 line. Only that line goes in your basket.")
        case .draft: return loc("Take a piece to make your pond stronger, or skip.")
        case .charm: return loc("A charm works for the rest of the run.")
        case .shop: return loc("Buy fish for the next orders.")
        case .won, .lost: return ""
        }
    }

    var body: some View {
        if !text.isEmpty {
            Text("👉 " + text).font(Art.pixel(13)).foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color.yellow)
                .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 3))
                .allowsHitTesting(false)
                .accessibilityIdentifier("tutorial.hint")
        }
    }
}
