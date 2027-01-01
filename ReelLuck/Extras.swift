import SwiftUI
import ReelLuckEngine

struct SonarView: View {
    let game: Game
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pondReduceMotion) private var reduceMotion
    @State private var shown = false

    private var rows: [(kind: String, count: Int, chance: Double)] {
        Dictionary(grouping: game.state.pond, by: \.kind)
            .compactMap { kind, pieces -> (kind: String, count: Int, chance: Double)? in
                guard let odds = try? game.odds(of: kind) else { return nil }
                return (kind: kind, count: pieces.count, chance: odds.atLeastOne)
            }
            .sorted { $0.chance != $1.chance ? $0.chance > $1.chance : $0.kind < $1.kind }
    }

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                Text(loc("FISH SONAR")).font(Art.pixel(24))
                Text(loc("Chance of showing up on your next cast")).font(Art.pixel(12)).multilineTextAlignment(.center)
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(rows, id: \.kind) { row in
                            HStack(spacing: 8) {
                                SymbolIcon(kind: row.kind, size: 32)
                                Text(Catalog.name(row.kind) + (row.count > 1 ? " ×\(row.count)" : ""))
                                    .font(Art.pixel(13)).lineLimit(1).minimumScaleFactor(0.6)
                                Spacer()
                                Text("\(Int((row.chance * 100).rounded()))%").font(Art.pixel(16))
                            }
                            .foregroundStyle(.black).padding(8)
                            .background {
                                GeometryReader { box in
                                    Art.paper
                                    Art.brass.opacity(0.6).frame(width: box.size.width * (shown ? row.chance : 0))
                                }
                            }
                        }
                    }
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("sonar.close")
            }
            .foregroundStyle(Art.paper)
            .padding(18)
        }
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { shown = true } }
    }
}

struct MiniBoard: View {
    let cast: CastRecord
    let size: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            SymbolIcon(kind: "c_creel", size: size)
            ForEach(cast.haul.fish.prefix(6)) { fish in
                SymbolIcon(kind: fish.kind, size: size)
            }
            if cast.haul.fish.count > 6 { Text("+\(cast.haul.fish.count - 6)").font(Art.pixel(12)) }
        }
        .foregroundStyle(Art.paper)
        .padding(8).background(Art.ink, in: RoundedRectangle(cornerRadius: 10))
    }
}

extension CastRecord {
    var points: Int { haul.fish.reduce(haul.bonus) { $0 + $1.price } }
}

enum FishSize {
    static func roll(_ piece: Piece) -> Int {
        let base = Double(12 + 7 * min(20, max(1, piece.price)))
        let growth = 1 + 0.35 * Double(max(1, piece.size) - 1)
        return Int(base * growth * Double.random(in: 0.8...1.25))
    }
}
