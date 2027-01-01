"""Rules v3 content prototype (Python only). Extends the v2 Game with effect families 2-13 from
build/内容设计_v1.md and measures, per symbol, how often it changes the best line ("influence").

python -X utf8 -B proto3.py [--games 400]
"""
from __future__ import annotations

import argparse
import json
from collections import defaultdict
from math import prod
from pathlib import Path

import sim
from sim import Fish, Catch, Game, R

ROOT = Path(__file__).resolve().parent
_D = json.loads((ROOT / "content_lake_draft.json").read_text(encoding="utf-8"))
DRAFT = _D["symbols"] + [_D["control"]]
S = {**sim.SYMBOLS, **{s["id"]: s for s in DRAFT}}
CORNERS, CENTER = {0, 2, 6, 8}, 4
_v2_matches = sim.Order.matches


def _matches(order, f):
    if order.kind == "color" and f.color == "wild" and f.size:
        return True
    return _v2_matches(order, f)


sim.Order.matches = _matches


def hits(target, f):
    if not target or not f.size:
        return bool(f.size)
    kind, value = target
    if kind == "color":
        return f.color == value or f.color == "wild"
    if kind == "size":
        return f.size == int(value)
    return f.kind == value


class Game3(Game):
    def __init__(self, seed, extra=()):
        sim.SYMBOLS.update(S)
        super().__init__(seed)
        self.timers = defaultdict(int)
        self.rolls, self.arrows, self.bonus_power = {}, {}, defaultdict(int)
        for key in extra:
            self._add(key)

    def draw(self):
        super().draw()
        for cell, f in enumerate(self.board):
            s = S.get(f.kind, {})
            if f.effect == "dice" or s.get("dice"):
                self.rolls[f.id] = 1 + self.draw_rng.index(s.get("dice") or f.power)
            if f.effect == "arrow":
                self.arrows[f.id] = [c for c in range(9) if c != cell][self.draw_rng.index(8)]
            if f.effect == "timer":
                self.timers[f.id] += 1

    def preview(self, i, second=None, extra=None):
        sim.require(self.phase == "board" and 0 <= i < 8)
        line = self.lines[i]
        parts = [(c, self.board[c]) for c in line]
        fish = {f.id: f for _, f in parts if f.size}
        price = {k: f.price + (self.rolls.get(k, 0) if S.get(f.kind, {}).get("dice") else 0) + self.bonus_power[k]
                 for k, f in fish.items()}
        size = {k: f.size for k, f in fish.items()}
        coins = 0
        # families on fish themselves: school, set, spot
        for c, f in parts:
            if not f.size:
                continue
            s = S[f.kind]
            if s.get("school"):
                price[f.id] += s["school"] * (sum(g.kind == f.kind for _, g in parts) - 1)
            if s.get("set"):
                color, k, n = s["set"]
                if sum(hits(["color", color], g) for _, g in parts) >= k:
                    price[f.id] += n
            if s.get("lone") and sum(bool(g.size) for _, g in parts) == 1:
                price[f.id] += s["lone"]
            if s.get("spot"):
                where, n = s["spot"]
                if (where == "corner" and c in CORNERS) or (where == "center" and c == CENTER):
                    price[f.id] += n
        # arrows pull one fish from anywhere on the board, doubled
        for c, f in parts:
            if f.effect == "arrow":
                t = self.board[self.arrows.get(f.id, c)]
                if t.size and t.id not in fish:
                    fish[t.id] = t
                    price[t.id] = t.price + self.bonus_power[t.id]
                    size[t.id] = t.size
                if t.id in price:
                    price[t.id] *= f.power
        mods = [f for _, f in parts if not f.size]
        for m in mods:
            s = S.get(m.kind, {})
            if m.effect == "add":
                for k, f in fish.items():
                    if hits(s.get("target"), f):
                        price[k] += m.power
            elif m.effect == "drain":
                for k in fish:
                    price[k] = max(0, price[k] - m.power)
        for m in mods:
            s = S.get(m.kind, {})
            if m.effect == "multiply":
                for k, f in fish.items():
                    if hits(s.get("target"), f):
                        price[k] *= m.power
            elif m.effect == "grow":
                for k in fish:
                    size[k] = min(R["maxSize"], size[k] + m.power)
            elif m.effect == "chest":
                coins += m.power
            elif m.effect == "timer" and self.timers[m.id] % S[m.kind]["every"] == 0:
                coins += m.power
            elif m.effect == "dice":
                coins += self.rolls.get(m.id, 0)
        order = [k for _, f in parts if f.id in fish for k in [f.id]] + [k for k in fish if k not in {f.id for _, f in parts}]
        caught = [fish[k]._replace(price=price[k], size=size[k], net=self.cast) for k in order]
        eaten, birds = [], []
        # predators: v2 birds eat the first fish; targeted ones eat the first matching fish
        for _, b in parts:
            s = S.get(b.kind, {})
            if b.effect == "bird" or s.get("eats"):
                target = s.get("target") or s.get("eats")
                prey = next((f for f in caught if f.id != b.id and hits(target, f)), None)
                if prey:
                    caught.remove(prey)
                    eaten.append(prey)
                    birds.append(b.id)
                    coins += b.power + self.bonus_power[b.id] if b.effect == "bird" else 0
                    if b.effect == "fish":  # predator fish: swallows the prey's value twice over, same net
                        caught = [f._replace(price=f.price + 2 * prey.price) if f.id == b.id else f for f in caught]
        return Catch(caught, coins, eaten, birds)

    def collect(self, i, second=None, extra=None):
        line = self.lines[i]
        c = super().collect(i)
        used = {self.board[x].id for x in line}
        for b in self.birds_with_growth(c):
            self.bonus_power[b] += S[self.kind_of(b)]["growSelf"]
        chests = [f for f in (self.board[x] for x in line) if f.effect == "chest"]
        self.pond = [f for f in self.pond if f.id not in {x.id for x in chests}]
        for chest in chests:
            for key in S[chest.kind].get("fry", []):
                self._add(key)
        for f in c.fish:
            spawn = S.get(f.kind, {}).get("spawn")
            if spawn and self.draw_rng.index(100) < spawn[1] * 100:
                self._add(spawn[0])
        for k, f in enumerate(self.pond):
            if S.get(f.kind, {}).get("ripen") and f.id in {b.id for b in self.board} and f.id not in used:
                self.pond[k] = f._replace(size=min(R["maxSize"], f.size + 1), price=f.price + 1)
        return c

    def finish(self, plan):
        """v3 candidate: later tides need more delivered orders (QUOTA per tide; v2 = 1 everywhere)."""
        tide, score = self.tide, self.score
        super().finish(plan)
        need = QUOTA[tide - 1] if tide - 1 < len(QUOTA) else 1
        if self.phase in ("shop", "won") and len(plan) < need:
            self.score, self.passed, self.phase = score, self.passed - 1, "lost"

    def kind_of(self, uid):
        return next((f.kind for f in self.board if f.id == uid), "")

    def birds_with_growth(self, c):
        return [b for b in c.birds if S.get(self.kind_of(b), {}).get("growSelf")]


