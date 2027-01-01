import SwiftUI

extension EnvironmentValues {
    var pondReduceMotion: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-pondCalm") { return true }
        if arguments.contains("-pondMotion") { return false }
        #endif
        return accessibilityReduceMotion
    }
}

struct PondReveal {
    static let order = [4, 0, 7, 2, 3, 8, 1, 6, 5]
    static let castFlight = 0.32
    static let swim = 0.42
    static let airborne = 0.34
    static let rebound = 0.18
    static let interval = 0.125

    let start: Date
    let cells: [Int]
    let flight: Double

    init(start: Date = Date(), keeping held: Int? = nil, only cell: Int? = nil) {
        self.start = start
        cells = cell.map { [$0] } ?? Self.order.filter { $0 != held }
        flight = cell == nil ? Self.castFlight : 0
    }

    var duration: Double {
        flight + Double(max(0, cells.count - 1)) * Self.interval + Self.swim + Self.airborne + Self.rebound
    }

    func frame(cell: Int, elapsed: Double) -> SurfacingFrame? {
        guard let rank = cells.firstIndex(of: cell) else { return nil }
        return SurfacingFrame(age: elapsed - flight - Double(rank) * Self.interval)
    }
}

struct SurfacingFrame {
    let age: Double
    private var launch: Double { age - PondReveal.swim }
    private var impact: Double { launch - PondReveal.airborne }
    private func unit(_ x: Double) -> Double { min(1, max(0, x)) }

    var swim: Double { unit(age / PondReveal.swim) }
    var jump: Double { unit(launch / PondReveal.airborne) }
    var settle: Double { unit(impact / PondReveal.rebound) }
    var shadow: Double { age < 0 ? 0 : min(1, swim * 4) * (1 - unit(launch / 0.075)) }
    var ripple: Double { unit((age - 0.12) / 0.5) }
    var spray: Double { unit(launch / 0.30) }
    var emerged: Bool { launch >= 0 }
    var landed: Bool { impact >= 0 }
    var finished: Bool { settle >= 1 - 0.000001 }
    var approachX: Double { 15 + 34 * (1 - swim) * (1 - swim) }
    var approachY: Double { 13 + 6 * (1 - swim) + 2 * sin(swim * 2 * .pi) }
    var x: Double { 15 * (1 - jump) }
    var y: Double {
        if !landed { return 13 * (1 - jump) - 4 * 34 * jump * (1 - jump) }
        return 6 * sin(2 * .pi * settle) * (1 - settle)
    }
    var tilt: Double { (jump * 2 - 1) * 32 * (1 - settle) }
    var stretch: Double {
        if !landed { return 0.16 * (1 - jump) }
        return -0.24 * sin(2 * .pi * settle) * (1 - settle)
    }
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

    func fishingMotion(reveal: PondReveal?, catchInfo: Celebration?) -> some View {
        overlayPreferenceValue(SpotsKey.self) { anchors in
            if reveal != nil || catchInfo != nil {
                GeometryReader { proxy in
                    FishingMotion(reveal: reveal, catchInfo: catchInfo, spots: anchors.mapValues { proxy[$0] })
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct FishingMotion: View {
    let reveal: PondReveal?
    let catchInfo: Celebration?
    let spots: [String: CGRect]

    var body: some View {
        TimelineView(.animation) { tick in
            ZStack {
                if let reveal, reveal.flight > 0, let origin = centre("button"), let water = centre("cell.4") {
                    let p = max(0, tick.date.timeIntervalSince(reveal.start) / reveal.flight)
                    if p < 1 { float(from: origin, to: water, progress: p) }
                    if p >= 1 && p < 2 {
                        Ripples(progress: p - 1).position(water)
                    }
                }
                if let catchInfo, let basket = centre("basket") {
                    ForEach(catchInfo.fish, id: \.cell) { fish in
                        let p = catchInfo.progress(cell: fish.cell, at: tick.date)
                        if p > 0 && p < 1, let from = centre("cell.\(fish.cell)") {
                            SymbolIcon(kind: fish.kind, size: 42)
                                .rotationEffect(.degrees(38 * (2 * p - 1)))
                                .scaleEffect(1 - 0.46 * p)
                                .position(arc(from, basket, height: 68, p: p))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func centre(_ name: String) -> CGPoint? {
        guard let r = spots[name] else { return nil }
        return CGPoint(x: r.midX, y: r.midY)
    }

    private func arc(_ a: CGPoint, _ b: CGPoint, height: CGFloat, p: Double) -> CGPoint {
        let t = CGFloat(p)
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t - 4 * height * t * (1 - t))
    }

    @ViewBuilder private func float(from: CGPoint, to: CGPoint, progress p: Double) -> some View {
        let at = arc(from, to, height: 98, p: p)
        Path { path in
            path.move(to: from)
            path.addQuadCurve(to: at, control: CGPoint(x: at.x - 58, y: at.y + 26))
        }
        .stroke(Color.white.opacity(0.78), lineWidth: 1)
        Capsule()
            .fill(LinearGradient(stops: [.init(color: .red, location: 0.48), .init(color: .white, location: 0.48)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().stroke(Color.black.opacity(0.7), lineWidth: 1.5))
            .frame(width: 10, height: 19)
            .rotationEffect(.degrees(-45 * (1 - p)))
            .position(at)
    }
}

struct Ripples: View {
    let progress: Double
    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                let k = max(0, progress - Double(i) * 0.22)
                Ellipse().stroke(Color.white, lineWidth: 1.5)
                    .frame(width: 5 + 69 * k, height: 2 + 14 * k)
                    .opacity(k == 0 ? 0 : 0.85 * (1 - progress))
            }
        }
    }
}

struct WaterSpray: View {
    let progress: Double
    var body: some View {
        ZStack {
            ForEach(0..<7, id: \.self) { i in
                let dx = Double(i - 3) * 11 * progress
                let lift = Double(14 + (i * 17) % 21)
                let dy = -4 * lift * progress * (1 - progress) + 6 * progress
                Capsule().fill(i.isMultiple(of: 2) ? Color.white : Color.cyan)
                    .frame(width: 3, height: 6)
                    .rotationEffect(.degrees(Double(i - 3) * 15))
                    .offset(x: dx, y: dy)
            }
        }
        .opacity(1 - progress)
    }
}
