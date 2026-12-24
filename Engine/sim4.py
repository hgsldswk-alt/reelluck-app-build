"""Rules v4 reference engine: four spots, generalized abilities, charms, eight rods, bosses, difficulty.

The Swift engine mirrors this file; change both. Data: Sources/ReelLuckEngine/Rules_v4.json (make_rules_v4.py).
python -X utf8 -B sim4.py --games 300            # bot report per spot
python -X utf8 -B sim4.py --influence            # does each piece / charm change the best line?
"""
from __future__ import annotations

import argparse
import json
from functools import lru_cache
from multiprocessing import Pool
from statistics import median
from typing import NamedTuple

import bots
import sim
from sim import GRASS, Game, Order, require
from sim3 import Game3, hits

DATA = json.loads((sim.ROOT / "Sources/ReelLuckEngine/Rules_v4.json").read_text(encoding="utf-8"))
SYMBOLS = {s["id"]: s for s in DATA["symbols"]}
CHARMS = {c["id"]: c for c in DATA["charms"]}
RODS = {r["id"]: r for r in DATA["rods"]}
SPOTS = DATA["locations"]
CORNERS, CENTER, EDGES = (0, 2, 6, 8), 4, (1, 3, 5, 7)
RARITY_WEIGHT = {1: 6, 2: 3, 3: 1}


class Catch4(NamedTuple):
    fish: list
    bonus: int
    eaten: list
    birds: list
    points: int
    spawns: list


def matches(target, f):
    """Target of an ability: like sim3.hits plus ["any", ""]."""
    if target and target[0] == "any":
        return bool(f.size)
    return hits(target, f)


