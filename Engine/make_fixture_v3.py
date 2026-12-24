"""Record Rules v3 games for the Swift cross-language test (ReplayTests.testPythonTracesV3).

Random but legal play with fixed seeds; keeps the few games that together hit the most v3 rules.
python -X utf8 -B make_fixture_v3.py
"""
import json
import random

import bots
import sim3
from sim3 import Game3

OUT = sim3.sim.ROOT / "Tests/ReelLuckEngineTests/Trace_v3.json"


def piece(f):
    return f"{f.id}:{f.kind}:{f.size}:{f.price}"


def row(g, action, catch=None, net=0):
    return dict(action=action, phase=g.phase, board=[piece(f) for f in g.board], pond=[piece(f) for f in g.pond],
                basket=[piece(f) for f in g.basket], orders=[o.id for o in g.orders],
                upcoming=[o.id for o in g.upcoming], stock=g.stock.copy(), offer=list(g.offer), rods=list(g.rods),
                coins=g.coins, score=g.score, passed=g.passed,
                caught=[piece(f) for f in catch.fish] if catch else [],
                eaten=[f.id for f in catch.eaten] if catch else [], bonus=catch.bonus if catch else 0, net=net)


def step(g, action):
    """Apply one recorded action and return the row it produces (used by test_sim3)."""
    op, *args = action.split()
    catch, net = None, 0
    if op == "finish":
        plan = {int(a.split("=")[0]): [int(x) for x in a.split("=")[1].split(",")] for a in args}
        net = g.bill(plan).net
        g.finish(plan)
    elif op == "collect":
        catch = g.collect(*map(int, args))
    elif op == "pick":
        g.pick(None if args[0] == "-" else args[0])
    elif op == "buy":
        g.buy(args[0], args[1] if len(args) > 1 else None)
    elif op in ("draw", "close"):
        getattr(g, op)()
    else:
        getattr(g, op)(int(args[0]))
    return row(g, action, catch, net)


def features(g, i, catch, board, pond_before):
    """Which v3 rules this cast exercised (for picking traces)."""
    line = g.lines[i]
    parts = [board[c] for c in line]
    fish = [f for f in parts if f.size]
    out = set()
    for c, f in zip(line, parts):
        s = g.SYMBOLS.get(f.kind, {})
        if f.size:
            if s.get("school") and sum(x.kind == f.kind for x in parts) > 1:
                out.add("school")
            if s.get("set") and sum(sim3.hits(["color", s["set"][0]], x) for x in parts) >= s["set"][1]:
                out.add("set")
            if s.get("lone") and len(fish) == 1:
                out.add("lone")
            if s.get("spot") and ((s["spot"][0] == "corner") == (c in sim3.CORNERS)) and (s["spot"][0] == "corner" or c == 4):
                out.add("spot_" + s["spot"][0])
            if s.get("dice"):
                out.add("dice_fish")
            if f.color == "wild":
                out.add("wild")
        elif f.effect == "arrow":
            t = board[g.arrows[f.id]]
            if t.size:
                out.add("arrow_in" if g.arrows[f.id] in line else "arrow_out")
        elif f.effect == "add" and s.get("target") and any(sim3.hits(s["target"], x) for x in fish):
            out.add("add_target")
        elif f.effect in ("drain", "grow", "chest", "dice") and fish:
            out.add(f.kind)
        elif f.effect == "multiply" and s.get("target") and any(sim3.hits(s["target"], x) for x in fish):
            out.add("mul_target")
        elif f.effect == "timer":
            out.add("turtle_pay" if g.timers.get(f.id, 0) % s["every"] == 0 else "turtle_wait")
        elif f.effect == "chest":
            out.add(f.kind)
    for b in catch.birds:
        kind = next(f.kind for f in board if f.id == b)
        out.add("eat_" + kind)
        if g.grown.get(b):
            out.add("grown_bird")
    if any(g.SYMBOLS[f.kind].get("spawn") for f in catch.fish):
        caught_ids = {f.id for f in catch.fish}
        new = [f for f in g.pond if f.id not in pond_before and f.id not in caught_ids]
        out.add("spawn" if any(f.kind in ("minnow", "perch") for f in new) else "spawn_miss")
    before = {f.id: f.size for f in board}
    if any(g.SYMBOLS.get(f.kind, {}).get("ripen") and f.size > before.get(f.id, 9) for f in g.pond):
        out.add("ripen")
    return out


