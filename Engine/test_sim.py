"""Regression fixtures for the lake simulator. Run with python -B -m unittest test_sim."""

from copy import deepcopy
import hashlib
from itertools import product
import json
import unittest

from sim import CATALOG, GRASS, R, ROOT, RULES_PATH, Game, SplitMix64, decode, encode
from make_fixture import step


ORDERS = {o.id: o for o in CATALOG}


def board(*keys, cast=1, tide=1):
    """按格序摆盘。None 是草，实例编号为格号加一。"""
    g = Game(0)
    g.tide, g.cast, g.phase = tide, cast, "board"
    g.board = [g.sample(k)._replace(id=i + 1) if k else GRASS
               for i, k in enumerate(keys)] + [GRASS] * (9 - len(keys))
    g.pond = [f for f in g.board if f.id]
    g.original = g.board.copy()
    return g


def snapshot(g):
    return deepcopy({k: v.state if isinstance(v, SplitMix64) else v for k, v in vars(g).items()})


class Reproducibility(unittest.TestCase):
    def test_frozen_version_two(self):
        data = RULES_PATH.read_text(encoding="utf-8").strip().encode()
        self.assertEqual(hashlib.sha256(data).hexdigest(),
                         "a92f41cf608fc60b635d00c7d881409bb05312fef2b97d6ed3bb4cd359ecb534",
                         "规则改变时请另起版本并复核跨语言样本")

    def test_opening_stock_covers_each_order_individually(self):
        g = Game(0)
        self.assertEqual(len(g.pond), 15)
        for order in CATALOG:
            self.assertTrue(g.met(order, g.pond), order.id)

    def test_every_seed_round_trip(self):
        for seed in range(65536):
            self.assertEqual(decode(encode(seed)), (2, 0, seed))

    def test_swift_trace_fixture(self):
        trace = json.loads((ROOT / "Tests/ReelLuckEngineTests/Trace.json").read_text(encoding="utf-8"))
        g = Game(trace["code"])
        for row in trace["steps"]:
            self.assertEqual(step(g, row["action"]), row)
        self.assertEqual((g.phase, g.passed, g.score, g.coins), ("won", 5, 57, 10))

    def test_code_boundaries_and_rejection(self):
        for seed, code in [(0, "40000B"), (65535, "41ZZZ0")]:
            self.assertEqual(encode(seed), code)
            self.assertEqual(decode(code), (2, 0, seed))
            self.assertEqual(Game(code).code, code)
        for invalid in ("2O000Q", "20000R", "20000", encode(0, 1), encode(0, 2, 1)):
            with self.assertRaises(ValueError):
                Game(invalid)
        for seed in (-1, 65536):
            with self.assertRaises(ValueError):
                encode(seed)

    def test_same_code_every_cast_including_reroll_and_shop(self):
        a, b = Game(0), Game("40000B")
        for i in range(R["casts"]):
            a.draw()
            b.draw()
            if i == 0:
                self.assertEqual([f.id for f in a.board], [2, 11, 15, 5, 13, 6, 9, 12, 14])
                before = snapshot(a)
                for line in range(8):
                    a.preview(line)
                self.assertEqual(snapshot(a), before)
                a.reroll(0)
                b.reroll(0)
                self.assertEqual(a.board[0].id, 1)
            self.assertEqual(a.collect(i), b.collect(i))
            self.assertEqual(snapshot(a), snapshot(b))
        for g in (a, b):
            g.finish({1: (11, 10)})
            self.assertEqual(g.phase, "shop")
            g.buy("perch")
            g.close()
            self.assertFalse(g.used)
            g.draw()
            g.collect(7)
        self.assertEqual(snapshot(a), snapshot(b))

    def test_streams_do_not_advance_each_other(self):
        a, b = Game(42), Game(42)
        a.draw_rng.next()
        self.assertEqual(a.order_rng.next(), b.order_rng.next())
        self.assertEqual(a.shop_rng.next(), b.shop_rng.next())


