import SwiftUI
import ReelLuckEngine

enum Challenges {
    static let all = (try? Rules.challenges()) ?? []

    static func code(_ n: Int) -> ChallengeCode? {
        guard all.indices.contains(n) else { return nil }
        return try? ChallengeCode(seed: UInt16(all[n].seed), version: 5, location: UInt8(n))
    }
}

struct ChallengeList: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let meta = Meta()
        let won = meta.challengesWon
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(loc("CHALLENGES")).font(Art.pixel(22))
                    Spacer()
                    Text("\(won.count)/\(Challenges.all.count)").font(Art.pixel(16)).accessibilityIdentifier("challenge.count")
                }
                .foregroundStyle(Art.paper)
                ScrollView {
                    LazyVStack(spacing: 8) {
                        MyChallengeSection(model: model) { dismiss() }
                        ForEach(Challenges.all.indices, id: \.self) { n in
                            row(n, won: won.contains(n), open: meta.challengeOpen(n))
                        }
                    }
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("challenge.close")
            }
            .padding(18)
        }
    }

    private func row(_ n: Int, won: Bool, open: Bool) -> some View {
        let c = Challenges.all[n]
        return Button {
            dismiss()
            model.startChallenge(n)
        } label: {
            HStack(spacing: 10) {
                Text("\(n + 1)").font(Art.pixel(18)).frame(width: 36, height: 36).background(Art.brass)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc(c.name)).font(Art.pixel(15))
                    Text("\(Catalog.spot(c.spot)) · " + locf("Lv %d", c.level + 1)).font(.system(size: 12, weight: .semibold))
                    Text(Catalog.boss(c.mods)).font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if won {
                    Text("✓").font(Art.pixel(22)).foregroundStyle(Color(red: 0.2, green: 0.55, blue: 0.2))
                } else if !open {
                    SymbolIcon(kind: "tile_lock", size: 30)
                }
            }
            .foregroundStyle(.black).padding(10)
            .background(won ? Color(red: 0.78, green: 0.9, blue: 0.66) : Art.paper)
            .opacity(open ? 1 : 0.55)
        }
        .buttonStyle(Squash())
        .disabled(!open)
        .accessibilityIdentifier("challenge.\(n)")
    }
}

struct ChallengeBanner: View {
    let index: Int

    var body: some View {
        if Challenges.all.indices.contains(index) {
            let c = Challenges.all[index]
            VStack(spacing: 2) {
                Text(locf("Challenge %d", index + 1) + " · " + loc(c.name)).font(Art.pixel(13))
                Text(Catalog.boss(c.mods)).font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.center)
            }
            .foregroundStyle(.black).frame(maxWidth: .infinity).padding(6).background(Art.brass)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("table.challenge")
        }
    }
}
