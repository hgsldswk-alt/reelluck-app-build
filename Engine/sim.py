"""ReelLuck v1.1. Python 3.10+, standard library only."""
from __future__ import annotations

import argparse
from collections import Counter
from itertools import combinations
import json
from math import comb, prod
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent
RULES_PATH = ROOT / "Sources/ReelLuckEngine/Rules.json"
R = json.loads(RULES_PATH.read_text(encoding="utf-8"))
SYMBOLS = {s["id"]: s for s in R["symbols"]}
RODS = {s["id"]: s for s in R["rods"]}
MASK = (1 << 64) - 1
ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


def require(condition):
    if not condition:
        raise ValueError("Invalid game action or challenge code")


def checksum(payload):
    crc = 0
    for shift in range(24, -1, -1):
        feedback = (crc >> 4) ^ ((payload >> shift) & 1)
        crc = ((crc << 1) & 31) ^ (5 if feedback else 0)
    return crc


def encode(seed, version=R["version"], location=R["location"]):
    require(all(type(v) is int for v in (seed, version, location)))
    require(0 <= seed < 65536 and 0 <= version < 16 and 0 <= location < 32)
    payload = (version << 21) | (location << 16) | seed
    bits = (payload << 5) | checksum(payload)
    return "".join(ALPHABET[(bits >> i) & 31] for i in range(25, -1, -5))


def decode(text):
    require(len(text) == 6)
    bits = 0
    for ch in text:
        bits = (bits << 5) | ALPHABET.index(ch)
    p = bits >> 5
    require(checksum(p) == (bits & 31))
    return p >> 21, (p >> 16) & 31, p & 65535