class Game4(Game3):
    spot = 0

    def __init__(self, seed, difficulty=0, run_mods=None):
        if isinstance(seed, str):
            version, location, seed = sim.decode(seed)
            require(version == 4 and location % 4 == self.spot)
            difficulty = location // 4
        self.difficulty = difficulty
        self.run_mods = dict(run_mods or {})
        R = dict(type(self).R, location=self.spot + 4 * difficulty)
        if difficulty >= 3:
            R["start"] = R["start"] + [R["junk"]] * 2
        if difficulty >= 4:
            R["initialCoins"], R["maxCarryCoins"] = 0, R["maxCarryCoins"] - 3
        if difficulty >= 5:
            R["specialCount"] -= 1
        if difficulty >= 7:
            R["draftOffer"] -= 1
        self.R = R
        self.run_seed, self.endless_mode = seed, False
        self.charms, self.charm_offer, self.charm_stock = [], [], []
        self.redraws = 0
        super().__init__(seed)

    # -- run modifiers, charm flags and limits -------------------------------------------------
    @property
    def tides(self):
        return len(self.R["orderCounts"])

    def boss_at(self, tide):
        """The run's boss; endless tides move on to the spot's next one."""
        bosses = self.R["bosses"]
        return bosses[(self.run_seed + max(0, tide - self.tides)) % len(bosses)]

    @property
    def boss_id(self):
        return self.boss_at(self.tide)

    def _deal(self, tide):
        return self.order_rng.shuffle(self.CATALOG.copy())[:self.R["orderCounts"][min(tide, self.tides) - 1]]

    def mods(self):
        m = dict(self.run_mods)
        if self.tide >= self.tides:
            m.update(DATA["bossMods"][self.boss_id])
        return m

    def flag(self, name):
        if self.mods().get("noCharms"):
            return 0
        return sum(CHARMS[c].get("flags", {}).get(name, 0) for c in self.charms)

    def casts_allowed(self):
        final = self.tide >= self.tides
        extra = self.flag("finalCast") - (1 if self.difficulty >= 6 else 0) if final else 0
        return self.R["casts"] + self.mods().get("casts", 0) + extra

    def need(self):
        return self.mods().get("need", 1)

    def lines_allowed(self):
        kind = self.mods().get("lines")
        return {None: range(8), "straight": range(6), "slant": (1, 4, 6, 7), "rows": range(3)}[kind]

    def cost(self, key):
        base = CHARMS[key]["cost"] if key in CHARMS else RODS[key]["cost"] if key in RODS else SYMBOLS[key]["cost"]
        return max(1, base + (1 if self.difficulty >= 1 else 0) - self.flag("discount"))

    # -- board -----------------------------------------------------------------------------------
    def _deal_board(self):
        fixed = self._locked()
        blocked = [4] if self.mods().get("noCenter") else []
        pool = [f for f in self.pond if fixed is None or f.id != fixed.id]
        lock = self.lock if fixed is not None else None
        cells = [c for c in range(9) if c not in blocked and c != lock]
        for _ in range(self.R["water"]):  # dark water cells: empty this cast
            cells.pop(self.draw_rng.index(len(cells)))
        pool += [GRASS] * max(0, len(cells) - len(pool))
        board = [GRASS] * 9
        for c, f in zip(cells, self.draw_rng.shuffle(pool)):
            board[c] = f
        if fixed is not None:
            board[lock] = fixed
        self.board = board
        self.lock = None
        self.phase = "board"
        self.original = board.copy()
        for cell in range(9):
            self._arm(cell)

    def draw(self):
        require(self.phase == "ready" and self.cast < self.casts_allowed())
        self.cast += 1
        self._deal_board()

    def _skill(self, rod, cell, phase="board"):
        require(not self.mods().get("noRods"))
        super()._skill(rod, cell, phase)

    def reroll(self, cell):
        self._skill("reroll", cell)
        pool = self.outside()
        require(pool and self.board[cell].id)
        self.board[cell] = pool[self.draw_rng.index(len(pool))]
        self.used = True
        self._arm(cell)

    def grow(self, cell):
        require(not self.mods().get("noGrow"))
        Game.grow(self, cell)

    def hold_candidates(self):
        if (self.phase != "ready" or not 0 < self.cast < self.casts_allowed() or self.used
                or "hold" not in self.rods or self.mods().get("noRods")):
            return []
        ids = {f.id for f in self.pond}
        return [i for i, f in enumerate(self.board) if f.id and f.id in ids]

    def recast(self):
        require(self.phase == "board" and "recast" in self.rods and not self.used
                and not self.mods().get("noRods"))
        self.used = True
        self._deal_board()

    def swap(self, a, b):
        self._skill("swap", a)
        require(0 <= b < 9 and a != b and not (self.mods().get("noCenter") and 4 in (a, b)))
        self.board[a], self.board[b] = self.board[b], self.board[a]
        self.used = True

    def sweep(self, cell):
        self._skill("sweep", cell)
        f = self.board[cell]
        require(f.id and f.effect in ("junk", "drain", "bird"))
        self.pond = [p for p in self.pond if p.id != f.id]
        self.board[cell] = GRASS
        self.used = True

    def clone(self, cell):
        self._skill("clone", cell)
        f = self.board[cell]
        require(f.size and f.effect == "fish")
        self._add(f.kind)
        self.used = True

    # -- scoring ---------------------------------------------------------------------------------
    def _cond(self, cond, cell, f, ctx):
        name, _, arg = cond.partition(":")
        i, parts, fish = ctx["line"], ctx["parts"], ctx["fish"]
        if name == "row":
            return i < 3
        if name == "col":
            return 3 <= i < 6
        if name == "diag":
            return i >= 6
        if name in ("top", "middle", "bottom"):
            return i == ("top", "middle", "bottom").index(name)
        if name == "first":
            return self.cast == 1
        if name == "last":
            return self.cast == self.casts_allowed()
        if name == "odd":
            return self.cast % 2 == 1
        if name == "even":
            return self.cast % 2 == 0
        if name == "full":
            return len(fish) == 3
        if name == "lone":
            return len(fish) == 1
        if name == "trio":
            colors = [g.color for g in fish if g.color != "wild"]
            return len(fish) == 3 and len(set(colors)) == len(colors)
        if name == "mono":
            return len(fish) == 3 and len({g.color for g in fish if g.color != "wild"}) <= 1
        if name == "pair":
            kinds = [g.kind for g in parts if g.id]
            return len(kinds) != len(set(kinds))
        if name == "samesize":
            return len(fish) == 3 and len({g.size for g in fish}) == 1
        if name == "water":
            return any(not g.id for g in parts)
        if name == "tool":
            return any(g.id and not g.size and (f is None or g.id != f.id) for g in parts)
        if name == "junk":
            return any(g.effect in ("junk", "drain") for g in parts)
        if name in ("red", "blue", "gold"):
            return sum(matches(["color", name], g) for g in fish) >= 2
        if name == "has":
            return any(g.kind == arg for g in parts)
        if name in ("center", "corner", "edge"):
            return cell is not None and cell in {"center": (4,), "corner": CORNERS, "edge": EDGES}[name]
        if name == "pondMax":
            return len(self.pond) <= int(arg)
        if name == "pondMin":
            return len(self.pond) >= int(arg)
        if name == "coinsMax":
            return self.coins <= int(arg)
        if name == "coinsMin":
            return self.coins >= int(arg)
        if name == "basketMin":
            return len(self.basket) >= int(arg)
        raise ValueError(cond)

    def _count(self, per, f, ctx, target=None):
        parts, fish = ctx["parts"], ctx["fish"]
        others = [g for g in fish if f is None or g.id != f.id]
        if per is None:
            return 1
        if per == "water":
            return sum(not g.id for g in parts)
        if per == "tool":
            return sum(bool(g.id) and not g.size and (f is None or g.id != f.id) for g in parts)
        if per == "drain":
            return sum(g.effect in ("junk", "drain") for g in parts)
        if per == "same":
            kind = target.kind if target is not None else f.kind if f is not None else None
            return max(0, sum(g.kind == kind for g in parts) - 1) if kind else 0
        if per == "fish":
            return len(others)
        if per in ("red", "blue", "gold"):
            return sum(matches(["color", per], g) for g in others)
        if per == "big":
            return sum(g.size == 3 for g in others)
        source, _, rest = per.partition(":")
        what, _, step = rest.partition("/")
        pool = self.basket if source == "basket" else self.pond
        if what == "species":
            n = len({g.kind for g in pool})
        elif what == "all":
            n = len(pool)
        elif what == "fish":
            n = sum(bool(g.size) for g in pool)
        elif what == "junk":
            n = sum(g.effect in ("junk", "drain") for g in pool)
        elif what.startswith("size"):
            n = sum(g.size == int(what[4:]) for g in pool)
        else:
            n = sum(matches(["color", what], g) for g in pool)
        return n // int(step)

    def _abilities(self, parts, line):
        """(cell, piece, ability) for pieces in the line, then (None, None, ability) for charms."""
        mods = self.mods()
        out = []
        for c, f in zip(line, parts):
            if f.id and not (mods.get("noTools") and not f.size):
                out += [(c, f, a) for a in SYMBOLS.get(f.kind, {}).get("abilities", [])]
        if not mods.get("noCharms"):
            out += [(None, None, a) for name in self.charms for a in CHARMS[name].get("abilities", [])]
        return out

    def preview(self, i, second=None, extra=None):
        require(self.phase == "board" and i in self.lines_allowed())
        mods = self.mods()
        notools = mods.get("noTools")
        line = self.lines[i]
        parts = [self.board[c] for c in line]
        fish, cell_of = {}, {}
        for c, f in zip(line, parts):
            if f.size:
                fish[f.id], cell_of[f.id] = f, c
        price = {k: f.price + self.dice_price(f) for k, f in fish.items()}
        for c, f in zip(line, parts):
            if not f.size:
                continue
            s = self.rule(f)
            if s.get("school"):
                price[f.id] += s["school"] * (sum(g.kind == f.kind for g in parts) - 1)
            if s.get("set"):
                color, need, bonus = s["set"]
                if sum(matches(["color", color], g) for g in parts) >= need:
                    price[f.id] += bonus
            if s.get("lone") and sum(g.size > 0 for g in parts) == 1:
                price[f.id] += s["lone"]
            if s.get("spot"):
                where, bonus = s["spot"]
                if (where == "corner" and c in CORNERS) or (where == "center" and c == CENTER):
                    price[f.id] += bonus
        if not notools:
            for c, f in zip(line, parts):
                if f.effect != "arrow":
                    continue
                target_cell = self.arrows.get(f.id, c)
                t = self.board[target_cell]
                if t.size and t.id not in fish:
                    fish[t.id], cell_of[t.id] = t, target_cell
                    price[t.id] = t.price + self.dice_price(t)
                if t.id in price:
                    price[t.id] *= f.power

        ctx = dict(line=i, parts=parts, fish=[f for f in parts if f.size])
        active = [(c, f, a) for c, f, a in self._abilities(parts, line)
                  if a.get("on") != "tide" and all(self._cond(x, c, f, ctx) for x in a.get("cond", []))]

        def targets(f, a):
            to = a.get("to")
            if to is None:
                if f is not None and f.size:
                    return [f.id] if f.id in fish else []
                return list(fish)
            if to[0] == "pos":
                cells = {"corner": CORNERS, "center": (4,), "edge": EDGES}[to[1]]
                return [k for k in fish if cell_of[k] in cells]
            if to[0] == "other":
                return [k for k in fish if f is None or k != f.id]
            return [k for k, g in fish.items() if matches(to, g)]

        tools = [m for m in parts if not m.size]
        for m in tools:
            target = self.rule(m).get("target")
            if m.effect == "add" and not notools:
                for k, f in fish.items():
                    if matches(target, f):
                        price[k] += m.power
            elif m.effect == "drain" and not self.flag("noDrain"):
                for k in fish:
                    price[k] = max(0, price[k] - m.power)
        for c, f, a in active:
            if "price" in a:
                for k in targets(f, a):
                    price[k] = max(0, price[k] + a["price"] * self._count(a.get("per"), f, ctx, fish[k]))
        for m in tools:
            if m.effect == "multiply" and not notools:
                for k, f in fish.items():
                    if matches(self.rule(m).get("target"), f):
                        price[k] *= m.power
        for c, f, a in active:
            if "times" in a and self._count(a.get("per"), f, ctx) > 0:
                for k in targets(f, a):
                    price[k] *= a["times"]

        size = {k: f.size for k, f in fish.items()}
        no_grow, coins, points, spawns = mods.get("noGrow"), 0, 0, []
        for m in tools:
            if notools:
                break
            s = self.rule(m)
            if m.effect == "grow" and not no_grow:
                for k in fish:
                    size[k] = min(self.R["maxSize"], size[k] + m.power)
            elif m.effect == "chest":
                coins += m.power + self.flag("chestCoins")
            elif m.effect == "timer":
                ticks = self.timers.get(m.id, 0)
                coins += m.power if ticks and ticks % s["every"] == 0 else 0
            elif m.effect == "dice":
                coins += self.rolls.get(m.id, 0)
        for c, f, a in active:
            if "grow" in a and not no_grow:
                for k in targets(f, a):
                    size[k] = min(self.R["maxSize"], size[k] + a["grow"] * self._count(a.get("per"), f, ctx, fish[k]))
            coins += a.get("coins", 0) * self._count(a.get("per"), f, ctx)
            points += a.get("points", 0) * self._count(a.get("per"), f, ctx)
            if "spawn" in a:
                spawns.append(a["spawn"])

        halve, cap = mods.get("halve"), mods.get("capPrice")
        for k, f in fish.items():
            if halve and (f.size == 3 if halve == "big" else f.size == 1 if halve == "small" else f.color == halve):
                price[k] //= 2
            if cap:
                price[k] = min(price[k], cap)
            if mods.get("noCorners") and cell_of[k] in CORNERS:
                price[k] = 0
        caught = [f._replace(price=price[k], size=size[k], net=self.cast) for k, f in fish.items()]

        eaten, birds = [], []
        hungry = not self.flag("birdShy") or sum(bool(p.size) for p in parts) >= 3
        for b in ([] if self.flag("noBirds") else parts):
            s = self.rule(b)
            predator = bool(b.size and s.get("eats"))
            bird = b.effect == "bird"
            if not (predator or bird) or (bird and not hungry):
                continue
            if b.size and all(f.id != b.id for f in caught):
                continue
            target = s.get("target") or s.get("eats")
            for _ in range(2 if bird and self.flag("birdTwice") else 1):
                prey = next((f for f in caught if f.id != b.id and matches(target, f)), None)
                if prey is None:
                    break
                caught.remove(prey)
                eaten.append(prey)
                birds.append(b.id)
                if bird:
                    coins += b.power + self.grown.get(b.id, 0) + self.flag("birdCoins")
                    points += self.flag("birdPoints")
                else:
                    bonus = (2 + self.flag("predator")) * prey.price
                    caught = [f._replace(price=f.price + bonus) if f.id == b.id else f for f in caught]
                    coins += self.flag("predatorCoins")

        if mods.get("loner") and len(caught) == 1:
            caught = []
        if mods.get("twoMost") and len(caught) > 2:
            keep = sorted(range(len(caught)), key=lambda n: (-caught[n].price, n))[:2]
            caught = [f for n, f in enumerate(caught) if n in keep]
        if second is not None or extra is not None:
            require(second is not None and extra is not None and second in self.lines_allowed())
            self._skill("double", extra)
            f = self.board[extra]
            require(extra in self.lines[second] and extra not in line and f.size
                    and f.id not in {x.id for x in caught + eaten})
            caught.append(f._replace(price=f.price + self.dice_price(f), net=self.cast))
        if mods.get("noCoins"):
            coins = 0
        return Catch4(caught, coins, eaten, birds, points, spawns)

    def collect(self, i, second=None, extra=None):
        board = self.board.copy()
        mods = self.mods()
        c = self.preview(i, second, extra)
        removed = {f.id for f in c.fish + c.eaten}
        self.pond = [f for f in self.pond if f.id not in removed]
        self.basket.extend(c.fish)
        self.boss |= any(f.effect == "boss" for f in c.fish)
        self.coins += c.bonus
        self.score += c.points
        self.used |= second is not None
        self.history.append((self.tide, self.cast, self.original, self.board, i, second, extra, c))
        self.phase = "ready"

        line_ids = {board[x].id for x in self.lines[i]}
        for uid in c.birds:
            bird = next(f for f in board if f.id == uid)
            step = self.rule(bird).get("growSelf")
            if step:
                self.grown[uid] = self.grown.get(uid, 0) + step
        if not mods.get("noTools"):
            chests = [board[x] for x in self.lines[i] if board[x].effect == "chest"]
            self.pond = [f for f in self.pond if f.id not in {x.id for x in chests}]
            for chest in chests:
                for key in self.rule(chest).get("fry", []):
                    self._add(key)
        for f in c.fish:
            spawn = self.rule(f).get("spawn")
            if spawn and self.draw_rng.index(100) < round(spawn[1] * 100):
                self._add(spawn[0])
        for key, chance in c.spawns:
            if self.draw_rng.index(100) < round(chance * 100):
                self._add(key)
        if self.flag("birdFry"):
            for uid in c.birds:
                if next(f for f in board if f.id == uid).effect == "bird":
                    self._add(self.R["refund"])
        on_board = {f.id for f in board if f.id}
        for k, f in enumerate(self.pond):
            if self.rule(f).get("ripen") and f.id in on_board and f.id not in line_ids:
                self.pond[k] = f._replace(size=min(self.R["maxSize"], f.size + 1), price=f.price + 1)
        self.coins = max(0, self.coins - mods.get("tax", 0))
        if mods.get("rot"):
            self.pond = [f._replace(price=max(0, f.price - 1)) if f.size and f.id in on_board
                         and f.id not in line_ids else f for f in self.pond]
        if not mods.get("noDraft") and (self.endless_mode or self.tide < self.tides or self.cast < self.casts_allowed()):
            self.offer = self._offer()
            self.phase = "draft"
        return c

    # -- draft, charms, orders, shop -------------------------------------------------------------
    def _offer(self):
        pool = self.R["draftPool"]
        owned = {f.kind for f in self.pond + self.basket}
        allowed = {k for k in pool if not (SYMBOLS[k].get("unique") and k in owned)}
        count = max(1, self.R["draftOffer"] + self.flag("offer"))
        offer = []
        while len(offer) < min(count, len(allowed)):
            key = pool[self.shop_rng.index(len(pool))]
            if key in allowed and key not in offer:
                offer.append(key)
        return offer

    def redraw(self):
        require(self.phase == "draft" and self.redraws < self.flag("redraw"))
        self.redraws += 1
        self.offer = self._offer()

    def pick(self, key):
        require(self.phase == "draft" and (key is None or key in self.offer))
        if key:
            n = SYMBOLS[key].get("pack", 1)
            if n > 1:
                n += self.flag("pack")
            if self.flag("copy") and self.shop_rng.index(100) < self.flag("copy"):
                n += 1
            for _ in range(n):
                self._add(key)
        else:
            self.coins += self.flag("skip")
        self.offer, self.phase = [], "ready"

    def _weighted_charms(self, count, exclude):
        pool = [(c["id"], RARITY_WEIGHT[c["rarity"]]) for c in DATA["charms"]
                if c["id"] not in self.charms and c["id"] not in exclude]
        out = []
        while pool and len(out) < count:
            r = self.shop_rng.index(sum(w for _, w in pool))
            for n, (key, w) in enumerate(pool):
                if r < w:
                    out.append(key)
                    pool.pop(n)
                    break
                r -= w
        return out

    def penalty(self, order):
        base = order.penalty + (2 if self.difficulty >= 2 else 0) + max(0, self.tide - self.tides)
        return max(0, base * self.mods().get("penalty", 1) - self.flag("penalty"))

    def bill(self, plan):
        require(self.phase in ("ready", "board"))
        by_id = {f.id: f for f in self.basket}
        used, rewards = [], []
        points = 0
        require(isinstance(plan, dict) and all(type(i) is int and 0 <= i < len(self.orders) for i in plan))
        for i, o in enumerate(self.orders):
            if i not in plan:
                points -= self.penalty(o)
                continue
            ids = plan[i]
            require(isinstance(ids, (tuple, list)) and len(ids) == o.count
                    and all(type(k) is int and k in by_id for k in ids))
            require(self.met(o, [by_id[k] for k in ids]))
            used.extend(ids)
            points += o.points
            if o.kind == "color":
                points += self.flag({"red": "orderRed", "blue": "orderBlue", "gold": "orderGold"}[o.target])
            else:
                points += self.flag("orderSize" if o.kind == "size" else "orderPair")
            if o.reward:
                rewards.append(o.reward)
        require(len(set(used)) == len(used))
        if len(plan) >= 2:
            points += self.flag("expressBonus")
        if plan and len(plan) == len(self.orders):
            points += self.flag("perfectBonus")
        return sim.Bill(used, sum(f.price for f in self.basket if f.id not in used), points, rewards)

    def can_finish(self, plan):
        return (self.phase == "ready" and self.cast >= self.casts_allowed()) or len(plan) >= self.need()

    def finish(self, plan):
        bill = self.bill(plan)
        require(self.can_finish(plan))
        sold = len(self.basket) - len(bill.delivered)
        coins = bill.sales + self.flag("sale") * sold + self.flag("orderCoins") * len(plan)
        points = 0
        if not self.mods().get("noCharms"):
            for name in self.charms:
                for a in CHARMS[name].get("abilities", []):
                    if a.get("on") == "tide":
                        n = len(plan) if a.get("per") == "order" else 1
                        coins += a.get("coins", 0) * n
                        points += a.get("points", 0) * n
        self.coins += coins
        self.bills.append(bill)
        self.basket, self.board, self.original, self.lock = [], [], [], None
        if len(plan) < self.need() or (self.tide >= self.tides and not self.boss):
            self.phase = "lost"
            return
        self.score += bill.net + points + self.flag("tidePoints")
        self.passed += 1
        if self.tide == self.tides:
            self.phase = "won"
            return
        self._open_shop(bill)

    def endless(self):
        require(self.phase == "won")
        self.endless_mode = True
        self._open_shop(self.bills[-1])

    def _open_shop(self, bill):
        for key in [self.R["refund"]] * len(bill.delivered) + bill.rewards:
            self._add(key)
        self.coins = min(self.coins, self.R["maxCarryCoins"] + self.flag("carry"))
        self.upcoming = self._deal(self.tide + 1)
        self.stock = self.R["guaranteed"].copy()
        count = self.R["specialCount"] + self.flag("shopStock")
        for key in self.shop_rng.shuffle(self.R["specials"].copy())[:count]:
            self.stock[key] = self.R["specialStock"]
        choices = [key for key in RODS if key not in self.rods]
        for key in self.shop_rng.shuffle(choices)[:self.R["rodCount"]]:
            self.stock[key] = 1
        self.phase = "shop"
        self._safety()
        self.charm_stock = self._weighted_charms(self.R["charmShop"], [])
        self.charm_offer = self._weighted_charms(self.R["charmOffer"] + self.flag("charmOffer"), self.charm_stock)
        if self.charm_offer:
            self.phase = "charm"

    def _safety(self):
        pool = self.pond.copy()
        if self.tide + 1 >= self.tides:
            pool.append(self.sample(self.boss_at(self.tide + 1)))
        for o in self.upcoming:
            missing = o.count - sum(1 for f in pool if o.matches(f))
            if missing <= 0:
                return
            costs = sorted(self.cost(key) for key, n in self.stock.items()
                           if key not in RODS and o.matches(self.sample(key)) for _ in range(n))
            if len(costs) >= missing and sum(costs[:missing]) <= self.coins:
                return
        o = self.upcoming[0]
        target = next(k for k in [s["id"] for s in DATA["symbols"]]
                      if k in self.R["specials"] + list(self.R["guaranteed"])
                      and SYMBOLS[k]["effect"] == "fish" and o.matches(self.sample(k)))
        for _ in range(o.count - sum(1 for f in pool if o.matches(f))):
            self._add(target)

    def pick_charm(self, key):
        require(self.phase == "charm" and (key is None or key in self.charm_offer))
        if key:
            self.charms.append(key)
        self.charm_offer, self.phase = [], "shop"

    def buy_charm(self, key):
        require(self.phase == "shop" and key in self.charm_stock and self.coins >= self.cost(key))
        self.coins -= self.cost(key)
        self.charms.append(key)
        self.charm_stock.remove(key)

    def buy(self, key, replace=None):
        require(self.phase == "shop" and self.stock.get(key, 0) > 0 and self.coins >= self.cost(key))
        price = self.cost(key)
        if key in RODS:
            if len(self.rods) >= self.R["maxRods"]:
                require(replace in self.rods)
                self.rods[self.rods.index(replace)] = key
            else:
                require(replace is None)
                self.rods.append(key)
        else:
            require(replace is None)
            self._add(key)
        self.coins -= price
        self.stock[key] -= 1

    def release(self, uid):
        fee = 0 if self.flag("releaseFree") else self.release_cost
        require(self.phase == "shop" and self.coins >= fee and any(f.id == uid for f in self.pond))
        self.pond = [f for f in self.pond if f.id != uid]
        self.coins -= fee

    def exchange(self, uid):
        require(self.phase == "shop" and self.tide + 1 == self.tides and not self.exchanged)
        i = next((n for n, f in enumerate(self.pond) if f.id == uid and f.effect in ("add", "multiply", "tool")),
                 None)
        require(i is not None)
        self.pond[i] = self.sample(self.R["exchange"])._replace(id=uid)
        self.exchanged = True

    def close(self):
        require(self.phase == "shop")
        self.tide += 1
        self.cast, self.used, self.redraws, self.phase = 0, False, 0, "ready"
        self.orders, self.upcoming = self.upcoming, []
        self.stock, self.charm_stock = {}, []
        if self.tide >= self.tides:
            self.boss = False
            self._add(self.boss_id)
        mods = self.mods() if self.tide >= self.tides else {}
        for key, extra in ((self.R["junk"], mods.get("junk", 0)), (self.R["drain"], mods.get("drain", 0)),
                           (self.R["bird"], mods.get("birds", 0))):
            for _ in range(extra):
                self._add(key)