class Settlement(unittest.TestCase):
    def test_one_fish_one_use_and_editable_allocation(self):
        g = board("koi", "minnow", "minnow", "carp", "perch")
        g.orders = [ORDERS["red"], ORDERS["big"]]
        g.basket = [f._replace(net=1 if f.id < 4 else 2) for f in g.pond]
        g.pond, g.board, g.cast, g.phase = [], [], 2, "ready"
        before = snapshot(g)
        for plan in ({0: (1, 2, 3), 1: (1,)}, {0: (2, 2, 3)}, {1: (99,)}, {0.5: []}, {1: (True,)}):
            with self.assertRaises(ValueError):
                g.finish(plan)
        self.assertEqual(g.bill({1: (1,)}).sales, sum(f.price for f in g.basket if f.id != 1))
        plan = {0: (2, 3, 4), 1: (1,)}
        self.assertIn(plan, g.options())
        self.assertEqual(snapshot(g), before)
        g.finish(plan)
        self.assertEqual(g.bills[-1].sales, g.sample("perch").price)
        self.assertFalse(g.basket)
        self.assertEqual(g.phase, "shop")
        with self.assertRaises(ValueError):
            g.finish(plan)

    def test_pair_requires_one_net_and_pays_seedlings(self):
        g = board("minnow", "minnow")
        g.orders = [ORDERS["twinsRed"]]
        g.collect(0)
        g.basket[1] = g.basket[1]._replace(net=2)
        with self.assertRaises(ValueError):
            g.bill({0: (1, 2)})
        self.assertEqual(g.options(), [{}])
        g.basket[1] = g.basket[1]._replace(net=1)
        g.finish({0: (1, 2)})
        self.assertEqual([f.kind for f in g.pond[:3]], [R["refund"]] * 2 + ["carp"])
        self.assertTrue(all(f.id > 2 for f in g.pond))

    def test_bird_priority_and_line_scope(self):
        g = board("heron", "minnow", "heron", "rain", "worm")
        coins = g.coins
        c = g.collect(0)
        self.assertEqual((c.birds, [f.id for f in c.eaten]), ([1], [2]))
        self.assertEqual(c.eaten[0].price, g.sample("minnow").price)
        self.assertEqual(g.coins - coins, g.sample("heron").power)
        self.assertEqual(g.bill({}).sales, 0)
        self.assertEqual([f.id for f in g.pond], [1, 3, 4, 5])
        g = board("koi", "heron", "minnow")
        c = g.collect(0)
        self.assertEqual(([f.id for f in c.eaten], [f.id for f in c.fish]), ([1], [3]))

    def test_add_before_multiply_only_changes_price(self):
        g = board("rain", "carp", "worm", "heron", "reed")
        rain, carp, worm = g.board[:3]
        c = g.collect(0)
        self.assertEqual(c.fish, [carp._replace(price=(carp.price + worm.power) * rain.power, net=1)])

    def test_last_cast_before_order_and_shop(self):
        g = board("pike", "minnow", cast=5)
        big, red = ORDERS["big"], ORDERS["red"]
        g.orders = [big, red]
        with self.assertRaises(ValueError):
            g.finish({})
        g.collect(0)
        g.finish({0: (1,)})
        self.assertEqual((g.phase, g.passed, g.score), ("shop", 1, big.points - red.penalty))
        self.assertEqual(g.coins, R["initialCoins"] + g.sample("minnow").price)
        self.assertTrue(g.stock and g.upcoming)
        predicted = g.upcoming.copy()
        g.close()
        self.assertEqual(g.orders, predicted)

    def test_boss_truth_table_and_failed_tide_exclusion(self):
        for caught, order in product((False, True), repeat=2):
            with self.subTest(caught=caught, order=order):
                g = board("pike", "king" if caught else None, cast=5, tide=5)
                g.orders = [ORDERS["big"]]
                g.passed, g.score = 4, 37
                g.collect(0)
                g.finish({0: (1,)} if order else {})
                won = caught and order
                self.assertEqual(g.phase, "won" if won else "lost")
                self.assertEqual((g.passed, g.score), (5, 37 + g.orders[0].points) if won else (4, 37))
                self.assertFalse(g.stock or g.upcoming)
        g = board("heron", "king", "pike", cast=5, tide=5)
        g.orders = [ORDERS["big"]]
        g.collect(0)
        g.finish({0: (3,)})
        self.assertEqual(g.phase, "lost")


