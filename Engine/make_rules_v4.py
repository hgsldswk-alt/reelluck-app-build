"""Writes Sources/ReelLuckEngine/Rules_v4.json and design art list from content4.py + charms4.py.

python -X utf8 -B make_rules_v4.py
"""
import json
import pathlib

import charms4
import content4 as c4

ROOT = pathlib.Path(__file__).resolve().parent
V3 = json.loads((ROOT / "Sources/ReelLuckEngine/Rules_v3.json").read_text(encoding="utf-8"))
OUT = ROOT / "Sources/ReelLuckEngine/Rules_v4.json"

COMMON = dict(version=4, casts=4, orderCounts=[2, 2, 3, 3, 3], initialCoins=2, maxSize=3, maxRods=3,
              releaseCost=2, maxCarryCoins=10, initialRod="reroll", rodCount=2, specialCount=3, specialStock=2,
              draftOffer=3, charmOffer=3, charmShop=2)


def strip(d):
    return {k: v for k, v in d.items() if k != "art"}


def orders(r1, r2, r3, b1, b2, g3):
    o = lambda i, kind, target, count, points, penalty, reward="": dict(
        id=i, kind=kind, target=target, count=count, points=points, penalty=penalty, reward=reward)
    return [o("red", "color", "red", 3, 12, 3), o("blue", "color", "blue", 3, 12, 3), o("big", "size", "3", 1, 8, 4),
            o("medium", "size", "2", 3, 15, 4), o("gold", "color", "gold", 2, 21, 4, g3),
            o("heavy", "size", "3", 2, 20, 5, r3), o("twinsRed", "pair", r1, 2, 24, 4, r2),
            o("twinsBlue", "pair", b1, 2, 24, 4, b2)]


# v3 data is named in Chinese; v4 names are English and localized in the app
EN_NAMES = dict(
    minnow='Red Minnow',
    carp='Crimson Carp',
    koi='Koi',
    perch='Blue Perch',
    bream='Bream',
    pike='Lake Pike',
    tench='Gold Tench',
    trout='Gold Trout',
    king='Golden King',
    worm='Bloodworm',
    paste='Bait Paste',
    rain='Drizzle',
    heron='Heron',
    boot='Old Boot',
    reed='Reed',
    whitebait='Whitebait',
    bitterling='Bitterling',
    redtail='Redtail',
    bluegill='Bluegill',
    catfish='Corner Catfish',
    mandarin='Center Mandarin',
    crucian='Mother Crucian',
    tilapia='Tilapia',
    sturgeon='Young Sturgeon',
    grasscarp='Grass Carp',
    rainbow='Rainbow Carp',
    lakebass='Lake Lord',
    mudskipper='Mudskipper',
    gar='Gar',
    redlure='Red Spinner',
    nightlamp='Night Lamp',
    otter='Otter',
    kingfisher='Kingfisher',
    bottle='Message Bottle',
    wreck='Sunken Chest',
    turtle='Old Turtle',
    bobberdice='Dice Float',
    arrow='Arrow Float',
    plasticbag='Plastic Bag',
    gull='Seagull',
    reroll='Spin Rod',
    hold='Hold Rod',
    double='Forked Rod',
    grow='Stretch Rod',
)


def english(s):
    return dict(s, name=EN_NAMES.get(s["id"], s["name"]))


def build():
    lake_symbols = [english(s) for s in V3["symbols"] if s["id"] != "king"]
    bosses = [b for spot in c4.BOSSES.values() for b in spot]
    boss_symbols = [{k: v for k, v in strip(b).items() if k != "mod"} for b in bosses]
    symbols = lake_symbols + [strip(s) for s in c4.NEW_SYMBOLS] + boss_symbols
    by_id = {s["id"]: s for s in symbols}
    assert len(by_id) == len(symbols), "duplicate symbol id"
    rods = [english(r) for r in V3["rods"]] + [strip(r) for r in c4.ROD_NEW]
    charms = [strip(c) for c in charms4.CHARMS]
    assert len({c["id"] for c in charms}) == len(charms), "duplicate charm id"
    assert len({c["name"] for c in charms}) == len(charms), "duplicate charm name"
    assert len({s["name"] for s in symbols}) == len(symbols), "duplicate symbol name"

    spots = []
    for spot in c4.SPOTS:
        r1, b1, r2, g2, b2, b3, r3, g3 = spot["base"]
        add, mult, bird, junk = spot["tools"]
        start = [r1, r1, r1, g2, r2, b1, b1, g2, b2, b3, r3, add, mult, bird, junk]
        if spot["id"] == "lake":
            pool, specials = V3["draftPool"], V3["specials"]
        else:
            extra = {"river": c4.RIVER_FISH + c4.RIVER_GEAR, "sea": c4.SEA_FISH + c4.SEA_GEAR,
                     "deep": c4.DEEP_FISH + c4.DEEP_GEAR}[spot["id"]]
            pool = [s["id"] for s in extra if s.get("cost") and s["id"] != spot["exchange"]]
            specials = [r2, b2, r3, g3] + [k for k in pool if not by_id[k].get("unique")]
        spots.append(dict(
            name=spot["name"], id=spot["id"], start=start, refund=r1, exchange=spot["exchange"], junk=junk, bird=bird, drain=spot["drain"], water=spot["water"],
            bosses=[b["id"] for b in c4.BOSSES[spot["id"]]],
            guaranteed={r1: 3, b1: 3, g2: 2, b3: 1}, specials=specials, draftPool=pool,
            orders=V3["orders"] if spot["id"] == "lake" else orders(r1, r2, r3, b1, b2, g3)))
        for key in start + pool + specials:
            assert key in by_id, key

    for c in charms:
        for a in c.get("abilities", []):
            for cond in a.get("cond", []):
                if cond.startswith("has:"):
                    assert cond[4:] in by_id, (c["id"], cond)
            to = a.get("to")
            assert not to or to[0] != "kind" or to[1] in by_id, (c["id"], to)

    assert len(c4.CHALLENGES) == 20 and len({c["name"] for c in c4.CHALLENGES}) == 20
    data = dict(COMMON, rods=rods, symbols=symbols, charms=charms,
                bossMods={b["id"]: b["mod"] for b in bosses}, locations=spots, challenges=c4.CHALLENGES)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")

    art = [(s["id"], s["art"]) for s in c4.NEW_SYMBOLS + bosses if s["id"] != "king"]
    art += [("rod_" + r["id"], r["art"]) for r in c4.ROD_NEW]
    art += [(c["id"], c["art"]) for c in charms4.CHARMS]
    (ROOT / "art4.json").write_text(json.dumps(art, ensure_ascii=False, indent=0), encoding="utf-8")
    print(f"symbols {len(symbols)} (bosses {len(bosses)}), charms {len(charms)}, rods {len(rods)}, "
          f"art {len(art)}, collectibles {len(symbols) - len(bosses) + 1 + len(charms) + len(rods)}")
    for s in spots:
        print(s["id"], "draft", len(s["draftPool"]), "special", len(s["specials"]))


if __name__ == "__main__":
    build()
