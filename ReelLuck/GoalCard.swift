import ReelLuckEngine
import SwiftUI

struct TideGoal {
    let tide: Int
    let tides: Int
    let remainingCasts: Int
    let ready: Int
    let need: Int
    let basePoints: Int
    let availablePoints: Int
    let boss: String?
    let bossCaught: Bool

    init(game: Game) {
        let state = game.state
        var preview = game
        if state.phase == .draft { _ = try? preview.apply(.pick(nil)) }
        let plan = AutoPlan.best(for: preview)
        tide = state.tide
        tides = game.rules.tides
        remainingCasts = max(0, game.castsAllowed - state.cast)
        ready = plan.count
        need = game.need
        basePoints = plan.keys.reduce(0) { $0 + state.orders[$1].points }
        availablePoints = state.orders.reduce(0) { $0 + $1.points }
        if state.tide >= game.rules.tides {
            boss = game.rules.version == 4 ? game.bossKey : game.rules.boss
        } else {
            boss = nil
        }
        bossCaught = state.boss
    }

    var ordersLeft: Int { max(0, need - ready) }
    var pointsLeft: Int { max(0, availablePoints - basePoints) }
    var met: Bool { ordersLeft == 0 && (boss == nil || bossCaught) }
}

struct GoalCard: View {
    let goal: TideGoal
    let coins: Int

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(goal.tide > goal.tides ? locf("ENDLESS %d", goal.tide - goal.tides)
                     : locf("TIDE %1$d/%2$d", goal.tide, goal.tides))
                    .accessibilityIdentifier("table.tide")
                Spacer(minLength: 0)
                Text(locf("CASTS %d", goal.remainingCasts))
                    .foregroundStyle(goal.remainingCasts <= 1 ? Art.paper : Art.foam)
                    .accessibilityIdentifier("table.casts")
                CoinLabel(value: coins, size: 12).padding(.leading, 4)
            }
            .font(Art.pixel(16)).foregroundStyle(.white)
            HStack(spacing: 5) {
                Image(systemName: goal.met ? "checkmark.circle.fill" : "list.clipboard")
                    .accessibilityHidden(true)
                Text(locf("PASS: %1$d/%2$d ORDERS", min(goal.ready, goal.need), goal.need))
                    .accessibilityIdentifier("goal.orders")
                Spacer(minLength: 0)
                if goal.met {
                    Text(loc("Ready to deliver!")).accessibilityIdentifier("goal.ready")
                } else if goal.ordersLeft > 0 {
                    Text(locf("%d orders left", goal.ordersLeft)).accessibilityIdentifier("goal.missing")
                }
            }
            .font(Art.pixel(14)).foregroundStyle(Art.foam)
            if let boss = goal.boss {
                HStack(spacing: 5) {
                    SymbolIcon(kind: boss, size: 19)
                    Text(locf(goal.bossCaught ? "%@ caught ✓" : "Also catch: %@", Catalog.name(boss)))
                        .font(Art.pixel(13))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Art.paper)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("goal.boss")
            }
            HStack(spacing: 6) {
                Text(locf("Order points %1$d/%2$d", goal.basePoints, goal.availablePoints))
                    .accessibilityIdentifier("goal.points")
                Spacer(minLength: 0)
                Text(locf(goal.met && goal.pointsLeft > 0 ? "Optional: %d pts" : "%d pts to max", goal.pointsLeft))
                    .accessibilityIdentifier("goal.gap")
            }
            .font(Art.pixel(13)).foregroundStyle(.white)
            ProgressView(value: Double(goal.basePoints), total: Double(max(1, goal.availablePoints)))
                .tint(Art.foam).accessibilityHidden(true)
        }
        .lineLimit(1).minimumScaleFactor(0.72)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Art.ink, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Art.foam.opacity(0.65), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("table.goal")
    }
}