@lru_cache(maxsize=None)
def spot_class(spot):
    loc = SPOTS[spot]
    R = {k: v for k, v in DATA.items() if k not in ("locations", "symbols", "charms", "rods", "bossMods")}
    R.update({k: v for k, v in loc.items() if k not in ("name", "id")})
    return type(f"Spot{spot}", (Game4,), dict(
        R=R, SYMBOLS=SYMBOLS, RODS=RODS, CATALOG=[Order(**o) for o in loc["orders"]], rod_keys=frozenset(RODS),
        release_cost=R["releaseCost"], spot=spot))


# -- bots ----------------------------------------------------------------------------------------
def line_value(g, i):
    c = g.preview(i)
    wanted = [o for o in g.orders if sum(o.matches(f) for f in g.basket) < o.count]
    useful = sum(any(o.matches(f) for o in wanted) for f in c.fish)
    future = 0
    for x in g.lines[i]:
        s = g.rule(g.board[x])
        future += sum(3 if SYMBOLS[k]["effect"] == "fish" else -3 for k in s.get("fry", []))
        if s.get("spawn") and any(f.id == g.board[x].id for f in c.fish):
            future += 3 * s["spawn"][1]
    future += sum(3 * p if SYMBOLS[k]["effect"] == "fish" else 0 for k, p in c.spawns)
    boss = 100 if any(f.effect == "boss" for f in c.fish) else 0
    return boss + sum(f.price for f in c.fish) + c.bonus + 1.5 * c.points + 6 * useful + future


