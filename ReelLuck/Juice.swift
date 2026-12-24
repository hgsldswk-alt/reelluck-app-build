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
    func coin(_ step: Int) {
        let f = 660 * pow(1.12, Double(min(step, 8)))
        play("coin\(min(step, 8))", [(f, 0.05), (f * 1.5, 0.08)])
    }
    func fanfare() { play("fanfare", [(523, 0.09), (659, 0.09), (784, 0.09), (1047, 0.25)]) }
    func chomp() { play("chomp", [(220, 0.07), (110, 0.11)]) }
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

struct Celebration: Equatable {
    let line: Int
    let cells: [Int]
    let values: [Int]
    let total: Int
    let banner: String?
    let shiny: [String]
    let caught: Set<Int>
    let bonus: Int
    var step = 0
    var showBanner = false
    var second: Int?
    var extra: Int?
    var note: String?

    var big: Bool { total >= 20 || !shiny.isEmpty || banner?.hasPrefix("×") == true }
    var running: Int { values.prefix(step).reduce(0, +) + (showBanner ? bonus : 0) }

    static func banner(_ haul: Haul) -> String? {
        if haul.multiplier > 1 { return locf("×%d CATCH!", haul.multiplier) }
        let kinds = Dictionary(grouping: haul.fish, by: \.kind).values.map(\.count)
        if (kinds.max() ?? 0) >= 3 { return loc("FULL SCHOOL!") }
        if haul.fish.count >= 3 { return loc("TRIPLE CATCH!") }
        if !haul.bites.isEmpty { return loc("CHOMP!") }
        if haul.coins > 0 { return loc("TREASURE!") }
        if haul.points > 0 { return loc("BONUS POINTS!") }
        if (kinds.max() ?? 0) == 2 { return loc("DOUBLE UP!") }
        return nil
    }
}

struct CatchOverlay: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let c = model.celebration {
            ZStack {
                VStack(spacing: 6) {
                    if c.showBanner, let banner = c.banner {
                        Text(banner).font(Art.pixel(c.big ? 34 : 26)).foregroundStyle(.yellow)
                            .shadow(color: .black, radius: 0, x: 3, y: 3)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Art.wood)
                            .overlay(Rectangle().strokeBorder(Color.yellow, lineWidth: 4))
                            .modifier(Slam())
                            .accessibilityIdentifier("catch.banner")
                    }
                    ForEach(c.showBanner ? c.shiny : [], id: \.self) { kind in
                        Text(locf("✨ SHINY %@! ✨", Catalog.name(kind).uppercased())).font(Art.pixel(16)).foregroundStyle(.white)
                            .shadow(color: .black, radius: 0, x: 2, y: 2)
                            .modifier(Slam())
                    }
                    if c.showBanner, let note = c.note {
                        Text(note).font(Art.pixel(16)).foregroundStyle(.white).multilineTextAlignment(.center)
                            .shadow(color: .black, radius: 0, x: 2, y: 2)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Art.plank)
                            .modifier(Slam())
                            .accessibilityIdentifier("catch.note")
                    }
                }
                HStack(spacing: 6) {
                    SymbolIcon(kind: "coin", size: c.big ? 40 : 30)
                    Text("+\(c.running)").font(Art.pixel(c.big ? 44 : 32)).foregroundStyle(Art.paper)
                        .contentTransition(.numericText())
                        .shadow(color: .black, radius: 0, x: 3, y: 3)
                        .accessibilityIdentifier("catch.total")
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Art.wood.opacity(0.92))
                .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 4))
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { model.skipCelebration() }
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: c.step)
        }
    }
}

struct Slam: ViewModifier {
    @State private var landed = false
    func body(content: Content) -> some View {
        content.scaleEffect(landed ? 1 : 2.6).rotationEffect(.degrees(landed ? 0 : -8)).opacity(landed ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.24, dampingFraction: 0.5)) { landed = true } }
    }
}

struct Shake: GeometryEffect {
    var trigger: CGFloat
    var animatableData: CGFloat {
        get { trigger }
        set { trigger = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = trigger - floor(trigger)
        let decay: CGFloat = t == 0 ? 0 : 1 - t
        return ProjectionTransform(CGAffineTransform(translationX: 10 * sin(t * .pi * 8) * decay, y: 0))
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
