"""重新生成 XCTest 的逐步对照样本。规则变化后，先复核这条固定路线。"""
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
from sim import Game

SEED = 4706
ACTIONS = (
    "draw", "reroll 0", "collect 0", "finish 1=2,1", "buy minnow", "close",
    "draw", "collect 5", "finish 1=17,3", "close",
    "draw", "collect 5", "finish 0=6,7", "close",
    "draw", "collect 5", "finish 1=10", "close",
    "draw", "collect 7", "finish 2=27",
)


def ids(items):
    return [item.id for item in items]


def step(game, action):
    op, *args = action.split()
    catch = None
    net = 0
    if op == "draw":
        game.draw()
    elif op == "reroll":
        game.reroll(int(args[0]))
    elif op == "collect":
        catch = game.collect(int(args[0]))
    elif op == "finish":
        plan = {}
        for arg in args:
            index, fish = arg.split("=")
            plan[int(index)] = [int(uid) for uid in fish.split(",")]
        net = game.bill(plan).net
        game.finish(plan)
    elif op == "buy":
        game.buy(args[0])
    elif op == "close":
        game.close()
    else:
        raise ValueError(action)
    return dict(
        action=action, board=ids(game.board), pond=ids(game.pond), basket=ids(game.basket),
        coins=game.coins, score=game.score, orders=ids(game.orders), upcoming=ids(game.upcoming),
        stock=game.stock.copy(), phase=game.phase,
        catchIDs=ids(catch.fish) if catch else [],
        prices=[f.price for f in catch.fish] if catch else [],
        eaten=ids(catch.eaten) if catch else [], bonus=catch.bonus if catch else 0, net=net,
    )


if __name__ == "__main__":
    game = Game(SEED)
    steps = [step(game, action) for action in ACTIONS]
    if game.phase != "won" or game.passed != 5:
        raise ValueError("固定路线未通关，请复核规则和动作")
    rows = ",\n".join(json.dumps(s, separators=(",", ":")) for s in steps)
    out = ROOT / "Tests/ReelLuckEngineTests/Trace.json"
    out.write_text('{"code":"' + game.code + '","steps":[\n' + rows + '\n]}\n',
                   encoding="utf-8", newline="\n")
    print(game.code, len(steps), game.phase, game.score, game.coins)