def best_line(g):
    return max(g.lines_allowed(), key=lambda i: (line_value(g, i), -i))


def bot_reroll(g, pending):
    """bots._reroll, skipping empty water cells."""
    if g.used or "reroll" not in g.rods or g.mods().get("noRods"):
        return
    missing_boss = g.tide >= g.tides and not g.boss and not any(f.effect == "boss" for f in g.board)
    bad = ("bird", "junk", "drain")
    if not missing_boss and not any(f.effect in bad for f in g.board):
        return
    if not any(f.size > 0 for f in g.outside()):
        return
    g.reroll(min((i for i in range(9) if g.board[i].id), key=lambda i: (
        g.board[i].effect == "boss", sum(o.matches(g.board[i]) for o, _ in pending),
        g.board[i].effect not in bad, g.board[i].price)))


def challenge(n, cls=None):
    c = DATA["challenges"][n]
    g = (cls or spot_class(c["spot"]))(c["seed"], c["level"], run_mods=c["mods"])
    if c["mods"].get("noRods"):
        g.R["rodCount"] = 0
    if c["mods"].get("noCharms"):
        g.R["charmShop"] = g.R["charmOffer"] = 0
    return g


def play(spot, seed, gain, charm_gain, skip_at=2.0, difficulty=0, charms=(), game=None):
    g = game or spot_class(spot)(seed, difficulty)
    g.charms.extend(charms)
    picked = 0
    while g.phase == "ready":
        for _ in range(g.casts_allowed()):
            pending = [(o, o.count - (0 if o.kind == "pair" else sum(o.matches(f) for f in g.basket)))
                       for o in g.orders if not g.met(o, g.basket)]
            secured = len(pending) < len(g.orders)
            g.draw()
            if secured:
                pending = bots._multi_targets(g)
            bot_reroll(g, pending)
            catches = {i: g.preview(i) for i in g.lines_allowed()}
            g.collect(max(catches, key=lambda i: (bots._line_rank(catches[i], pending, secured, bots.MULTI),
                                                  catches[i].points)))
            if g.phase == "draft":
                best = max(g.offer, key=lambda k: gain.get(k, 0))
                take = gain.get(best, 0) > skip_at
                g.pick(best if take else None)
                picked += take
        g.finish(bots._plan(g, bots.MULTI))
        if g.phase == "charm":
            g.pick_charm(max(g.charm_offer, key=lambda k: charm_gain.get(k, 0)))
        if g.phase == "shop":
            bots._stock_one(g, bots.SAFE)
            while True:
                offers = [k for k, n in g.stock.items() if n and k not in RODS
                          and gain.get(k, 0) > 2 and g.cost(k) <= g.coins]
                if not offers:
                    break
                g.buy(max(offers, key=lambda k: gain[k] / g.cost(k)))
            charms = [k for k in g.charm_stock if g.cost(k) <= g.coins and charm_gain.get(k, 0) > 0.5]
            if charms:
                g.buy_charm(max(charms, key=lambda k: charm_gain[k]))
            g.close()
    return g, picked


