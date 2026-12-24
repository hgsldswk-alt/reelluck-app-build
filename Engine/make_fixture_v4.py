"""Record Rules v4 games for the Swift cross-language test (ReplayTests.testPythonTracesV4).

Mostly sensible play with random detours; keeps the games that together hit the most v4 rules.
python -X utf8 -B make_fixture_v4.py
"""
import json
import random
from multiprocessing import Pool

import bots
import sim4

OUT = sim4.sim.ROOT / "Tests/ReelLuckEngineTests/Trace_v4.json"
KEEP = 40


def piece(f):
    return f"{f.id}:{f.kind}:{f.size}:{f.price}"


def row(g, action, catch=None, net=0):
    return dict(action=action, phase=g.phase, board=[piece(f) for f in g.board], pond=[piece(f) for f in g.pond],
                basket=[piece(f) for f in g.basket], orders=[o.id for o in g.orders],
                upcoming=[o.id for o in g.upcoming], stock=g.stock.copy(), offer=list(g.offer), rods=list(g.rods),
                charms=list(g.charms), charmOffer=list(g.charm_offer), charmStock=list(g.charm_stock),
                coins=g.coins, score=g.score, passed=g.passed,
                caught=[piece(f) for f in catch.fish] if catch else [],
                eaten=[f.id for f in catch.eaten] if catch else [], bonus=catch.bonus if catch else 0,
                points=catch.points if catch else 0, net=net)


def step(g, action):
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
    elif op == "charm":
        g.pick_charm(None if args[0] == "-" else args[0])
    elif op == "buycharm":
        g.buy_charm(args[0])
    elif op == "buy":
        g.buy(args[0], args[1] if len(args) > 1 else None)
    elif op in ("draw", "close", "recast", "redraw", "endless"):
        getattr(g, op)()
    else:
        getattr(g, op)(*map(int, args))
    return row(g, action, catch, net)


def traced(spot, seen):
    base = sim4.spot_class(spot)

    def cond(self, c, cell, f, ctx):
        ok = base._cond(self, c, cell, f, ctx)
        if ok:
            seen.add("cond:" + c.split(":")[0])
        return ok

    def count(self, per, f, ctx, target=None):
        n = base._count(self, per, f, ctx, target)
        if per and n:
            seen.add("per:" + per.split("/")[0].rstrip("0123456789"))
        return n

    return type(f"T{spot}", (base,), dict(_cond=cond, _count=count))


