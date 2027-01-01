"""Rules v3 reference engine (lake): the v2 game plus the lake draft and a free 1-of-3 pick after every collect.

The Swift engine mirrors this file; change both. Data: Sources/ReelLuckEngine/Rules_v3.json (make_rules_v3.py).
python -X utf8 -B sim3.py [--games 400]   # builder bot report: picky (skips weak offers) vs greedy (takes all)
"""
from __future__ import annotations

import argparse
import json
from statistics import median

import bots
import sim
from sim import GRASS, Catch, Game, require

R3 = json.loads((sim.ROOT / "Sources/ReelLuckEngine/Rules_v3.json").read_text(encoding="utf-8"))
CORNERS, CENTER = (0, 2, 6, 8), 4


def hits(target, f):
    """Target filter of a float, bird or predator: ["color", c] (wild matches), ["size", n] or ["kind", id]."""
    if not f.size:
        return False
    if not target:
        return True
    kind, value = target
    if kind == "color":
        return f.color == value or f.color == "wild"
    if kind == "size":
        return f.size == int(value)
    return f.kind == value


class Game3(Game):
    R = R3
    SYMBOLS = {s["id"]: s for s in R3["symbols"]}
    release_cost = R3["releaseCost"]

    def __init__(self, seed):
        self.rolls, self.arrows, self.grown, self.timers = {}, {}, {}, {}
        self.offer = []
        super().__init__(seed)

    def rule(self, f):
        return self.SYMBOLS.get(f.kind, {})

    def dice_price(self, f):
        return self.rolls.get(f.id, 0) if self.rule(f).get("dice") else 0

    def _arm(self, cell):
        """Dice face, arrow direction and turtle tick for a piece that just landed (board stream)."""
        f = self.board[cell]
        s = self.rule(f)
        if f.effect == "dice" or s.get("dice"):
            self.rolls[f.id] = 1 + self.draw_rng.index(s.get("dice") or f.power)
        if f.effect == "arrow":
            self.arrows[f.id] = [c for c in range(9) if c != cell][self.draw_rng.index(8)]
        if f.effect == "timer":
            self.timers[f.id] = self.timers.get(f.id, 0) + 1

    def draw(self):
        super().draw()
        for cell in range(9):
            self._arm(cell)

    def reroll(self, cell):
        super().reroll(cell)
        self._arm(cell)

    def preview(self, i, second=None, extra=None):
        require(self.phase == "board" and 0 <= i < 8)
        line = self.lines[i]
        parts = [self.board[c] for c in line]
        fish = {f.id: f for f in parts if f.size}
        price = {k: f.price + self.dice_price(f) for k, f in fish.items()}
        # bonuses a fish earns from its own line
        for c, f in zip(line, parts):
            if not f.size:
                continue
            s = self.rule(f)
            if s.get("school"):
                price[f.id] += s["school"] * (sum(g.kind == f.kind for g in parts) - 1)
            if s.get("set"):
                color, need, bonus = s["set"]
                if sum(hits(["color", color], g) for g in parts) >= need:
                    price[f.id] += bonus
            if s.get("lone") and sum(g.size > 0 for g in parts) == 1:
                price[f.id] += s["lone"]
            if s.get("spot"):
                where, bonus = s["spot"]
                if (where == "corner" and c in CORNERS) or (where == "center" and c == CENTER):
                    price[f.id] += bonus
        # an arrow float pulls one fish from anywhere on the board into the net and multiplies its price
        for c, f in zip(line, parts):
            if f.effect != "arrow":
                continue
            t = self.board[self.arrows.get(f.id, c)]
            if t.size and t.id not in fish:
                fish[t.id] = t
                price[t.id] = t.price + self.dice_price(t)
            if t.id in price:
                price[t.id] *= f.power
        size = {k: f.size for k, f in fish.items()}
        mods = [f for f in parts if not f.size]
        coins = 0
        for m in mods:
            if m.effect == "add":
                for k, f in fish.items():
                    if hits(self.rule(m).get("target"), f):
                        price[k] += m.power
            elif m.effect == "drain":
                for k in fish:
                    price[k] = max(0, price[k] - m.power)
        for m in mods:
            s = self.rule(m)
            if m.effect == "multiply":
                for k, f in fish.items():
                    if hits(s.get("target"), f):
                        price[k] *= m.power
            elif m.effect == "grow":
                for k in fish:
                    size[k] = min(self.R["maxSize"], size[k] + m.power)
            elif m.effect == "chest":
                coins += m.power
            elif m.effect == "timer":
                ticks = self.timers.get(m.id, 0)
                coins += m.power if ticks and ticks % s["every"] == 0 else 0
            elif m.effect == "dice":
                coins += self.rolls.get(m.id, 0)
        caught = [f._replace(price=price[k], size=size[k], net=self.cast) for k, f in fish.items()]
        eaten, birds = [], []
        for b in parts:
            s = self.rule(b)
            if b.effect != "bird" and not s.get("eats"):
                continue
            if b.size and all(f.id != b.id for f in caught):  # a predator already eaten cannot eat
                continue
            target = s.get("target") or s.get("eats")
            prey = next((f for f in caught if f.id != b.id and hits(target, f)), None)
            if prey is None:
                continue
            caught.remove(prey)
            eaten.append(prey)
            birds.append(b.id)
            if b.effect == "bird":
                coins += b.power + self.grown.get(b.id, 0)
            else:  # a predator fish adds twice the prey's value to its own
                caught = [f._replace(price=f.price + 2 * prey.price) if f.id == b.id else f for f in caught]
        if second is not None or extra is not None:
            require(second is not None and extra is not None and 0 <= second < 8)
            self._skill("double", extra)
            f = self.board[extra]
            require(extra in self.lines[second] and extra not in line and f.size
                    and f.id not in {x.id for x in caught + eaten})
            caught.append(f._replace(price=f.price + self.dice_price(f), net=self.cast))
        return Catch(caught, coins, eaten, birds)

    def collect(self, i, second=None, extra=None):
        board = self.board.copy()
        c = super().collect(i, second, extra)
        line_ids = {board[x].id for x in self.lines[i]}
        for uid in c.birds:  # kingfisher-type birds get better with every catch
            bird = next(f for f in board if f.id == uid)
            step = self.rule(bird).get("growSelf")
            if step:
                self.grown[uid] = self.grown.get(uid, 0) + step
        chests = [board[x] for x in self.lines[i] if board[x].effect == "chest"]
        self.pond = [f for f in self.pond if f.id not in {x.id for x in chests}]
        for chest in chests:
            for key in self.rule(chest).get("fry", []):
                self._add(key)
        for f in c.fish:
            spawn = self.rule(f).get("spawn")
            if spawn and self.draw_rng.index(100) < round(spawn[1] * 100):
                self._add(spawn[0])
        on_board = {f.id for f in board if f.id}
        for k, f in enumerate(self.pond):
            if self.rule(f).get("ripen") and f.id in on_board and f.id not in line_ids:
                self.pond[k] = f._replace(size=min(self.R["maxSize"], f.size + 1), price=f.price + 1)
        if self.tide < len(self.R["orderCounts"]) or self.cast < self.R["casts"]:
            self.offer = self._offer()
            self.phase = "draft"
        return c

    def _offer(self):
        pool = self.R["draftPool"]
        owned = {f.kind for f in self.pond + self.basket}
        allowed = {k for k in pool if not (self.SYMBOLS[k].get("unique") and k in owned)}
        offer = []
        while len(offer) < min(self.R["draftOffer"], len(allowed)):
            key = pool[self.shop_rng.index(len(pool))]
            if key in allowed and key not in offer:
                offer.append(key)
        return offer

    def pick(self, key):
        require(self.phase == "draft" and (key is None or key in self.offer))
        if key:
            for _ in range(self.SYMBOLS[key].get("pack", 1)):
                self._add(key)
        self.offer, self.phase = [], "ready"


