import SwiftUI
import ReelLuckEngine

struct SymbolIcon: View {
    let kind: String
    let size: CGFloat

    static func assetName(_ id: String) -> String {
        switch id {
        case "bobberdice": return "sym_redlure"
        case "abyssdice": return "sym_pearloyster"
        case "c_g_bobberdice": return "sym_c_g_redlure"
        case "c_jackpot": return "sym_c_creel"
        case "c_fullhouse": return "sym_c_widenet"
        case "c_solitaire": return "sym_c_trophyhook"
        default: return Rod(rawValue: id) != nil ? "sym_rod_" + id : "sym_" + id
        }
    }

    var body: some View {
        let asset = Self.assetName(kind)
        if let image = Skins.image(for: kind) ?? UIImage(named: asset) {
            Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                .frame(width: size, height: size).accessibilityLabel(Catalog.name(kind))
        } else {
            Text("❔").font(.system(size: size * 0.8)).frame(width: size, height: size)
        }
    }
}

struct CoinLabel: View {
    let value: Int
    let size: CGFloat

    var body: some View {
        HStack(spacing: 3) {
            SymbolIcon(kind: "coin", size: size + 4)
            Text("\(value)").font(Art.pixel(size))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locf("%d coins", value))
    }
}

extension Game {
    var refreshPreview: [String] {
        var copy = self
        guard (try? copy.apply(.redraft)) == true else { return [] }
        return copy.state.offer
    }
}

struct DraftView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store

    var body: some View {
        if let s = model.state, let rules = model.game?.rules {
            VStack {
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    Text(loc("PICK ONE FOR YOUR POND")).font(Art.pixel(15)).foregroundStyle(Art.paper)
                        .accessibilityIdentifier("draft.title")
                    let choices = VStack(spacing: 8) {
                        ForEach(Array(s.offer.enumerated()), id: \.element) { i, key in
                            if let rule = rules.symbol(key) {
                                Button { model.pick(key) } label: { DraftCard(rule: rule) }
                                    .buttonStyle(Squash())
                                    .modifier(Rise(delay: Double(i) * 0.08))
                                    .accessibilityIdentifier("draft.card.\(key)")
                            }
                        }
                        if let preview = model.game?.refreshPreview, !preview.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(loc("Next refresh")).font(Art.pixel(12)).foregroundStyle(Art.foam)
                                ForEach(Array(preview.enumerated()), id: \.offset) { _, key in
                                    if let rule = rules.symbol(key) {
                                        HStack(alignment: .top, spacing: 6) {
                                            SymbolIcon(kind: key, size: 22).accessibilityHidden(true)
                                            (Text(verbatim: rule.draftName).bold() + Text(verbatim: " · " + Catalog.effect(rule)))
                                                .font(.subheadline).foregroundStyle(Art.paper)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine).accessibilityIdentifier("draft.preview")
                        }
                    }
                    ViewThatFits(in: .vertical) {
                        choices.fixedSize(horizontal: false, vertical: true)
                        ScrollView { choices }
                    }
                    HStack(spacing: 10) {
                        if s.redraws < (model.game?.flag("redraw") ?? 0) {
                            WoodButton(title: loc("Redraw · charm"), gold: true) { model.redraw() }
                                .accessibilityIdentifier("draft.redraw")
                        } else if model.hasFreeRedraw(store) {
                            WoodButton(title: loc("Redraw · free"), gold: true) { model.use(.redraft, from: store) }
                                .accessibilityIdentifier("item.redraft")
                        } else {
                            ItemButton(item: .redraft, title: loc("Redraw")) { model.use(.redraft, from: store) }
                        }
                        WoodButton(title: loc("Skip")) { model.pick(nil) }.accessibilityIdentifier("draft.skip")
                    }
                }
                .padding(14)
                .background(Art.wood)
                .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 4))
            }
            .padding(12)
            .background(Color.black.opacity(0.45).ignoresSafeArea())
        }
    }
}

struct Rise: ViewModifier {
    @Environment(\.pondReduceMotion) private var reduceMotion
    let delay: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up || reduceMotion ? 0 : 60).opacity(up || reduceMotion ? 1 : 0)
            .onAppear {
                guard !reduceMotion else { up = true; return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay)) { up = true }
            }
    }
}

private extension SymbolRule {
    var draftName: String { Catalog.name(id) + ((pack ?? 1) > 1 ? " ×\(pack ?? 1)" : "") }
}

struct DraftCard: View {
    let rule: SymbolRule

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Rectangle().fill(Art.tint(rule.color ?? ""))
                SymbolIcon(kind: rule.id, size: 46)
            }
            .frame(width: 58, height: 58)
            .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(rule.draftName).font(Art.pixel(14))
                    Spacer()
                    if let size = rule.size, size > 0 {
                        CoinLabel(value: rule.price ?? 0, size: 11)
                        Text("· " + locf("size %d", size)).font(Art.pixel(11))
                    }
                }
                Text(Catalog.effect(rule)).font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Art.paper)
    }
}