EXTRA = ("school", "set", "spot", "spawn", "ripen", "dice", "eats", "growSelf", "unique", "lone", "pack")
for _s in DRAFT:
    if _s["effect"] == "fish":
        plain = {k: v for k, v in _s.items() if k not in EXTRA}
        plain["id"] = "plain_" + _s["id"]
        if _s.get("dice"):
            plain["price"] = (_s["dice"] + 1) // 2
        if _s.get("color") == "wild":
            plain["color"] = "red"
        S[plain["id"]] = plain


def line_value(g, i):
    c = g.preview(i)
    open_targets = [o for o in g.orders if sum(o.matches(f) for f in g.basket) < o.count]
    useful = sum(any(o.matches(f) for o in open_targets) for f in c.fish)
    future = 0
    for x in g.lines[i]:
        s = S.get(g.board[x].kind, {})
        future += 3 * len(s.get("fry", []))
        if s.get("spawn") and any(f.id == g.board[x].id for f in c.fish):
            future += 3 * s["spawn"][1]
    return sum(f.price for f in c.fish) + c.bonus + 6 * useful + future


def baseline(f):
    """Same piece with its special effect stripped: plain fish for fish, empty cell otherwise."""
    if f.effect == "fish" and ("plain_" + f.kind) in S:
        return Game.sample("plain_" + f.kind)._replace(id=f.id)
    return sim.GRASS


def best_line(g):
    return max(range(8), key=lambda i: (line_value(g, i), -i))


