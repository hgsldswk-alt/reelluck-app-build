"""同批挑战种子的四组确定性策略。只读公开盘面、订单和商店，不预知下一抛。"""

from dataclasses import dataclass, field
from itertools import combinations
from statistics import median


SAFE, THIN, SALE, MULTI = range(4)
NAMES = ("保一单卖余鱼", "精简塘", "追卖价", "兼顾多单补苗")


@dataclass
class Stats:
    scores: list = field(default_factory=list)
    passed_points: list = field(default_factory=lambda: [[] for _ in range(5)])
    visible: list = field(default_factory=lambda: [0] * 5)
    blocked: list = field(default_factory=lambda: [0] * 5)


def _observe(g, catches, pending, stats):
    # 只看技能前的普通线。每张单独立检验，不能把同一盘多个目标合算成一张。
    full = g.basket + g.board
    for order, _ in pending:
        if g.met(order, full):
            stats.visible[g.cast - 1] += 1
            if not any(g.met(order, g.basket + c.fish) for c in catches):
                stats.blocked[g.cast - 1] += 1


def _reroll(g, pending):
    if g.used or "reroll" not in g.rods:
        return False
    missing_boss = g.tide == 5 and not g.boss and not any(f.effect == "boss" for f in g.board)
    if not missing_boss and not any(f.effect in ("bird", "junk") for f in g.board):
        return False
    if not any(f.size > 0 for f in g.outside()):
        return False

    def keep(f):
        return (f.effect == "boss", sum(o.matches(f) for o, _ in pending),
                f.effect not in ("bird", "junk"), f.price)

    g.reroll(min(range(len(g.board)), key=lambda i: keep(g.board[i])))
    return True


def _line_rank(catch, pending, secured, strategy):
    boss = any(f.effect == "boss" for f in catch.fish)
    sale = sum(f.price for f in catch.fish) + catch.bonus
    if strategy == SAFE and secured:
        return boss, sale
    best = 0
    potential = 0
    for order, need in pending:
        matched = min(need, sum(order.matches(f) for f in catch.fish))
        best = max(best, matched / need)
        potential += (order.points + order.penalty) * (matched / order.count + (matched == need))
    if strategy == SALE:
        return boss, sale, best
    if strategy == THIN:
        return boss, best, -len(catch.fish) - len(catch.eaten), sale
    if strategy == MULTI:
        return boss, potential, sale
    return boss, best, sale


def _plan(g, strategy):
    prices = {f.id: f.price for f in g.basket}
    one = strategy in (SAFE, SALE)

    def rank(plan):
        cost = sum(prices[fid] for ids in plan.values() for fid in ids)
        gain = sum(g.orders[i].points + g.orders[i].penalty for i in plan)
        return (-cost, gain) if one else (gain, -cost)

    legal = (p for p in g.options() if p and (not one or len(p) == 1))
    return max(legal, key=rank, default={})


def _stock_one(g, strategy):
    # 先保交付，再花放流费。按整单报价，避免只买了半单就耗尽预算。
    stock = sorted((k for k, qty in g.stock.items() if k not in g.rod_keys for _ in range(qty)),
                   key=lambda k: (g.cost(k), k))
    choices = []
    for o in g.upcoming:
        need = max(0, o.count - sum(o.matches(f) for f in g.pond))
        offered = [k for k in stock if o.matches(g.sample(k))]
        cost = sum(g.cost(k) for k in offered[:need])
        if len(offered) >= need and cost <= g.coins:
            choices.append((cost, o.count, -(o.points + o.penalty), need, offered))
    if not choices:
        return
    _, _, _, need, offered = min(choices)
    for k in offered[:need + (strategy == SAFE)]:
        if g.coins >= g.cost(k):
            g.buy(k)