# -- influence: how often a piece or charm changes which line is best ------------------------------
def plain(g, f):
    """The same piece without its special effect: a plain fish, or an empty cell for anything else."""
    s = SYMBOLS.get(f.kind, {})
    if f.effect not in ("fish", "boss"):
        return GRASS
    return f._replace(kind="plain", color="red" if f.color == "wild" else f.color,
                      price=(s["dice"] + 1) // 2 if "dice" in s else f.price)


def spots_of(key):
    """Spots whose draft pool, start pond or charm species use the key."""
    out = [n for n, loc in enumerate(SPOTS) if key in loc["draftPool"] or key in loc["start"]]
    return out or [0, 1, 2, 3]


def measure_piece(key, games=40):
    """(gain per appearance, share of appearances where the best line changes)."""
    total = seen = changed = 0
    spot = spots_of(key)[0]
    for seed in range(games):
        g = spot_class(spot)(seed)
        for _ in range(2 * SYMBOLS[key].get("pack", 1)):
            g._add(key)
        for _ in range(g.casts_allowed()):
            g.draw()
            cells = [c for c, f in enumerate(g.board) if f.kind == key]
            best = best_line(g)
            if cells:
                value, saved, grown = line_value(g, best), g.board.copy(), dict(g.grown)
                for c in cells:
                    g.board[c] = plain(g, g.board[c])
                other = best_line(g)
                total += value - line_value(g, other)
                changed += other != best
                g.board, g.grown, seen = saved, grown, seen + 1
            g.collect(best)
            if g.phase == "draft":
                g.pick(None)
    return (key, total / seen if seen else 0, changed / seen if seen else 0, seen)


def charm_species(key):
    c = CHARMS[key]
    out = []
    for a in c.get("abilities", []):
        for cond in a.get("cond", []):
            if cond.startswith("has:"):
                out.append(cond[4:])
        to = a.get("to")
        if to and to[0] == "kind":
            out.append(to[1])
    return sorted(set(out))


def measure_charm(key, games=30):
    """Extra best-line value and how often the charm changes the choice, on boards that hold its species."""
    species = charm_species(key)
    spot = spots_of(species[0])[0] if species else hash_spot(key)
    total = seen = changed = 0
    for seed in range(games):
        g = spot_class(spot)(seed)
        for s in species:
            for _ in range(3):
                g._add(s)
        blob = json.dumps(CHARMS[key])
        if "junk" in blob or "noDrain" in blob:
            for extra in (g.R["junk"], g.R["drain"]):
                g._add(extra)
        if "bird" in blob or "predator" in blob or "noBirds" in blob:
            for extra in (g.R["bird"], "gar"):
                g._add(extra)
        for _ in range(g.casts_allowed()):
            g.draw()
            best = best_line(g)
            value = line_value(g, best)
            g.charms.append(key)
            other = best_line(g)
            gain = line_value(g, other) - value
            g.charms.pop()
            total, seen, changed = total + gain, seen + 1, changed + (other != best)
            g.collect(best)
            if g.phase == "draft":
                g.pick(g.offer[0] if seed % 2 else None)
    return (key, total / seen if seen else 0, changed / seen if seen else 0, seen)


def hash_spot(key):
    return sum(map(ord, key)) % 4


def influence(processes=8):
    pieces = sorted({k for loc in SPOTS for k in loc["draftPool"]})
    with Pool(processes) as pool:
        p = pool.map(measure_piece, pieces, chunksize=2)
        c = pool.map(measure_charm, list(CHARMS), chunksize=4)
    return p, c


def cached_gains(refresh=False):
    cache = sim.ROOT / "gains4.json"
    if cache.exists() and not refresh:
        d = json.loads(cache.read_text(encoding="utf-8"))
        return d["pieces"], d["charms"], d["changes"]
    p, c = influence()
    gain = {k: v for k, v, _, _ in p}
    charm = {k: v for k, v, _, _ in c}
    for k, c_ in CHARMS.items():
        if "flags" in c_:
            charm[k] = 2.0
    changes = {k: round(ch, 3) for k, _, ch, _ in p + c}
    for loc in SPOTS:
        for k in loc["specials"]:
            gain.setdefault(k, 2.5)
    cache.write_text(json.dumps(dict(pieces=gain, charms=charm, changes=changes)), encoding="utf-8")
    return gain, charm, changes


def outcome(args):
    spot, seed, gain, charm_gain, key = args
    g, _ = play(spot, seed, gain, charm_gain, charms=(key,) if key else ())
    coins = g.coins + sum(b.sales for b in g.bills)
    return g.passed + (g.phase == "won"), g.score, coins


def meta(keys, games=160, processes=8):
    """Average change in (tides passed, score, coins) from owning a charm for the whole run."""
    gain, charm_gain, _ = cached_gains()
    with Pool(processes) as pool:
        base = {s: pool.map(outcome, [(s, n, gain, charm_gain, None) for n in range(games)], chunksize=8)
                for s in range(4)}
        for key in keys:
            spot = hash_spot(key)
            rows = pool.map(outcome, [(spot, n, gain, charm_gain, key) for n in range(games)], chunksize=8)
            d = [sum(r[i] - b[i] for r, b in zip(rows, base[spot])) / games for i in range(3)]
            print(f"{key:14} tides {d[0]:+.3f}  score {d[1]:+.1f}  coins {d[2]:+.1f}", flush=True)


def run_one(args):
    spot, seed, gain, charm_gain, skip_at, difficulty = args
    g, picked = play(spot, seed, gain, charm_gain, skip_at, difficulty)
    return g.phase == "won", g.score, picked, len(g.charms), g.tide


def report(games=300, difficulty=0, processes=8):
    gain, charm_gain, _ = cached_gains()
    print(f"v4 builder bot, {games} seeds, difficulty {difficulty}")
    print("| spot | bot | won | median score (won) | picks | charms |")
    print("|---|---|---:|---:|---:|---:|")
    with Pool(processes) as pool:
        for spot, loc in enumerate(SPOTS):
            for label, skip_at in (("picky", 2.0), ("greedy", float("-inf"))):
                rows = pool.map(run_one, [(spot, s, gain, charm_gain, skip_at, difficulty) for s in range(games)],
                                chunksize=8)
                won = [r for r in rows if r[0]]
                print(f"| {loc['id']} | {label} | {len(won) / games:.1%} | {median(r[1] for r in won) if won else 0}"
                      f" | {sum(r[2] for r in rows) / games:.1f} | {sum(r[3] for r in rows) / games:.1f} |")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--games", type=int, default=300)
    ap.add_argument("--difficulty", type=int, default=0)
    ap.add_argument("--influence", action="store_true")
    a = ap.parse_args()
    if a.influence:
        cached_gains(refresh=True)
        _, _, changes = cached_gains()
        low = sorted((v, k) for k, v in changes.items() if v < 0.03)
        print(f"{len(changes)} measured, {len(low)} below 3%")
        for v, k in low:
            print(f"  {k} {v:.1%}")
    else:
        report(a.games, a.difficulty)
