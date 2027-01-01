import ReelLuckEngine
import SwiftUI

struct PondView: View {
    @ObservedObject var model: GameModel
    private let names = ["Top row", "Middle row", "Bottom row", "Left column", "Middle column",
                         "Right column", "Diagonal ↘", "Diagonal ↙"].map(loc)

    var body: some View {
        let reveal = model.reveal
        let receipt = model.celebration
        let fish = positions()
        VStack(spacing: 6) {
            ZStack {
                PondWater()
                if model.state?.board.isEmpty == true {
                    HStack(spacing: 22) {
                        SymbolIcon(kind: "perch", size: 42).offset(y: 18)
                        SymbolIcon(kind: "carp", size: 65).offset(y: -12)
                        SymbolIcon(kind: "perch", size: 32).offset(y: 8)
                    }
                    .colorMultiply(Art.ink).opacity(0.48)
                    .accessibilityHidden(true)
                }
                TimelineView(.animation(paused: reveal == nil && receipt == nil)) { time in
                    let date = time.date
                    VStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(0..<3, id: \.self) { column in
                                    let i = row * 3 + column
                                    let frame = reveal.flatMap { $0.frame(cell: i, elapsed: date.timeIntervalSince($0.start)) }
                                    let gone = (receipt?.progress(cell: i, at: date) ?? 0) > 0
                                    PondPosition(item: fish[i], pose: frame, gone: gone)
                                        .spot("cell.\(i)")
                                        .onTapGesture { model.tapCell(i) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 5).padding(.top, 26)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.27), lineWidth: 2))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("table.pond")
            if let receipt {
                TimelineView(.animation) { tick in
                    CatchReceipt(info: receipt)
                        .opacity(tick.date.timeIntervalSince(receipt.start) >= receipt.landedAt ? 1 : 0)
                }
                .contentShape(Rectangle())
                .onTapGesture { model.skipPlayback() }
            } else if reveal != nil {
                HStack {
                    Image(systemName: "water.waves")
                    Text(loc("Fish approaching")).font(Art.pixel(14))
                }
                .foregroundStyle(Art.paper)
                .frame(maxWidth: .infinity, minHeight: 92)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pond.approach")
            } else if model.state?.phase == .board {
                nets
            }
        }
    }

    private func positions() -> [PondItem] {
        let board = model.state?.board ?? []
        let targets = model.rodTargets
        let centreClosed = model.game?.mods.noCenter != nil
        return (0..<9).map { i in
            let piece = board.indices.contains(i) ? board[i] : nil
            return PondItem(index: i, piece: piece, mark: piece.flatMap { badge($0, at: i) },
                            shiny: piece.map { model.isShiny($0) } ?? false,
                            sealed: i == 4 && centreClosed, target: targets.contains(i),
                            picked: model.swapFirst == i || model.extraCell == i || model.state?.lockedCell == i)
        }
    }

    private var nets: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
            ForEach(Game.lines.indices, id: \.self) { line in
                let haul = model.preview(line: line)
                let allowed = model.game?.linesAllowed.contains(line) ?? true
                let selected = model.selectedLine == line
                Button { model.select(line: line) } label: {
                    VStack(spacing: 1) {
                        Text(names[line]).font(Art.pixel(11)).lineLimit(1).minimumScaleFactor(0.7)
                        HStack(spacing: 1) {
                            if let haul {
                                ForEach(haul.fish.prefix(3)) { fish in
                                    SymbolIcon(kind: fish.kind, size: 15)
                                }
                                Text("×\(haul.fish.count)").font(Art.pixel(11))
                            } else {
                                Text("—")
                            }
                        }
                        .frame(height: 17)
                    }
                    .foregroundStyle(Art.ink).frame(maxWidth: .infinity, minHeight: 44)
                    .background(selected ? Art.foam : Art.paper, in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        if selected { RoundedRectangle(cornerRadius: 8).strokeBorder(Art.ink, lineWidth: 2) }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!allowed)
                .opacity(allowed ? 1 : 0.42)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("line.\(line)")
            }
        }
    }

    private func badge(_ p: Piece, at cell: Int) -> String? {
        guard let s = model.state, let rule = model.game?.rules.symbol(p.kind) else { return nil }
        if p.effect == .arrow, let target = s.arrows[p.id] {
            let dx = (target % 3 - cell % 3).signum(), dy = (target / 3 - cell / 3).signum()
            return ["↖", "↑", "↗", "←", "•", "→", "↙", "↓", "↘"][(dy + 1) * 3 + dx + 1]
        }
        if rule.dice != nil || p.effect == .dice, let strength = s.rolls[p.id] { return "+\(strength)" }
        if p.effect == .bird, let extra = s.grown[p.id], extra > 0 { return "+\(extra)" }
        if p.effect == .timer, let every = rule.every, let ticks = s.timers[p.id] {
            return "\((ticks - 1) % every + 1)/\(every)"
        }
        return nil
    }
}

