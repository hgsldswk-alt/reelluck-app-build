import ReelLuckEngine
import SwiftUI

struct GoalCard: View {
    let orders: [Order]
    let basket: [Piece]
    let ready: Int
    let need: Int
    let boss: String?
    let bossCaught: Bool
    let outOfCasts: Bool

    private struct Stamp {
        var scale = 1.0
        var angle = 0.0
    }

    private var met: Bool { ready >= need && (boss == nil || bossCaught) }

    private var closest: (missing: Int, share: Double)? {
        orders.filter { !$0.satisfied(by: basket) }.map { order -> (missing: Int, share: Double) in
            let held = min(basket.filter(order.matches).count, order.count - 1)
            return (order.count - held, Double(held) / Double(order.count))
        }.min { $0.missing < $1.missing }
    }

    private var progress: Double {
        let fill = ready >= need ? 1 : (Double(ready) + (closest?.share ?? 0)) / Double(need)
        return boss == nil ? fill : (fill + (bossCaught ? 1 : 0)) / 2
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Text(met ? "✓" : "🎯").font(Art.pixel(16))
                    .keyframeAnimator(initialValue: Stamp(), trigger: met) { mark, value in
                        mark.scaleEffect(value.scale).rotationEffect(.degrees(value.angle))
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            CubicKeyframe(2.2, duration: 0.14)
                            CubicKeyframe(0.85, duration: 0.14)
                            SpringKeyframe(1, duration: 0.3)
                        }
                        KeyframeTrack(\.angle) {
                            CubicKeyframe(-18, duration: 0.14)
                            SpringKeyframe(0, duration: 0.44)
                        }
                    }
                Text(locf("PASS: %1$d/%2$d ORDERS", min(ready, need), need)).font(Art.pixel(15))
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                status.font(Art.pixel(12)).lineLimit(1).minimumScaleFactor(0.6)
            }
            if let boss {
                HStack(spacing: 5) {
                    SymbolIcon(kind: boss, size: 18)
                    Text(locf(bossCaught ? "%@ caught ✓" : "Also catch: %@", Catalog.name(boss)))
                        .font(Art.pixel(12)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                }
            }
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Art.paper
                    (met ? Color(red: 0.74, green: 0.88, blue: 0.62) : Art.brass.opacity(0.45))
                        .frame(width: geo.size.width * progress)
                        .animation(.spring(response: 0.45, dampingFraction: 0.62), value: progress)
                }
            }
        }
        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3))
        .onChange(of: met) { _, now in if now { Haptics.success() } }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("table.goal")
    }

    @ViewBuilder private var status: some View {
        if met {
            Text(loc("Ready to deliver!"))
        } else if outOfCasts {
            Text(loc("Out of casts!")).foregroundStyle(.red).modifier(Pulse())
        } else if ready < need {
            Text(locf("Need 🐟×%d", closest?.missing ?? 1))
        }
    }
}

struct TideBanner: View {
    let title: String
    let need: Int
    let boss: String?

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(Art.pixel(24))
            Text(locf("Orders to pass: %d", need)).font(Art.pixel(16)).foregroundStyle(.yellow)
            if let boss {
                HStack(spacing: 6) {
                    SymbolIcon(kind: boss, size: 30)
                    Text(locf("Also catch: %@", Catalog.name(boss))).font(Art.pixel(14))
                }
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Art.paper)
        .padding(.horizontal, 26).padding(.vertical, 16)
        .background(Art.plank)
        .overlay(Rectangle().strokeBorder(Art.brass, lineWidth: 3).padding(5))
        .overlay(Rectangle().strokeBorder(Art.wood, lineWidth: 5))
        .compositingGroup()
        .shadow(color: .black.opacity(0.55), radius: 0, x: 0, y: 8)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("table.tideBanner")
    }
}
