import SwiftUI

struct Effect: Identifiable {
    enum Kind {
        case bobber
        case splash
        case leap(String, cell: Int)
        case price(Int, cell: Int)
        case coin(Int, home: Bool)
    }
    let id = UUID()
    let kind: Kind
    let start: Date
    let duration: Double
}

struct SpotsKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func spot(_ name: String) -> some View {
        anchorPreference(key: SpotsKey.self, value: .bounds) { [name: $0] }
    }

    func effectLayer(_ effects: [Effect]) -> some View {
        overlayPreferenceValue(SpotsKey.self) { anchors in
            GeometryReader { proxy in
                EffectLayer(effects: effects, spots: anchors.mapValues { proxy[$0] }, size: proxy.size)
            }
        }
    }
}

struct EffectLayer: View {
    let effects: [Effect]
    let spots: [String: CGRect]
    let size: CGSize

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: effects.isEmpty)) { timeline in
            ZStack {
                ForEach(effects) { effect in
                    let age = timeline.date.timeIntervalSince(effect.start)
                    if age >= 0 && age < effect.duration {
                        drawing(effect.kind, age: age, p: age / effect.duration)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func drawing(_ kind: Effect.Kind, age: Double, p: Double) -> some View {
        switch kind {
        case .bobber: bobber(p)
        case .splash: splash(p)
        case .leap(let fish, let cell): leap(fish, cell: cell, p: p)
        case .price(let value, let cell): price(value, cell: cell, p: p)
        case .coin(let i, let home):
            SymbolIcon(kind: "coin", size: 28)
                .scaleEffect(x: max(0.15, abs(cos(age * 16 + Double(i)))), y: 1)
                .opacity(home ? 1 : 1 - max(0, age - 0.5) * 4)
                .position(coinPoint(i, home: home, age: age))
        }
    }

    private func spot(_ name: String) -> CGPoint {
        if let r = spots[name] { return CGPoint(x: r.midX, y: r.midY) }
        return CGPoint(x: size.width / 2, y: size.height - 40)
    }

    @ViewBuilder private func bobber(_ p: Double) -> some View {
        let from = spot("button"), to = spot("cell.1")
        let at = bezier(from, CGPoint(x: from.x - 110, y: to.y - 230), to, p)
        Path { path in
            path.move(to: from)
            path.addLine(to: at)
        }
        .stroke(Color.white.opacity(0.8), lineWidth: 1)
        Circle()
            .fill(LinearGradient(stops: [.init(color: .red, location: 0.5), .init(color: .white, location: 0.5)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Circle().stroke(Color.black, lineWidth: 2))
            .frame(width: 18, height: 18)
            .position(at)
    }

    @ViewBuilder private func splash(_ p: Double) -> some View {
        let c = spot("cell.1")
        ForEach(0..<26, id: \.self) { i in
            let angle = -Double.pi * (0.08 + 0.84 * noise(i, 1))
            let speed = 70 + 120 * noise(i, 2)
            let side = max(2, 12 * (1 - p))
            Rectangle().fill(Color(red: 0.8, green: 0.93, blue: 1))
                .frame(width: side, height: side)
                .position(x: Double(c.x) + cos(angle) * speed * p, y: Double(c.y) + sin(angle) * speed * p + 190 * p * p)
        }
        Ellipse().stroke(Color.white.opacity(0.9), lineWidth: max(1, 5 * (1 - p)))
            .frame(width: 180 * p, height: 32 * p)
            .position(c)
    }

    @ViewBuilder private func leap(_ fish: String, cell: Int, p: Double) -> some View {
        let from = spot("cell.\(cell)"), to = spot("basket")
        let crouch = 0.18
        if p < crouch {
            let k = sin(Double.pi / 2 * p / crouch)
            SymbolIcon(kind: fish, size: 44)
                .scaleEffect(x: 1 + 0.22 * k, y: 1 - 0.28 * k)
                .position(x: from.x, y: from.y + 10 * k)
        } else {
            let q = (p - crouch) / (1 - crouch)
            let control = CGPoint(x: (from.x + to.x) / 2, y: from.y - 190)
            let stretch = 0.25 * abs(1 - 2 * q)
            ForEach(1..<4, id: \.self) { j in
                Rectangle().fill(Color.yellow.opacity(0.9 - 0.2 * Double(j)))
                    .frame(width: 6, height: 6)
                    .position(bezier(from, control, to, max(0, q - 0.07 * Double(j))))
            }
            SymbolIcon(kind: fish, size: 52)
                .scaleEffect(x: 1 - stretch * 0.6, y: 1 + stretch)
                .rotationEffect(.degrees((1 - 2 * q) * (cell % 3 == 0 ? 55 : -55)))
                .position(bezier(from, control, to, q))
        }
    }

    private func price(_ value: Int, cell: Int, p: Double) -> some View {
        let at = spot("cell.\(cell)")
        let rise = CGFloat(6 + 34 * (1 - (1 - p) * (1 - p)))
        return Text("+\(value)").font(Art.pixel(26)).foregroundStyle(.yellow)
            .shadow(color: .black, radius: 0, x: 2, y: 2)
            .scaleEffect(outBack(min(1, p / 0.25), 3))
            .position(x: at.x, y: at.y - rise)
    }

    private func coinPoint(_ i: Int, home: Bool, age: Double) -> CGPoint {
        let origin = spot(spots["cell.4"] == nil ? "receipt" : "cell.4")
        let angle = -2.6 + 2.05 * noise(i, 3), speed = 230 + 190 * noise(i, 4)
        let x = Double(origin.x) + cos(angle) * speed * age
        let y = Double(origin.y) + 30 + sin(angle) * speed * age + 620 * age * age
        guard home else { return CGPoint(x: x, y: y) }
        let k = pow(min(1, max(0, (age - 0.45) / 0.3)), 2)
        let target = spot("coins")
        return CGPoint(x: x + (Double(target.x) - x) * k, y: y + (Double(target.y) - y) * k)
    }

    private func bezier(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ p: Double) -> CGPoint {
        let t = CGFloat(p), q = 1 - t
        let wa = q * q, wb = 2 * q * t, wc = t * t
        return CGPoint(x: wa * a.x + wb * b.x + wc * c.x, y: wa * a.y + wb * b.y + wc * c.y)
    }

    private func outBack(_ p: Double, _ s: Double) -> Double {
        let q = p - 1
        return 1 + (s + 1) * q * q * q + s * q * q
    }

    private func noise(_ i: Int, _ salt: Int) -> Double {
        let x = sin(Double(i * 127 + salt * 311)) * 43758.5453
        return x - floor(x)
    }
}