def _shop(g, strategy):
    if strategy in (THIN, SAFE):
        _stock_one(g, strategy)
    if strategy == THIN:
        for f in sorted(g.pond, key=lambda x: (x.effect not in ("bird", "junk"), x.id)):
            if not f.size and g.coins >= g.release_cost:
                g.release(f.id)
    if strategy == SALE and g.tide < 4:
        aids = [k for k in sorted(g.stock) if g.stock[k] and k not in g.rod_keys
                and g.cost(k) <= g.coins and g.sample(k).effect in ("multiply", "add")]
        if aids:
            g.buy(max(aids, key=lambda k: g.sample(k).effect == "multiply"))
    if g.tide == 4:
        aid = next((f for f in g.pond if f.effect in ("multiply", "add")), None)
        if aid:
            g.exchange(aid.id)
    if strategy in (THIN, SAFE):
        return

    while True:
        fish = [k for k in sorted(g.stock) if g.stock[k] and k not in g.rod_keys
                and g.cost(k) <= g.coins and g.sample(k).size > 0]
        if not fish:
            return
        missing = [(o, o.count - sum(o.matches(f) for f in g.pond)) for o in g.upcoming]

        def rank(key):
            f, cost = g.sample(key), g.cost(key)
            if strategy == SALE:
                return f.price, -cost
            matches = [(o, n) for o, n in missing if o.matches(f)]
            value = sum((o.points + o.penalty) / o.count for o, n in matches if n > 0)
            return value, len(matches), -cost

        key = max(fish, key=rank)
        if strategy == MULTI and rank(key)[0] == 0 and sum(f.size > 0 for f in g.pond) >= 9:
            return
        g.buy(key)


def _multi_targets(g):
    plan = _plan(g, MULTI)
    used = {uid for ids in plan.values() for uid in ids}
    spare = [f for f in g.basket if f.id not in used]
    return [(o, o.count if o.kind == "pair" else o.count - sum(o.matches(f) for f in spare))
            for i, o in enumerate(g.orders) if i not in plan]


def play(Game, seed, strategy, stats=None):
    g = Game(seed)
    while g.phase == "ready":
        for _ in range(g.R["casts"]):
            pending = []
            for o in g.orders:
                if not g.met(o, g.basket):
                    held = 0 if o.kind == "pair" else sum(o.matches(f) for f in g.basket)
                    pending.append((o, o.count - held))
            secured = len(pending) < len(g.orders)
            if strategy == THIN and secured and (g.tide < 5 or g.boss):
                break
            g.draw()
            catches = [g.preview(i) for i in range(len(g.lines))]
            if stats is not None:
                _observe(g, catches, pending, stats)
            if strategy == MULTI and secured:
                pending = _multi_targets(g)
            if _reroll(g, pending):
                catches = [g.preview(i) for i in range(len(g.lines))]
            line = max(range(len(catches)), key=lambda i: _line_rank(catches[i], pending, secured, strategy))
            g.collect(line)
        old_score, passed = g.score, g.passed
        g.finish(_plan(g, strategy))
        if stats is not None and g.passed > passed:
            stats.passed_points[passed].append(g.score - old_score)
        if g.phase == "shop":
            _shop(g, strategy)
            g.close()
    if g.phase not in ("lost", "won"):
        raise RuntimeError(f"种子 {seed} 未完成，阶段 {g.phase}")
    if stats is not None:
        stats.scores.append((g.passed, g.score))
    return g


def _rate(part, total):
    return f"{part}/{total}（{part/total:.2%}）" if total else "—"