def probe(games=400):
    rows = []
    for sym in DRAFT:
        key = sym["id"]
        seen = mattered = 0
        for seed in range(games):
            g = Game3(seed, extra=[key] * (2 * sym.get("pack", 1)))
            for _ in range(R["casts"]):
                g.draw()
                cells = [c for c, f in enumerate(g.board) if f.kind == key]
                if cells:
                    seen += 1
                    best = best_line(g)
                    saved = g.board.copy()
                    for c in cells:
                        g.board[c] = baseline(g.board[c])
                    without = best_line(g)
                    g.board = saved
                    mattered += best != without
                    g.collect(best)
                else:
                    g.collect(best_line(g))
        rows.append((key, sym["name"], seen, mattered, mattered / seen if seen else 0))
    return rows


def gains(games=200):
    """Average best-line value added per appearance, versus the stripped baseline (used by the builder bot)."""
    out = {}
    for sym in DRAFT:
        key, total, seen = sym["id"], 0, 0
        for seed in range(games):
            g = Game3(seed, extra=[key] * (2 * sym.get("pack", 1)))
            for _ in range(R["casts"]):
                g.draw()
                cells = [c for c, f in enumerate(g.board) if f.kind == key]
                best = best_line(g)
                if cells:
                    with_it = line_value(g, best)
                    saved = g.board.copy()
                    for c in cells:
                        g.board[c] = baseline(g.board[c])
                    total += with_it - line_value(g, best_line(g))
                    seen += 1
                    g.board = saved
                g.collect(best)
        out[key] = total / seen if seen else 0
    return out


DRAFT_EVERY = None  # None, "tide" or "cast": free 1-of-3 pick (Landlord-style draft)
SKIP_BELOW = 0.0    # builder skips the pick when the best offer adds less than this per appearance
POND_CAP = 99       # ... or when the pond already holds this many pieces
SKIP_COINS = 0      # coins paid for skipping a pick
QUOTA = [1, 1, 1, 1, 1]  # orders that must be delivered per tide


def _draft(g, gain):
    pool = [s["id"] for s in _D["symbols"] if not s.get("unique")]
    offer = [pool[g.shop_rng.index(len(pool))] for _ in range(3)]
    best = max(offer, key=lambda k: gain.get(k, 0))
    if gain.get(best, 0) > SKIP_BELOW and len(g.pond) < POND_CAP:
        for _ in range(S[best].get("pack", 1)):
            g._add(best)
    elif SKIP_COINS:
        g.coins = min(R["maxCarryCoins"], g.coins + SKIP_COINS)


def play_builder(cls, seed, gain):
    """Multi-order bot in the tide; in the shop it first covers upcoming orders, then buys the
    special with the best gain per coin while it can afford one."""
    import bots
    g = cls(seed)
    if DRAFT_EVERY == "cast":
        _collect = g.collect

        def collect(i, *a, **k):
            c = _collect(i, *a, **k)
            _draft(g, gain)
            return c
        g.collect = collect
    while g.phase == "ready":
        for _ in range(R["casts"]):
            pending = [(o, o.count - (0 if o.kind == "pair" else sum(o.matches(f) for f in g.basket)))
                       for o in g.orders if not g.met(o, g.basket)]
            secured = len(pending) < len(g.orders)
            g.draw()
            if secured:
                pending = bots._multi_targets(g)
            bots._reroll(g, pending)
            catches = [g.preview(i) for i in range(len(g.lines))]
            g.collect(max(range(8), key=lambda i: bots._line_rank(catches[i], pending, secured, bots.MULTI)))
        g.finish(bots._plan(g, bots.MULTI))
        if g.phase == "shop":
            if DRAFT_EVERY == "tide":
                _draft(g, gain)
            bots._stock_one(g, bots.SAFE)
            while True:
                offers = [k for k, n in g.stock.items() if n and k not in g.rod_keys and k in gain
                          and gain[k] > 0 and g.cost(k) <= g.coins]
                if not offers:
                    break
                g.buy(max(offers, key=lambda k: gain[k] / g.cost(k)))
            g.close()
    return g