struct PondWater: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.18, green: 0.59, blue: 0.65),
                                Color(red: 0.08, green: 0.38, blue: 0.50), Art.ink],
                       startPoint: .top, endPoint: .bottom)
            .overlay {
                Canvas { context, size in
                    for i in 0..<36 {
                        let x = size.width * CGFloat((i * 47 + 21) % 100) / 100
                        let y = size.height * CGFloat((i * 19 + 7) % 100) / 100
                        let width = CGFloat(8 + (i * 23) % 24)
                        let stripe = CGRect(x: x, y: y, width: width, height: i % 4 == 0 ? 3 : 1)
                        context.fill(Path(stripe), with: .color(.white.opacity(i % 3 == 0 ? 0.19 : 0.11)))
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

struct PondItem {
    let index: Int
    let piece: Piece?
    let mark: String?
    let shiny: Bool
    let sealed: Bool
    let target: Bool
    let picked: Bool
}

struct PondPosition: View {
    let item: PondItem
    let pose: SurfacingFrame?
    let gone: Bool

    private var direction: Double { item.index.isMultiple(of: 2) ? 1 : -1 }
    private var settled: Bool { pose?.landed ?? true }

    var body: some View {
        ZStack {
            if let p = pose, !p.finished {
                if p.shadow > 0, let piece = item.piece, piece.isFish {
                    SymbolIcon(kind: piece.kind, size: 46)
                        .colorMultiply(Art.ink)
                        .opacity(p.shadow * 0.72)
                        .scaleEffect(x: 0.55 + 0.45 * p.swim, y: 0.32 + 0.40 * p.swim)
                        .rotationEffect(.degrees(7 * sin(p.swim * .pi * 4)))
                        .offset(x: -direction * p.approachX, y: p.approachY - 5)
                }
                if p.ripple > 0 && p.ripple < 1 {
                    Ripples(progress: p.ripple).offset(x: -direction * 15, y: 13)
                }
                if p.spray > 0 && p.spray < 1 && item.piece?.kind.isEmpty == false {
                    WaterSpray(progress: p.spray).offset(x: -direction * 15, y: 13)
                }
                if p.landed && item.piece?.kind.isEmpty == false {
                    Ripples(progress: p.settle).offset(y: 12)
                }
            }
            if !gone && (pose?.emerged ?? true) {
                if let piece = item.piece, !piece.kind.isEmpty {
                    if settled {
                        Ellipse().fill(Art.ink.opacity(0.4)).frame(width: 48, height: 7).offset(y: 12)
                        caption(piece).offset(y: 23)
                    }
                    SymbolIcon(kind: piece.kind, size: 44)
                        .opacity(min(1, (pose?.jump ?? 1) * 6))
                        .scaleEffect(x: 1 - (pose?.stretch ?? 0), y: 1 + (pose?.stretch ?? 0))
                        .rotationEffect(.degrees(direction * (pose?.tilt ?? 0)))
                        .offset(x: -direction * (pose?.x ?? 0), y: (pose?.y ?? 0) - 5)
                } else if item.sealed {
                    SymbolIcon(kind: "tile_lock", size: 30)
                } else if item.piece != nil {
                    Ellipse().stroke(Color.white.opacity(0.26), lineWidth: 1).frame(width: 37, height: 7)
                }
            }
            if item.target || item.picked {
                Ellipse().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: item.picked ? [] : [5, 4]))
                    .foregroundStyle(item.picked ? Art.foam : Color.white)
                    .frame(width: 74, height: 60)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 70)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cell.\(item.index)")
        .accessibilityHidden(!settled || gone)
    }

    private func caption(_ piece: Piece) -> some View {
        HStack(spacing: 3) {
            if piece.isFish {
                Circle().fill(Art.tint(piece.color)).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                Text("\(piece.size)")
            }
            if let mark = item.mark { Text(mark).accessibilityIdentifier("badge.\(item.index)") }
            if item.shiny { Text("✧") }
        }
        .font(Art.pixel(11)).foregroundStyle(.white)
        .padding(.horizontal, 5).padding(.vertical, 1)
        .background(Art.ink.opacity(piece.isFish || item.mark != nil ? 0.86 : 0), in: Capsule())
    }
}
