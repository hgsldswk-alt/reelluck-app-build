import SwiftUI
import ReelLuckEngine

struct SymbolIcon: View {
    let kind: String
    let size: CGFloat

    var body: some View {
        let asset = Rod(rawValue: kind) != nil ? "sym_rod_" + kind : "sym_" + kind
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
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.6), value: value)
        }
        .keyframeAnimator(initialValue: 1.0, trigger: value) { label, scale in
            label.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.35, duration: 0.15)
            CubicKeyframe(1.0, duration: 0.15)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locf("%d coins", value))
    }
}

struct DraftView: View {
    @ObservedObject var model: GameModel
    @EnvironmentObject var store: Store

    var body: some View {
        if let s = model.state, let rules = model.game?.rules {
            VStack {
                Spacer(minLength: 120)
                VStack(spacing: 10) {
                    Text(loc("PICK ONE FOR YOUR POND")).font(Art.pixel(15)).foregroundStyle(Art.paper)
                        .accessibilityIdentifier("draft.title")
                    ForEach(Array(s.offer.enumerated()), id: \.element) { i, key in
                        if let rule = rules.symbol(key) {
                            Button { model.pick(key) } label: { DraftCard(rule: rule) }
                                .buttonStyle(Squash())
                                .modifier(Rise(delay: Double(i) * 0.08))
                                .accessibilityIdentifier("draft.card.\(key)")
                        }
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
    let delay: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up ? 0 : 60).opacity(up ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay)) { up = true } }
    }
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
                    Text(Catalog.name(rule.id) + ((rule.pack ?? 1) > 1 ? " ×\(rule.pack ?? 1)" : "")).font(Art.pixel(14))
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