def full(games=1000):
    """Whole runs with the four v2 bots: v2 shop pool vs v2 + lake draft in the special pool."""
    from statistics import median
    import bots
    v2_pool = list(R["specials"])
    draft_pool = v2_pool + [s["id"] for s in _D["symbols"] if not s.get("unique") and "cost" in s]
    rows = []
    for label, cls, pool in (("v2", Game, v2_pool), ("v2+湖草案", Game3, draft_pool)):
        R["specials"] = pool
        for strategy, name in enumerate(bots.NAMES):
            won, scores, bought = 0, [], defaultdict(int)
            for seed in range(games):
                g = bots.play(cls, seed, strategy)
                won += g.phase == "won"
                if g.phase == "won":
                    scores.append(g.score)
                for f in g.pond + g.basket:
                    if f.kind in S and f.kind not in sim.R["start"]:
                        bought[f.kind] += 1
            top = ", ".join(f"{k}:{n}" for k, n in sorted(bought.items(), key=lambda x: -x[1])[:5])
            rows.append(f"| {label} | {name} | {won}/{games} ({won / games:.1%}) | {median(scores) if scores else 0} | {top} |")
    gain = gains(150)
    gain.update({k: 2.0 for k in v2_pool if k not in gain})  # v2 specials: flat estimate
    for label, cls, pool in (("v2", Game, v2_pool), ("v2+湖草案", Game3, draft_pool)):
        R["specials"] = pool
        won, scores, bought = 0, [], defaultdict(int)
        for seed in range(games):
            g = play_builder(cls, seed, gain)
            won += g.phase == "won"
            if g.phase == "won":
                scores.append(g.score)
            for f in g.pond + g.basket:
                if f.kind in S and f.kind not in sim.R["start"]:
                    bought[f.kind] += 1
        top = ", ".join(f"{k}:{n}" for k, n in sorted(bought.items(), key=lambda x: -x[1])[:6])
        rows.append(f"| {label} | 构筑型 | {won}/{games} ({won / games:.1%}) | {median(scores) if scores else 0} | {top} |")
    R["specials"] = v2_pool
    rows.append("\ngain/appearance: " + ", ".join(f"{k}:{v:.1f}" for k, v in sorted(gain.items(), key=lambda x: -x[1])))
    return rows


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--games", type=int, default=400)
    ap.add_argument("--full", action="store_true")
    ap.add_argument("--builder", type=int, nargs="*", help="only the builder bot, for each listed specialCount")
    ap.add_argument("--draft", choices=["tide", "cast"])
    ap.add_argument("--skip-below", type=float, default=0.0)
    ap.add_argument("--pond-cap", type=int, default=99)
    ap.add_argument("--skip-coins", type=int, default=0)
    ap.add_argument("--order-counts", help="comma list overriding orderCounts per tide, e.g. 2,3,3,4,4")
    ap.add_argument("--casts", type=int, help="override casts per tide")
    ap.add_argument("--quota", help="orders that must be delivered per tide, e.g. 1,1,2,2,2")
    a = ap.parse_args()
    if a.order_counts:
        R["orderCounts"] = [int(x) for x in a.order_counts.split(",")]
    if a.casts:
        R["casts"] = a.casts
    if a.quota:
        QUOTA[:] = [int(x) for x in a.quota.split(",")]
    DRAFT_EVERY, SKIP_BELOW, POND_CAP, SKIP_COINS = a.draft, a.skip_below, a.pond_cap, a.skip_coins
    if a.builder is not None:
        from statistics import median
        gain = gains(150)
        gain.update({k: 2.0 for k in R["specials"] if k not in gain})
        base_pool, base_count = list(R["specials"]), R["specialCount"]
        R["specials"] = base_pool + [s["id"] for s in _D["symbols"] if not s.get("unique") and "cost" in s]
        print("| 特供位 | 通关 | 通关局净分中位 | 每局平均买新件 |")
        print("|---:|---|---:|---:|")
        for count in a.builder or [base_count]:
            R["specialCount"] = count
            won, scores, new = 0, [], 0
            for seed in range(a.games):
                g = play_builder(Game3, seed, gain)
                won += g.phase == "won"
                scores += [g.score] if g.phase == "won" else []
                new += sum(1 for f in g.pond + g.basket if f.kind in {s["id"] for s in _D["symbols"]})
            print(f"| {count} | {won / a.games:.1%} | {median(scores) if scores else 0} | {new / a.games:.2f} |")
        R["specials"], R["specialCount"] = base_pool, base_count
        raise SystemExit
    if a.full:
        print("| 规则 | 策略 | 通关 | 通关局净分中位 | 局末塘/篓里最多的非起手符号 |")
        print("|---|---|---|---:|---|")
        print("\n".join(full(a.games)))
        raise SystemExit
    print("| id | 名 | 上盘次 | 改变最优线 | 影响力 |")
    print("|---|---|---:|---:|---:|")
    for key, name, seen, mattered, rate in probe(a.games):
        flag = "" if rate >= 0.03 else " ⚠<3%"
        print(f"| {key} | {name} | {seen} | {mattered} | {rate:.1%}{flag} |")