def play(seed):
    rnd = random.Random(seed * 7919 + 1)
    g = Game3(seed)
    steps, seen = [], set()

    def add(action, catch=None, net=0):
        steps.append(row(g, action, catch, net))

    while g.phase not in ("won", "lost") and len(steps) < 200:
        if g.phase == "ready":
            plan = bots._plan(g, bots.MULTI)
            if g.cast == g.R["casts"] or (plan and g.cast >= 2 and rnd.random() < 0.05):
                net = g.bill(plan).net
                g.finish(plan)
                add("finish " + " ".join(f"{k}={','.join(map(str, v))}" for k, v in sorted(plan.items())), net=net)
                continue
            holds = g.hold_candidates()
            if holds and rnd.random() < 0.6:
                cell = rnd.choice(holds)
                g.hold(cell)
                seen.add("hold")
                add(f"hold {cell}")
            g.draw()
            add("draw")
        elif g.phase == "board":
            if not g.used and "reroll" in g.rods and g.outside() and rnd.random() < 0.4:
                cell = rnd.choice([c for c in range(9) if g.board[c].id])
                g.reroll(cell)
                seen.add("reroll")
                add(f"reroll {cell}")
            grow = [c for c in range(9) if 0 < g.board[c].size < g.R["maxSize"]]
            if not g.used and "grow" in g.rods and grow and rnd.random() < 0.6:
                cell = rnd.choice(grow)
                g.grow(cell)
                seen.add("rod_grow")
                add(f"grow {cell}")
            i = sim3.best_line(g) if rnd.random() < 0.7 else rnd.randrange(8)
            args = (i,)
            if not g.used and "double" in g.rods and rnd.random() < 0.8:
                c = g.preview(i)
                taken = {f.id for f in c.fish + c.eaten}
                options = [(j, x) for j in range(8) for x in g.lines[j]
                           if x not in g.lines[i] and g.board[x].size and g.board[x].id not in taken]
                if options:
                    j, x = rnd.choice(options)
                    args = (i, j, x)
                    seen.add("double")
                    if g.SYMBOLS[g.board[x].kind].get("dice"):
                        seen.add("double_dice")
            board, before = g.board.copy(), {f.id for f in g.pond}
            catch = g.collect(*args)
            seen |= features(g, i, catch, board, before)
            add("collect " + " ".join(map(str, args)), catch)
        elif g.phase == "draft":
            key = None if not g.offer or rnd.random() < 0.1 else rnd.choice(g.offer)
            seen.add("skip" if key is None else "pick_pack" if g.SYMBOLS[key].get("pack") else "pick")
            if key and g.SYMBOLS[key].get("unique"):
                seen.add("pick_unique")
            g.pick(key)
            add(f"pick {key or '-'}")
        elif g.phase == "shop":
            targets = [f.id for f in g.pond if f.effect in ("add", "multiply")]
            if g.tide == 4 and targets and rnd.random() < 0.5:
                uid = rnd.choice(targets)
                g.exchange(uid)
                seen.add("exchange")
                add(f"exchange {uid}")
            for _ in range(4):
                options = [k for k, n in g.stock.items() if n and g.cost(k) <= g.coins]
                if not options or rnd.random() < 0.2:
                    break
                key = rnd.choice(sorted(options))
                old = rnd.choice(g.rods) if key in g.rod_keys and len(g.rods) >= g.R["maxRods"] else None
                g.buy(key, old)
                if key in g.rod_keys:
                    seen.add("buy_rod_replace" if old else "buy_rod")
                add(f"buy {key}" + (f" {old}" if old else ""))
            if g.coins >= g.release_cost and g.pond and rnd.random() < 0.3:
                uid = rnd.choice(g.pond).id
                g.release(uid)
                seen.add("release")
                add(f"release {uid}")
            g.close()
            add("close")
    seen.add("won" if g.phase == "won" else "lost")
    seen |= {f"tide{t}" for t in range(1, g.tide + 1)}
    return {"code": g.code, "steps": steps}, seen


if __name__ == "__main__":
    games = [(seed, *play(seed)) for seed in range(3000)]
    chosen, covered = [], set()
    while len(chosen) < 10:
        best = max(games, key=lambda x: (len(x[2] - covered), -len(x[1]["steps"])))
        if not best[2] - covered:
            break
        chosen.append(best)
        covered |= best[2]
    every = set().union(*(x[2] for x in games))
    if not any("won" in x[2] for x in chosen):
        chosen.append(next(x for x in games if "won" in x[2]))
        covered |= chosen[-1][2]
    traces = ",\n".join('{"code":"%s","steps":[\n%s]}' % (t["code"], ",\n".join(json.dumps(s, separators=(",", ":")) for s in t["steps"]))
                        for _, t, _ in chosen)
    OUT.write_text('{"traces":[\n' + traces + "\n]}\n", encoding="utf-8", newline="\n")
    print("seeds", [s for s, _, _ in chosen], "steps", sum(len(t["steps"]) for _, t, _ in chosen))
    print("covered", len(covered), sorted(covered))
    print("never hit", sorted(every - covered), "| bytes", OUT.stat().st_size)