# -- builder bot (balance report) ------------------------------------------------------------------

def line_value(g, i):
    c = g.preview(i)
    wanted = [o for o in g.orders if sum(o.matches(f) for f in g.basket) < o.count]
    useful = sum(any(o.matches(f) for o in wanted) for f in c.fish)
    future = 0
    for x in g.lines[i]:
        s = g.rule(g.board[x])
        future += sum(3 if g.SYMBOLS[k]["effect"] == "fish" else -3 for k in s.get("fry", []))
        if s.get("spawn") and any(f.id == g.board[x].id for f in c.fish):
            future += 3 * s["spawn"][1]
    return sum(f.price for f in c.fish) + c.bonus + 6 * useful + future


def best_line(g):
    return max(range(8), key=lambda i: (line_value(g, i), -i))


def plain(g, f):
    """The same piece without its special effect: a plain fish, or an empty cell for anything else."""
    if f.effect != "fish":
        return GRASS
    s = g.rule(f)
    return f._replace(kind="plain", price=(s["dice"] + 1) // 2 if "dice" in s else f.price,
                      color="red" if f.color == "wild" else f.color)


def gains(games=150):
    """Average best-line value a draft piece adds per appearance (how the builder judges offers)."""
    out = {}
    for key in Game3.R["draftPool"]:
        total = seen = 0
        for seed in range(games):
            g = Game3(seed)
            for _ in range(2 * g.SYMBOLS[key].get("pack", 1)):
                g._add(key)
            for _ in range(g.R["casts"]):
                g.draw()
                cells = [c for c, f in enumerate(g.board) if f.kind == key]
                best = best_line(g)
                if cells:
                    with_it, saved = line_value(g, best), g.board.copy()
                    for c in cells:
                        g.board[c] = plain(g, g.board[c])
                    total += with_it - line_value(g, best_line(g))
                    g.board, seen = saved, seen + 1
                g.collect(best)
                if g.phase == "draft":
                    g.pick(None)
        out[key] = total / seen if seen else 0
    return out


