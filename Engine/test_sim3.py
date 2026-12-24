"""Rules v3 regression: the recorded games replay exactly. Run with python -B -m unittest test_sim3."""
import json
import unittest

import make_fixture_v3
from sim3 import Game3


class RulesV3(unittest.TestCase):
    def test_traces_reproduce(self):
        data = json.loads(make_fixture_v3.OUT.read_text(encoding="utf-8"))
        for trace in data["traces"]:
            g = Game3(trace["code"])
            for i, row in enumerate(trace["steps"]):
                self.assertEqual(make_fixture_v3.step(g, row["action"]), row, f"{trace['code']} step {i + 1}")

    def test_draft_offer_rules(self):
        for seed in range(200):
            g = Game3(seed)
            g.draw()
            g.collect(0)
            self.assertEqual(g.phase, "draft")
            self.assertEqual(len(set(g.offer)), 3)
            self.assertNotIn("plasticbag", g.offer)
            with self.assertRaises(ValueError):
                g.draw()
            with self.assertRaises(ValueError):
                g.pick("king")
            size = len(g.pond)
            key = g.offer[0]
            g.pick(key)
            self.assertEqual(len(g.pond), size + g.SYMBOLS[key].get("pack", 1))
            self.assertEqual(g.phase, "ready")


if __name__ == "__main__":
    unittest.main()