class RodsAndShop(unittest.TestCase):
    def test_reroll_outside_counts(self):
        for n in (8, 9, 10, 11):
            g = Game(1)
            g.pond = g.pond[:n]
            g.draw()
            pool = g.outside()
            self.assertEqual(len(pool), max(n - 9, 0))
            if not pool:
                before = snapshot(g)
                with self.assertRaises(ValueError):
                    g.reroll(0)
                self.assertEqual(snapshot(g), before)
                continue
            old = g.board[0]
            g.reroll(0)
            self.assertIn(g.board[0], pool)
            self.assertIn(old, g.outside())
            self.assertEqual(len({f.id for f in g.board}), 9)

    def test_hold_rejects_caught_eaten_grass_and_final_cast(self):
        for cast, keys in ((1, ["minnow"]), (1, ["heron", "minnow"]), (5, ["boot"])):
            g = board(*keys, cast=cast)
            g.rods.append("hold")
            g.collect(0)
            for cell in (len(keys) - 1, 8):
                with self.assertRaises(ValueError):
                    g.hold(cell)
            self.assertFalse(g.used)

    def test_hold_probabilities_and_uniqueness(self):
        for cell, probability in [(0, 1.0), (1, 8 / 9)]:
            g = board("koi", *(["boot"] * 8))
            g._add("boot")
            g.rods.append("hold")
            g.collect(2)
            self.assertAlmostEqual(g.odds("koi")[0], 9 / 10)
            fixed = g.board[cell]
            g.hold(cell)
            chance, cells = g.odds("koi")
            self.assertAlmostEqual(chance, probability)
            self.assertEqual(cells[cell], float(cell == 0))
            g.draw()
            self.assertEqual(g.board[cell], fixed)
            self.assertEqual(len({f.id for f in g.board}), 9)
            with self.assertRaises(ValueError):
                g.reroll(0)

    def test_double_excludes_intersection_and_secondary_effects(self):
        g = board("koi", "worm", None, None, "minnow", "rain")
        g.rods.append("double")
        with self.assertRaises(ValueError):
            g.collect(0, 3, 0)
        self.assertFalse(g.used)
        c = g.preview(0, 1, 4)
        self.assertFalse(g.used)
        self.assertEqual(g.collect(0, 1, 4), c)
        self.assertEqual([f.id for f in c.fish], [1, 5])
        self.assertEqual(c.fish[1].price, g.sample("minnow").price)
        self.assertTrue(g.used)
        g = board("koi", None, None, "minnow")
        g.rods.append("double")
        c = g.collect(0, 3, 3)
        self.assertEqual([f.id for f in c.fish], [1, 4])
        self.assertFalse(g.pond)

    def test_grow_caps_and_shared_charge(self):
        g = board("pike", "carp", "minnow", "koi")
        g.rods.extend(["double", "grow"])
        with self.assertRaises(ValueError):
            g.grow(0)
        g.grow(1)
        with self.assertRaises(ValueError):
            g.collect(0, 1, 3)
        c = g.collect(0)
        self.assertEqual(c.fish[1].size, R["maxSize"])
        self.assertEqual(c.fish[1].price, g.sample("carp").price)

    def test_shop_requires_valid_replacement_and_release_target(self):
        g = Game(0)
        g.phase, g.coins, g.stock = "shop", 20, {"grow": 1}
        g.rods = ["reroll", "hold", "double"]
        before = snapshot(g)
        with self.assertRaises(ValueError):
            g.buy("grow")
        with self.assertRaises(ValueError):
            g.release(999)
        self.assertEqual(snapshot(g), before)
        g.buy("grow", replace="hold")
        self.assertEqual(g.rods, ["reroll", "grow", "double"])
        target = g.pond[0]
        g.release(target.id)
        self.assertNotIn(target, g.pond)
        self.assertEqual(g.coins, 20 - g.cost("grow") - g.release_cost)

    def test_no_money_no_stock_still_has_target(self):
        g = Game(0)
        g.phase, g.coins, g.pond, g.stock = "shop", 0, [], {}
        g.upcoming = [ORDERS["twinsBlue"], ORDERS["gold"]]
        g._safety()
        self.assertEqual([f.kind for f in g.pond], ["perch", "perch"])
        self.assertEqual(g.coins, 0)

    def test_fourth_shop_exchange_once_and_boss_arrival(self):
        g = Game(0)
        g.phase, g.tide = "shop", 4
        targets = [f.id for f in g.pond if f.effect in ("add", "multiply")]
        g.exchange(targets[0])
        with self.assertRaises(ValueError):
            g.exchange(targets[1])
        self.assertEqual(next(f.kind for f in g.pond if f.id == targets[0]), R["exchange"])
        g.close()
        self.assertEqual(sum(f.effect == "boss" for f in g.pond), 1)


if __name__ == "__main__":
    unittest.main()