def play_builder(seed, gain, skip_at):
    """Multi-order bot: takes the best offered piece when its gain beats skip_at, buys by gain per coin."""
    g, picked = Game3(seed), 0
    while g.phase == "ready":
        for _ in range(g.R["casts"]):
            pending = [(o, o.count - (0 if o.kind == "pair" else sum(o.matches(f) for f in g.basket)))
                       for o in g.orders if not g.met(o, g.basket)]
            secured = len(pending) < len(g.orders)
            g.draw()
            if secured:
                pending = bots._multi_targets(g)
            bots._reroll(g, pending)
            catches = [g.preview(i) for i in range(len(g.lines))]
            g.collect(max(range(8), key=lambda i: bots._line_rank(catches[i], pending, secured, bots.MULTI)))
            if g.phase == "draft":
                best = max(g.offer, key=lambda k: gain.get(k, 0))
                take = gain.get(best, 0) > skip_at
                g.pick(best if take else None)
                picked += take
        g.finish(bots._plan(g, bots.MULTI))
        if g.phase == "shop":
            bots._stock_one(g, bots.SAFE)
            while True:
                offers = [k for k, n in g.stock.items() if n and k not in g.rod_keys
                          and gain.get(k, 0) > 0 and g.cost(k) <= g.coins]
                if not offers:
                    break
                g.buy(max(offers, key=lambda k: gain[k] / g.cost(k)))
            g.close()
    return g, picked


def report(games=400):
    gain = gains()
    gain.update({k: 2.0 for k in Game3.R["specials"] if k not in gain})
    print(f"v3 builder bot, {games} seeds")
    print("| bot | won | median net (won) | picks/game |")
    print("|---|---:|---:|---:|")
    for label, skip_at in (("picky (skip gain<=2)", 2.0), ("greedy (take all)", float("-inf"))):
        won, scores, picks = 0, [], 0
        for seed in range(games):
            g, picked = play_builder(seed, gain, skip_at)
            won += g.phase == "won"
            scores += [g.score] if g.phase == "won" else []
            picks += picked
        print(f"| {label} | {won / games:.1%} | {median(scores) if scores else 0} | {picks / games:.1f} |")
    print("gain: " + ", ".join(f"{k}:{v:.1f}" for k, v in sorted(gain.items(), key=lambda x: -x[1])))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--games", type=int, default=400)
    report(ap.parse_args().games)