class SplitMix64:
    def __init__(self, seed):
        self.state = seed

    def next(self):
        self.state = x = (self.state + 0x9E3779B97F4A7C15) & MASK
        x = ((x ^ (x >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        x = ((x ^ (x >> 27)) * 0x94D049BB133111EB) & MASK
        return x ^ (x >> 31)

    def index(self, count):
        require(count > 0)
        threshold = (1 << 64) % count
        while (x := self.next()) < threshold:
            pass
        return x % count

    def shuffle(self, pool):
        for i in range(len(pool) - 1, 0, -1):
            j = self.index(i + 1)
            pool[i], pool[j] = pool[j], pool[i]
        return pool


class Fish(NamedTuple):
    id: int
    kind: str
    size: int
    color: str
    price: int
    effect: str
    net: int = 0
    power: int = 0


GRASS = Fish(0, "", 0, "", 0, "grass")


class Order(NamedTuple):
    id: str
    kind: str
    target: str
    count: int
    points: int
    penalty: int
    reward: str

    def matches(self, f):
        if not f.size:
            return False
        if self.kind == "size":
            return f.size >= int(self.target)
        if self.kind == "color" and f.color == "wild":  # v3 rainbow carp; v2 has no wild pieces
            return True
        return (f.kind if self.kind == "pair" else f.color) == self.target


class Catch(NamedTuple):
    fish: list[Fish]
    bonus: int
    eaten: list[Fish]
    birds: list[int]


class Bill(NamedTuple):
    delivered: list[int]
    sales: int
    net: int
    rewards: list[str]


CATALOG = [Order(**o) for o in R["orders"]]


class Game:
    lines = ((0,1,2), (3,4,5), (6,7,8), (0,3,6), (1,4,7), (2,5,8), (0,4,8), (2,4,6))
    R, SYMBOLS, RODS, CATALOG = R, SYMBOLS, RODS, CATALOG  # sim3 swaps in the v3 rules
    rod_keys = frozenset(RODS)
    release_cost = R["releaseCost"]

    def __init__(self, seed):
        if isinstance(seed, str):
            version, location, seed = decode(seed)
            require((version, location) == (self.R["version"], self.R["location"]))
        self.code = encode(seed, self.R["version"], self.R["location"])
        root = SplitMix64(seed)
        self.draw_rng, self.order_rng, self.shop_rng = [SplitMix64(root.next()) for _ in range(3)]
        self.tide = 1
        self.phase = "ready"
        self.cast = self.passed = self.score = self.serial = 0
        self.coins = self.R["initialCoins"]
        self.used = self.boss = self.exchanged = False
        self.lock = None
        self.pond, self.basket, self.board, self.original = [], [], [], []
        self.history, self.bills = [], []
        self.rods = [self.R["initialRod"]]
        self.stock, self.upcoming = {}, []
        for key in self.R["start"]:
            self._add(key)
        self.orders = self._deal(1)

    def _deal(self, tide):
        return self.order_rng.shuffle(self.CATALOG.copy())[:self.R["orderCounts"][tide - 1]]

    @classmethod
    def sample(cls, key):
        s = cls.SYMBOLS[key]
        return Fish(0, key, s.get("size", 0), s.get("color", ""), s.get("price", 0),
                    s["effect"], power=s.get("power", 0))

    def _add(self, key):
        self.serial += 1
        self.pond.append(self.sample(key)._replace(id=self.serial))

    def odds(self, key):
        require(self.phase == "ready" and self.cast < self.R["casts"] and key in self.SYMBOLS)
        fixed = self._locked()
        slots = 9 - int(fixed is not None)
        n = max(slots, len(self.pond) - int(fixed is not None))
        hits = sum(f.kind == key and (fixed is None or f.id != fixed.id) for f in self.pond)
        chance = 1 - comb(n - hits, slots) / comb(n, slots)
        cells = [hits / n] * 9
        if fixed:
            cells[self.lock] = float(fixed.kind == key)
            if fixed.kind == key:
                chance = 1.0
        return chance, cells

    def _locked(self):
        """The held piece, as it is in the pond now (v3 pieces can ripen while held)."""
        if self.lock is None:
            return None
        uid = self.board[self.lock].id
        return next((f for f in self.pond if f.id == uid), self.board[self.lock])

    def draw(self):
        require(self.phase == "ready" and self.cast < self.R["casts"])
        fixed = self._locked()
        pool = [f for f in self.pond if fixed is None or f.id != fixed.id]
        slots = 9 - int(fixed is not None)
        pool += [GRASS] * max(0, slots - len(pool))
        self.board = self.draw_rng.shuffle(pool)[:slots]
        if fixed:
            self.board.insert(self.lock, fixed)
        self.lock = None
        self.cast += 1
        self.phase = "board"
        self.original = self.board.copy()

    def outside(self):
        ids = {f.id for f in self.board}
        return [f for f in self.pond if f.id not in ids]

    def _skill(self, rod, cell, phase="board"):
        require(self.phase == phase and rod in self.rods and not self.used
                and 0 <= cell < len(self.board))

    def reroll(self, cell):
        self._skill("reroll", cell)
        pool = self.outside()
        require(pool and self.board[cell].id)
        self.board[cell] = pool[self.draw_rng.index(len(pool))]
        self.used = True

    def grow(self, cell):
        self._skill("grow", cell)
        f = self.board[cell]
        require(0 < f.size < self.R["maxSize"])
        self.board[cell] = f._replace(size=min(self.R["maxSize"], f.size + self.RODS["grow"]["power"]))
        self.used = True

    def hold_candidates(self):
        if self.phase != "ready" or not 0 < self.cast < self.R["casts"] or self.used or "hold" not in self.rods:
            return []
        ids = {f.id for f in self.pond}
        return [i for i, f in enumerate(self.board) if f.id in ids]

    def hold(self, cell):
        require(cell in self.hold_candidates())
        self.lock = cell
        self.used = True

    def preview(self, i, second=None, extra=None):
        require(self.phase == "board" and 0 <= i < 8)
        line = self.lines[i]
        parts = [self.board[j] for j in line]
        add = sum(f.power for f in parts if f.effect == "add")
        mult = prod(f.power for f in parts if f.effect == "multiply")
        growth = sum(f.power for f in parts if f.effect == "grow")
        fish = [Fish(f.id, f.kind, min(self.R["maxSize"], f.size + growth), f.color,
                     (f.price + add) * mult, f.effect, self.cast) for f in parts if f.size]
        eaten, birds, bonus = [], [], 0
        for b in parts:
            if b.effect == "bird" and fish:
                eaten.append(fish.pop(0))
                birds.append(b.id)
                bonus += b.power
        if second is not None or extra is not None:
            require(second is not None and extra is not None and 0 <= second < 8)
            self._skill("double", extra)
            require(extra in self.lines[second] and extra not in line and self.board[extra].size)
            fish.append(self.board[extra]._replace(net=self.cast))
        return Catch(fish, bonus, eaten, birds)

    def collect(self, i, second=None, extra=None):
        c = self.preview(i, second, extra)
        removed = {f.id for f in c.fish + c.eaten}
        self.pond = [f for f in self.pond if f.id not in removed]
        self.basket.extend(c.fish)
        self.boss |= any(f.effect == "boss" for f in c.fish)
        self.coins += c.bonus
        self.used |= second is not None
        self.history.append((self.tide, self.cast, self.original, self.board, i, second, extra, c))
        self.phase = "ready"
        return c

    @staticmethod
    def met(order, fish):
        if order.kind == "pair":
            counts = Counter(f.net for f in fish if order.matches(f))
            return any(n >= order.count for n in counts.values())
        return sum(1 for f in fish if order.matches(f)) >= order.count

    def options(self, fish=None):
        fish = self.basket if fish is None else fish
        plans = [({}, frozenset())]
        for i, o in enumerate(self.orders):
            groups = [tuple(f.id for f in group)
                      for group in combinations([f for f in fish if o.matches(f)], o.count)
                      if o.kind != "pair" or len({f.net for f in group}) == 1]
            plans += [(p | {i: ids}, used.union(ids)) for p, used in plans
                      for ids in groups if used.isdisjoint(ids)]
        return [p for p, _ in plans]

    def bill(self, plan):
        require(self.phase in ("ready", "board"))
        by_id = {f.id: f for f in self.basket}
        used, rewards = [], []
        points = 0
        require(isinstance(plan, dict) and all(type(i) is int and 0 <= i < len(self.orders) for i in plan))
        for i, o in enumerate(self.orders):
            if i not in plan:
                points -= o.penalty
                continue
            ids = plan[i]
            require(isinstance(ids, (tuple, list)) and len(ids) == o.count
                    and all(type(k) is int and k in by_id for k in ids))
            require(self.met(o, [by_id[k] for k in ids]))
            used.extend(ids)
            points += o.points
            if o.reward:
                rewards.append(o.reward)
        require(len(set(used)) == len(used))
        return Bill(used, sum(f.price for f in self.basket if f.id not in used), points, rewards)

    def finish(self, plan):
        bill = self.bill(plan)
        require((self.phase == "ready" and self.cast == self.R["casts"]) or bill.delivered)
        self.coins += bill.sales
        self.bills.append(bill)
        self.basket, self.board, self.original, self.lock = [], [], [], None
        last = self.tide == len(self.R["orderCounts"])
        if not bill.delivered or (last and not self.boss):
            self.phase = "lost"
            return
        self.score += bill.net
        self.passed += 1
        if last:
            self.phase = "won"
            return
        for key in [self.R["refund"]] * len(bill.delivered) + bill.rewards:
            self._add(key)
        self.phase = "shop"
        self.coins = min(self.coins, self.R["maxCarryCoins"])
        self.upcoming = self._deal(self.tide + 1)
        self.stock = self.R["guaranteed"].copy()
        for key in self.shop_rng.shuffle(self.R["specials"].copy())[:self.R["specialCount"]]:
            self.stock[key] = self.R["specialStock"]
        choices = [key for key in self.RODS if key not in self.rods]
        for key in self.shop_rng.shuffle(choices)[:self.R["rodCount"]]:
            self.stock[key] = 1
        self._safety()

    @classmethod
    def cost(cls, key):
        return (cls.RODS[key] if key in cls.RODS else cls.SYMBOLS[key])["cost"]

    def _safety(self):
        # 先按库存和购买力验算，确实无路才赠送第一单的缺口。
        pool = self.pond.copy()
        if self.tide + 1 == len(self.R["orderCounts"]):
            pool.append(self.sample(self.R["boss"]))
        for o in self.upcoming:
            missing = o.count - sum(1 for f in pool if o.matches(f))
            if missing <= 0:
                return
            costs = sorted(self.cost(key) for key, n in self.stock.items()
                           if key not in self.RODS and o.matches(self.sample(key)) for _ in range(n))
            if len(costs) >= missing and sum(costs[:missing]) <= self.coins:
                return
        o = self.upcoming[0]
        target = next(k for k, s in self.SYMBOLS.items() if s["effect"] == "fish" and o.matches(self.sample(k)))
        for _ in range(o.count - sum(1 for f in pool if o.matches(f))):
            self._add(target)

    def buy(self, key, replace=None):
        require(self.phase == "shop" and self.stock.get(key, 0) > 0 and self.coins >= self.cost(key))
        if key in self.RODS:
            if len(self.rods) >= self.R["maxRods"]:
                require(replace in self.rods)
                self.rods[self.rods.index(replace)] = key
            else:
                require(replace is None)
                self.rods.append(key)
        else:
            require(replace is None)
            self._add(key)
        self.coins -= self.cost(key)
        self.stock[key] -= 1

    def release(self, uid):
        require(self.phase == "shop" and self.coins >= self.release_cost and any(f.id == uid for f in self.pond))
        self.pond = [f for f in self.pond if f.id != uid]
        self.coins -= self.release_cost

    def exchange(self, uid):
        require(self.phase == "shop" and self.tide + 1 == len(self.R["orderCounts"]) and not self.exchanged)
        for i, f in enumerate(self.pond):
            if f.id == uid and f.effect in ("add", "multiply"):
                self.pond[i] = self.sample(self.R["exchange"])._replace(id=uid)
                self.exchanged = True
                return
        raise ValueError("No exchange target")

    def close(self):
        require(self.phase == "shop")
        self.tide += 1
        self.cast, self.used, self.phase = 0, False, "ready"
        self.orders, self.upcoming, self.stock = self.upcoming, [], {}
        if self.tide == len(self.R["orderCounts"]):
            self._add(self.R["boss"])


if __name__ == "__main__":
    import sys
    sys.path.insert(0, str(ROOT))
    from bots import report

    parser = argparse.ArgumentParser()
    parser.add_argument("--games", type=int, default=2000)
    parser.add_argument("--out", type=Path, default=ROOT / "sim_report.md")
    args = parser.parse_args()
    if not 1 <= args.games <= 65536:
        parser.error("games must be in 1...65536")
    result = report(Game, args.games)
    args.out.write_text(result, encoding="utf-8")
    print(args.out)