def play(args):
    spot, seed, difficulty, n = args
    rnd = random.Random(seed * 7919 + spot)
    seen = {f"spot:{spot}", f"diff:{difficulty}"}
    if n is None:
        g, code = traced(spot, seen)(seed, difficulty), sim4.sim.encode(seed, 4, spot + 4 * difficulty)
    else:
        seen.add("challenge")
        g, code = sim4.challenge(n, cls=traced(spot, seen)), sim4.sim.encode(seed, 5, n)
    steps = []

    def do(action):
        r = step(g, action)
        steps.append(r)
        seen.add("act:" + action.split()[0])

    while len(steps) < 360:
        if g.phase == "lost" or (g.phase == "won" and rnd.random() < 0.3):
            break
        if g.phase == "won":
            do("endless")
            continue
        if g.tide > g.tides:
            seen.add(f"endless:{min(3, g.tide - g.tides)}")
        for key in g.mods():
            seen.add("mod:" + key)
        for name in g.charms:
            for flag in sim4.CHARMS[name].get("flags", {}):
                seen.add("flag:" + flag)
        if g.phase == "ready":
            plan = bots._plan(g, bots.MULTI)
            if g.cast >= g.casts_allowed() or (len(plan) >= g.need() and g.cast >= 2 and rnd.random() < 0.05):
                if not plan and g.cast < g.casts_allowed():
                    do("draw")
                    continue
                do("finish " + " ".join(f"{k}={','.join(map(str, v))}" for k, v in sorted(plan.items())))
                continue
            holds = g.hold_candidates()
            if holds and rnd.random() < 0.3:
                do(f"hold {rnd.choice(holds)}")
            else:
                do("draw")
        elif g.phase == "board":
            used_rod = False
            if not g.used and not g.mods().get("noRods") and rnd.random() < 0.5:
                rod = rnd.choice(g.rods)
                cells = [c for c in range(9) if g.board[c].id]
                if rod == "reroll" and cells and any(f.size for f in g.outside()):
                    do(f"reroll {rnd.choice(cells)}")
                    used_rod = True
                elif rod == "grow" and not g.mods().get("noGrow"):
                    small = [c for c in range(9) if 0 < g.board[c].size < 3]
                    if small:
                        do(f"grow {rnd.choice(small)}")
                        used_rod = True
                elif rod == "recast":
                    do("recast")
                    used_rod = True
                elif rod == "swap":
                    a, b = rnd.sample([c for c in range(9) if not (g.mods().get("noCenter") and c == 4)], 2)
                    do(f"swap {a} {b}")
                    used_rod = True
                elif rod in ("sweep", "clone"):
                    want = ("junk", "drain", "bird") if rod == "sweep" else ("fish",)
                    targets = [c for c in cells if g.board[c].effect in want]
                    if targets:
                        do(f"{rod} {rnd.choice(targets)}")
                        used_rod = True
                if used_rod:
                    continue
            line = sim4.best_line(g) if rnd.random() < 0.75 else rnd.choice(list(g.lines_allowed()))
            action = f"collect {line}"
            if "double" in g.rods and not g.used and not g.mods().get("noRods") and rnd.random() < 0.5:
                taken = {f.id for f in g.preview(line).fish + g.preview(line).eaten}
                extra = [(s, c) for s in g.lines_allowed() for c in g.lines[s]
                         if c not in g.lines[line] and g.board[c].size and g.board[c].id not in taken]
                if extra:
                    s, c = rnd.choice(extra)
                    action += f" {s} {c}"
            do(action)
        elif g.phase == "draft":
            if g.redraws < g.flag("redraw") and rnd.random() < 0.6:
                do("redraw")
            else:
                do(f"pick {rnd.choice(g.offer)}" if rnd.random() < 0.6 else "pick -")
        elif g.phase == "charm":
            flagged = [k for k in g.charm_offer if "flags" in sim4.CHARMS[k]]
            key = rnd.choice(flagged or g.charm_offer) if rnd.random() < 0.9 else "-"
            do(f"charm {key}")
        elif g.phase == "shop":
            charms = [k for k in g.charm_stock if g.cost(k) <= g.coins]
            goods = [k for k, n in g.stock.items() if n and g.cost(k) <= g.coins]
            fee = 0 if g.flag("releaseFree") else g.release_cost
            if charms and rnd.random() < 0.5:
                do(f"buycharm {rnd.choice(charms)}")
            elif goods and rnd.random() < 0.7:
                key = rnd.choice(sorted(goods))
                if key in sim4.RODS and len(g.rods) >= g.R["maxRods"]:
                    do(f"buy {key} {rnd.choice(g.rods)}")
                else:
                    do(f"buy {key}")
            elif g.coins >= fee and rnd.random() < 0.2 and g.pond:
                do(f"release {rnd.choice(g.pond).id}")
            elif (g.tide == 4 and not g.exchanged and any(f.effect in ("add", "multiply", "tool") for f in g.pond)
                  and rnd.random() < 0.5):
                do(f"exchange {next(f.id for f in g.pond if f.effect in ('add', 'multiply', 'tool'))}")
            else:
                do("close")
    seen.add("end:" + g.phase)
    return dict(code=code, steps=steps), seen


def main():
    jobs = [(s % 4, s, (s // 4) % 8 if s % 3 == 0 else 0, None) for s in range(4000)]
    challenges = sim4.DATA["challenges"]
    jobs += [(c["spot"], c["seed"], c["level"], n) for n, c in enumerate(challenges) for _ in range(20)]
    with Pool(8) as pool:
        games = pool.map(play, jobs, chunksize=8)
    covered, keep = set(), []
    while len(keep) < KEEP:
        trace, seen = max(games, key=lambda x: (len(x[1] - covered), -len(x[0]["steps"])))
        if not seen - covered:
            break
        covered |= seen
        keep.append(trace)
    # The longest game of the challenges that change the rules setup.
    for n in (3, 10, 18, 19):
        best = max((x for job, x in zip(jobs, games) if job[3] == n), key=lambda x: len(x[0]["steps"]))[0]
        if best not in keep:
            keep.append(best)
    every = set().union(*(s for _, s in games))
    OUT.write_text(json.dumps(dict(traces=keep), separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(keep)} traces, {sum(len(t['steps']) for t in keep)} steps, {len(covered)} features; "
          f"missing from kept: {sorted(every - covered)}; size {OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
