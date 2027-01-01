import ReelLuckEngine
import SwiftUI

struct CustomChallenge: Codable, Identifiable, Equatable {
    var code: String
    var name: String
    var best: Int = 0
    var bestWithItems: Bool?
    var id: String { code }

    var spot: Int { (try? ChallengeCode(code)).map { Int($0.location) % 4 } ?? 0 }
    var level: Int { (try? ChallengeCode(code)).map { Int($0.location) / 4 } ?? 0 }
    var message: String {
        let marker = bestWithItems == true ? " " + loc("(with items)") : ""
        let text = best > 0 && bestWithItems != nil ? locf("PondQuest %1$d pts%2$@ — code %3$@. Can you beat me?", best, marker, code)
            : "\(code) · \(loc("Same code, same water. Beat me?"))"
        return "\(name) — \(text) \(Viral.hashtag)\n\(Viral.storeURL)"
    }
}

struct MyChallengeSection: View {
    @ObservedObject var model: GameModel
    let play: () -> Void
    @State var list = Meta().custom
    @State var creating = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(loc("MY CHALLENGES")).font(Art.pixel(15)).foregroundStyle(Art.paper)
                Spacer()
                Button { creating = true } label: {
                    Text("+ " + loc("New challenge")).font(Art.pixel(13)).foregroundStyle(Art.paper)
                        .padding(.horizontal, 10).frame(minHeight: 44).background(Art.plank)
                }
                .accessibilityIdentifier("mine.new")
            }
            ForEach(list) { row($0) }
        }
        .sheet(isPresented: $creating, onDismiss: { list = Meta().custom }) { NewChallenge() }
    }

    private func row(_ c: CustomChallenge) -> some View {
        HStack(spacing: 8) {
            Button {
                play()
                _ = model.newRun(code: c.code)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(Art.pixel(15)).lineLimit(1)
                    Text("\(Catalog.spot(c.spot)) · " + locf("Lv %d", c.level + 1) + " · \(c.code)")
                        .font(.system(size: 12, weight: .semibold))
                    if c.best > 0 { Text(locf("Best %d", c.best) + (c.bestWithItems == true ? " " + loc("(with items)") : "")).font(.system(size: 12, weight: .bold)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mine.play")
            ShareLink(item: c.message) { icon("square.and.arrow.up") }
                .accessibilityLabel(loc("Share"))
            Button {
                Meta().forget(c.code)
                list = Meta().custom
            } label: { icon("xmark") }
                .accessibilityLabel(loc("Delete")).accessibilityIdentifier("mine.delete")
        }
        .foregroundStyle(.black).padding(10).background(Art.paper)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 17, weight: .bold)).frame(width: 40, height: 44)
    }
}

struct NewChallenge: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var spot = 0
    @State private var level = 0

    var body: some View {
        let meta = Meta()
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 14) {
                Text(loc("New challenge")).font(Art.pixel(20)).foregroundStyle(Art.paper)
                TextField(loc("Name it"), text: $name).font(Art.pixel(17))
                    .padding(10).background(Art.paper).foregroundStyle(.black)
                    .accessibilityIdentifier("mine.name")
                ForEach((0..<4).filter { meta.spotOpen($0) }, id: \.self) { n in
                    WoodButton(title: (spot == n ? "✓ " : "") + Catalog.spot(n), gold: spot == n) {
                        spot = n
                        level = min(level, meta.topDifficulty(n))
                    }
                }
                Stepper(value: $level, in: 0...meta.topDifficulty(spot)) {
                    Text(locf("Lv %d", level + 1)).font(Art.pixel(17)).foregroundStyle(Art.paper)
                }
                WoodButton(title: loc("Create"), big: true) {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let code = try? ChallengeCode(seed: UInt16.random(in: 0...UInt16.max),
                                                     version: Rules.latestVersion, location: UInt8(spot + 4 * level)) {
                        Meta().keep(code.text, name: trimmed.isEmpty ? loc("My challenge") : String(trimmed.prefix(20)))
                    }
                    dismiss()
                }
                .accessibilityIdentifier("mine.create")
                WoodButton(title: loc("Close")) { dismiss() }
                Spacer()
            }
            .padding(24)
        }
    }
}