def _quantiles(points):
    if not points:
        return "—", "—"
    ordered = sorted(points)
    return median(ordered), ordered[(99 * len(points) - 1) // 100]


def _render(groups):
    n = len(groups[0].scores)
    rows = [
        "# 湖钓点同种子对跑",
        "",
        f"每组 {n} 局，共 {n * len(groups)} 局。四组依次使用种子 0 至 {n-1}。"
        "同一挑战码的初始状态一致，选线、鱼塘变化和操作次数会改变后续盘面。",
        "",
        "## 全局结果",
        "",
        "| 策略 | 通关局数 / 开局数（通关率） | 订单净分中位数 | P99 |",
        "|---|---:|---:|---:|",
    ]
    wins, medians = [], []
    for name, stats in zip(NAMES, groups):
        wins.append(len(stats.passed_points[-1]))
        mid, high = _quantiles([net for _, net in stats.scores])
        medians.append(mid)
        rows.append(f"| {name} | {_rate(wins[-1], n)} | {mid:g} | {high} |")
    rows += [
        "",
        "净分按全部开局计算。每局只累计已通过潮的交单分减未交罚分，失败潮不计，鱼币不计。"
        "中位数在偶数局取中间两数均值，P99 取升序第 ⌈0.99 × 样本数⌉ 个值。",
        "",
        "## 分潮出局与得分",
        "",
        "出局率的分母是实际进入该潮的局数。分潮净分只统计通过这一潮的局，按该潮新增分计。"
        "第五潮出局包含没击败 Boss 或没交单。",
        "",
        "| 策略 | 潮 | 出局 / 进入（出局率） | 通过 | 当潮净分中位数 | P99 |",
        "|---|---:|---:|---:|---:|---:|",
    ]
    for name, stats in zip(NAMES, groups):
        entered = n
        for tide, points in enumerate(stats.passed_points, 1):
            mid, high = _quantiles(points)
            rows.append(f"| {name} | {tide} | {_rate(entered - len(points), entered)} |"
                        f" {len(points)} | {mid} | {high} |")
            entered = len(points)
    rows += [
        "",
        "## 目标已出现但无线可收",
        "",
        "每抛使用技能前，逐张看鱼篓还不能完成的订单。若鱼篓加整盘实鱼足够独立交这张单"
        "（同网单只算本盘），计入分母。如果八条普通线逐一结算后都不能完成，计入分子。"
        "每格显示受阻次数 / 目标齐备次数（比例），同一抛可能计多单，提前收竿后不补算。",
        "",
        "| 策略 | 第 1 抛 | 第 2 抛 | 第 3 抛 | 第 4 抛 | 第 5 抛 | 合计 |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for name, stats in zip(NAMES, groups):
        cells = [_rate(b, v) for b, v in zip(stats.blocked, stats.visible)]
        cells.append(_rate(sum(stats.blocked), sum(stats.visible)))
        rows.append("| " + " | ".join([name] + cells) + " |")

    rows += [
        "",
        "## 同码胜负与支配判断",
        "",
        "每个种子先比通过潮数，再比订单净分，同值并列。",
        "",
        "| 甲 | 乙 | 甲胜 | 平 | 乙胜 |",
        "|---|---|---:|---:|---:|",
    ]
    beats = [0] * len(groups)
    for i, j in combinations(range(len(groups)), 2):
        pairs = list(zip(groups[i].scores, groups[j].scores))
        left = sum(a > b for a, b in pairs)
        right = sum(a < b for a, b in pairs)
        beats[i] += left > 0 and right == 0
        beats[j] += right > 0 and left == 0
        rows.append(f"| {NAMES[i]} | {NAMES[j]} | {left} | {n-left-right} | {right} |")
    leaders = [name for name, w, m in zip(NAMES, wins, medians) if w == max(wins) and m == max(medians)]
    dominant = [name for name, b in zip(NAMES, beats) if b == len(groups) - 1]
    rows += [
        "",
        ("**" + "、".join(leaders) + "** 的通关率和订单净分中位数均居首（含并列）。"
         if leaders else "没有策略同时取得最高通关率和最高订单净分中位数。")
        + ("按 v1.1 验收条件，保一单触发先调整奖励再做美术。"
           if NAMES[SAFE] in leaders else "保一单未触发 v1.1 的奖励调整条件。"),
        "",
        "逐种子支配要求对其余每一组均无负局，且各有至少一次胜出。"
        + ("本批满足条件的是" + "、".join(dominant) + "。"
           if dominant else "本批没有逐种子支配策略。")
        + "结论只覆盖这四套固定策略和本批种子。",
        "",
        "## 决策口径",
        "",
        "- 保一单卖余鱼先追最容易补齐的一单，达标后追卖价。只交卖价损失最少的一单。按最低成本补足下一潮一单，最多再买一条匹配鱼备用。",
        "- 精简塘先追一单，同进度少耗鱼。满足过潮条件即收竿，按最低成本补足一单，再用余币放流常驻非鱼。",
        "- 追卖价按整网卖价加鸟奖选线，交卖价损失最少的一单。前三家店优先买一件加价符号，各店均从高价鱼买到预算或库存不足。",
        "- 兼顾多单补苗先试分配篓中已有的鱼，再按未交各单的分值、罚分和本抛进度选线。补苗优先补高分缺口，再买用途广的鱼。"
        "没有可补的缺口且塘中至少有 9 条实鱼时停买。"
        "它和精简塘在交单时枚举合法分配，以净分最高为先，净分相同时多卖鱼。",
        "- 四组遇 Boss 均优先捕获，只使用初始重抛竿。盘外有鱼且盘上有鸟、杂物或待捕 Boss 未出现时，"
        "重抛一格。第四潮店有剩余加价符号时换一次改尺寸。除精简塘外均抛满五次。"
        "选线同值取序号最小的一条，交单时禁止重复使用鱼。",
        "",
    ]
    return "\n".join(rows)


def report(Game, n=2000):
    if not 1 <= n <= 65536:
        raise ValueError("批次大小应为 1 至 65536")
    groups = [Stats() for _ in NAMES]
    for seed in range(n):
        for strategy, stats in enumerate(groups):
            play(Game, seed, strategy, stats)
    return _render(groups)
