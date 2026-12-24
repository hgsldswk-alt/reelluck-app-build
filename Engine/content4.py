"""Rules v4 content tables (4 spots, bosses, rods, charms). make_rules_v4.py turns this into Rules_v4.json.

Ability: {cond, per, to, price, times, coins, points, grow, spawn, on}. Every piece/charm carries an
"art" line for the pixel sprite sheets (not copied into the rules file).
"""


def A(price=None, times=None, coins=None, points=None, grow=None, cond=None, per=None, to=None, spawn=None, on=None):
    d = dict(price=price, times=times, coins=coins, points=points, grow=grow, cond=cond, per=per, to=to,
             spawn=spawn, on=on)
    return {k: v for k, v in d.items() if v is not None}


def fish(i, name, color, size, price, cost, art, *abilities, **extra):
    d = dict(id=i, name=name, effect="fish", color=color, size=size, price=price, cost=cost, art=art, **extra)
    if abilities:
        d["abilities"] = list(abilities)
    return d


def gear(i, name, art, cost=None, *abilities, effect="tool", **extra):
    d = dict(id=i, name=name, effect=effect, art=art, **extra)
    if cost:
        d["cost"] = cost
    if abilities:
        d["abilities"] = list(abilities)
    return d


# ---- river: the current rewards line direction -------------------------------------------------
RIVER_BASE = [  # r1 b1 r2 g2 b2 b3 r3 g3
    fish("dace", "Dace", "red", 1, 2, 2, "slim silver fish with red fins"),
    fish("gudgeon", "Gudgeon", "blue", 1, 2, 2, "small blue spotted bottom fish with whiskers"),
    fish("chub", "Chub", "red", 2, 4, 4, "chunky fish with red tail and big mouth"),
    fish("barbel", "Barbel", "gold", 2, 4, 4, "golden fish with four long whiskers"),
    fish("grayling", "Grayling", "blue", 2, 4, 4, "blue fish with a tall sail fin"),
    fish("zander", "Zander", "blue", 3, 7, 7, "long blue striped predator fish"),
    fish("mahseer", "Mahseer", "red", 3, 8, 8, "large red fish with big scales"),
    fish("dorado", "Golden Dorado", "gold", 3, 9, 8, "bright golden fish with sharp teeth"),
]
RIVER_FISH = [
    fish("salmon", "Atlantic Salmon", "red", 2, 3, 5, "leaping red salmon", A(price=5, cond=["diag"])),
    fish("sockeye", "Sockeye", "red", 2, 3, 5, "crimson salmon with green head", A(price=2, per="red")),
    fish("rainbowtrout", "Rainbow Trout", "wild", 2, 3, 6, "trout with a rainbow stripe", A(price=3, cond=["row"])),
    fish("browntrout", "Brown Trout", "gold", 2, 3, 5, "amber trout with dark spots", A(price=5, cond=["col"])),
    fish("roach", "Roach", "red", 1, 1, 3, "small fish with red eyes", A(price=2, per="fish")),
    fish("bleak", "Bleak", "blue", 1, 1, 2, "tiny slender blue fish", A(price=4, cond=["mono"]), pack=3),
    fish("loach", "Stone Loach", "blue", 1, 1, 3, "speckled blue loach among pebbles", A(price=4, per="water")),
    fish("eel", "Silver Eel", "blue", 3, 5, 7, "wavy blue silver eel", A(price=8, cond=["diag"])),
    fish("sterlet", "Sterlet", "gold", 2, 3, 6, "golden sturgeon with long snout", A(points=3)),
    fish("huchen", "Huchen", "red", 3, 4, 7, "long red river salmon with open jaws", eats=["size", 1]),
    fish("wels", "Wels", "blue", 3, 5, 7, "huge dark blue catfish with long barbels",
         A(price=4, cond=["row"]), A(price=4, cond=["col"])),
    fish("ayu", "Ayu", "gold", 1, 2, 4, "small golden sweetfish", A(times=3, cond=["first"])),
    fish("masu", "Masu Salmon", "red", 2, 3, 5, "pink salmon with cherry blossom spots", A(price=7, cond=["last"])),
    fish("paddlefish", "Paddlefish", "blue", 3, 4, 7, "blue fish with a long paddle snout",
         A(price=2, per="basket:blue/2")),
    fish("nase", "Nase", "gold", 1, 2, 4, "golden fish with a blunt nose", spawn=["nase", 0.4]),
    fish("arapaima", "Arapaima", "gold", 3, 6, 14, "giant golden arapaima with red tail", unique=True, lone=12),
]
RIVER_GEAR = [
    gear("mayfly", "Mayfly", "mayfly with clear wings", 4, A(price=2, cond=["row"])),
    gear("dragonfly", "Dragonfly", "blue dragonfly", 4, A(price=3, cond=["col"])),
    gear("spinner", "Silver Spinner", "silver spinning lure", 4, A(price=3, cond=["diag"])),
    gear("eddy", "Eddy", "swirling whirlpool", 6, effect="multiply", power=2, target=["size", 2]),
    gear("waterfall", "Waterfall", "small waterfall", 7, A(times=2, cond=["diag"])),
    gear("waterwheel", "Water Wheel", "wooden water wheel", 5, effect="timer", power=4, every=2),
    gear("bear", "River Bear", "brown bear head with a paw", 5, effect="bird", power=9, target=["size", 3]),
    gear("beaver", "Beaver", "beaver holding a stick", 3, A(coins=4, cond=["junk"])),
    gear("driftwood", "Driftwood", "grey piece of driftwood", effect="junk"),
    gear("logjam", "Log Jam", "pile of tangled logs", effect="drain", power=2),
    gear("crayfish", "Crayfish", "red crayfish", 4, A(coins=2, per="tool")),
    gear("riverpearl", "River Pearl", "open mussel with a pearl", 5, effect="chest", power=10),
    gear("fishladder", "Fish Ladder", "stone fish ladder steps", effect="grow", power=1),
    gear("stepstone", "Stepping Stones", "three stepping stones", 5, A(price=3, per="water")),
    gear("weir", "Weir", "wooden fishing weir", 5, A(points=1, per="fish")),
    gear("riverlamp", "River Lantern", "paper lantern on water", 6, A(times=2, cond=["odd"])),
]

# ---- sea: hunters, schools and rainbow lines --------------------------------------------------
SEA_BASE = [
    fish("sardine", "Sardine", "red", 1, 2, 2, "small silver sardine with red back"),
    fish("anchovy", "Anchovy", "blue", 1, 2, 2, "tiny blue anchovy"),
    fish("snapper", "Red Snapper", "red", 2, 4, 4, "red snapper"),
    fish("yellowtail", "Yellowtail", "gold", 2, 4, 4, "fish with a golden yellow tail"),
    fish("mackerel", "Mackerel", "blue", 2, 4, 4, "striped blue mackerel"),
    fish("tuna", "Bluefin Tuna", "blue", 3, 7, 7, "big dark blue tuna"),
    fish("marlin", "Red Marlin", "red", 3, 8, 8, "marlin with long bill, reddish"),
    fish("mahimahi", "Mahi-mahi", "gold", 3, 9, 8, "golden green mahi-mahi with blunt head"),
]
SEA_FISH = [
    fish("herring", "Herring", "red", 1, 1, 2, "three herring together", A(price=3, per="same"), pack=3),
    fish("barracuda", "Barracuda", "blue", 3, 4, 7, "long barracuda with teeth", eats=["size", 1]),
    fish("shark", "Reef Shark", "blue", 3, 5, 8, "grey blue reef shark", eats=["size", 2]),
    fish("grouper", "Grouper", "red", 3, 5, 7, "fat red grouper with big mouth", eats=["color", "red"]),
    fish("clownfish", "Clownfish", "red", 1, 1, 3, "orange and white clownfish", A(price=6, cond=["trio"])),
    fish("parrotfish", "Parrotfish", "wild", 1, 2, 4, "multicolored parrotfish", A(price=4, cond=["trio"])),
    fish("flyingfish", "Flying Fish", "blue", 1, 1, 3, "flying fish with wing fins", A(price=6, cond=["top"])),
    fish("pufferfish", "Pufferfish", "gold", 1, 1, 4, "round spiky golden pufferfish", A(price=9, cond=["lone"])),
    fish("halibut", "Halibut", "gold", 2, 3, 5, "flat golden halibut", A(price=4, cond=["bottom"])),
    fish("cod", "Atlantic Cod", "blue", 2, 3, 5, "blue grey cod with chin barbel", A(points=2, per="blue")),
    fish("swordfish", "Swordfish", "blue", 3, 5, 8, "swordfish with long sword", A(times=2, cond=["tool"])),
    fish("sailfish", "Sailfish", "red", 3, 5, 8, "sailfish with huge red sail", A(price=8, cond=["first"])),
    fish("bonito", "Bonito", "red", 2, 3, 5, "striped bonito with red belly", A(price=4, cond=["odd"])),
    fish("amberjack", "Amberjack", "gold", 2, 3, 5, "amber colored jack fish", A(price=4, cond=["even"])),
    fish("seahorse", "Seahorse", "gold", 1, 1, 3, "golden seahorse", A(coins=2, per="fish")),
    fish("sunfish", "Ocean Sunfish", "gold", 3, 6, 14, "huge round golden ocean sunfish",
         A(price=10, cond=["pondMin:18"]), unique=True),
]
SEA_GEAR = [
    gear("pelican", "Pelican", "white pelican with big pouch", 5, effect="bird", power=5, target=["color", "blue"]),
    gear("cormorant", "Cormorant", "black cormorant diving", 4, effect="bird", power=2, target=["size", 1],
         growSelf=1),
    gear("seal", "Seal", "cute grey seal", 4, effect="bird", power=8, target=["size", 3]),
    gear("jellyfish", "Jellyfish", "purple jellyfish", effect="drain", power=2),
    gear("oilslick", "Oil Slick", "black oil slick puddle", effect="drain", power=1),
    gear("lighthouse", "Lighthouse", "striped lighthouse with beam", 7, effect="multiply", power=3,
         target=["color", "gold"]),
    gear("buoy", "Buoy", "red sea buoy", 4, A(price=4, to=["pos", "corner"])),
    gear("anchor", "Anchor", "iron anchor", 5, A(price=4, cond=["water"])),
    gear("kelp", "Kelp", "green kelp fronds", effect="grow", power=1),
    gear("coral", "Coral", "pink branching coral", 5, A(price=1, per="fish")),
    gear("lobsterpot", "Lobster Pot", "wooden lobster trap with lobster", 4, effect="chest", power=6),
    gear("shellchest", "Shell Chest", "giant clam treasure chest", 5, effect="chest", power=0,
         fry=["sardine", "anchovy", "mahimahi", "oilslick"]),
    gear("dolphin", "Dolphin", "jumping dolphin", 5, A(times=2, cond=["pair"])),
    gear("crab", "Crab", "red crab with claws", 3, A(coins=3, per="drain")),
    gear("octopus", "Octopus", "orange octopus", 6, A(times=3, cond=["lone"])),
    gear("tidemoon", "Tide Moon", "crescent moon over waves", 6, A(times=2, cond=["even"])),
]

# ---- deep: dark water, pressure and legends ----------------------------------------------------
DEEP_BASE = [
    fish("lanternfish", "Lanternfish", "red", 1, 2, 2, "small fish with glowing red spots"),
    fish("hatchetfish", "Hatchetfish", "blue", 1, 2, 2, "thin silver blue hatchet shaped fish"),
    fish("sablefish", "Sablefish", "red", 2, 4, 4, "dark fish with red glow"),
    fish("roughy", "Orange Roughy", "gold", 2, 4, 4, "orange golden roughy"),
    fish("grenadier", "Grenadier", "blue", 2, 4, 4, "big headed blue fish with thin tail"),
    fish("toothfish", "Toothfish", "blue", 3, 7, 7, "large blue grey toothfish"),
    fish("oarfish", "Oarfish", "red", 3, 8, 8, "long ribbon oarfish with red crest"),
    fish("coelacanth", "Coelacanth", "gold", 3, 9, 8, "ancient coelacanth with lobed fins, golden"),
]
DEEP_FISH = [
    fish("anglerfish", "Anglerfish", "gold", 2, 3, 6, "anglerfish with glowing lure", A(times=2, cond=["water"])),
    fish("viperfish", "Viperfish", "red", 2, 3, 5, "viperfish with long fangs", eats=["size", 1]),
    fish("dragonfish", "Dragonfish", "red", 2, 2, 5, "black dragonfish with red light", A(price=4, per="water")),
    fish("gulper", "Gulper Eel", "blue", 3, 3, 7, "gulper eel with enormous mouth", eats=["any", ""]),
    fish("barreleye", "Barreleye", "blue", 1, 1, 3, "barreleye fish with clear head", A(price=5, cond=["center"])),
    fish("blobfish", "Blobfish", "red", 2, 2, 4, "pink droopy blobfish", lone=9),
    fish("snailfish", "Snailfish", "blue", 1, 1, 3, "soft pale blue snailfish", A(price=3, per="tool")),
    fish("tripodfish", "Tripod Fish", "gold", 1, 1, 3, "fish standing on three long fins",
         A(price=4, cond=["bottom"])),
    fish("frilledshark", "Frilled Shark", "blue", 3, 4, 7, "eel like shark with frilled gills", eats=["color", "gold"]),
    fish("goblinshark", "Goblin Shark", "red", 3, 4, 8, "pink goblin shark with long nose",
         A(price=3, per="basket:red/2")),
    fish("lumpsucker", "Lumpsucker", "red", 1, 2, 3, "tiny round red lumpsucker", spawn=["lumpsucker", 0.5]),
    fish("seadevil", "Sea Devil", "wild", 2, 3, 6, "spiny black sea devil with rainbow glow",
         A(price=5, cond=["junk"])),
    fish("stonefish", "Stonefish", "gold", 2, 9, 6, "lumpy golden stonefish", A(price=-2, to=["other", ""])),
    fish("ghostshark", "Ghost Shark", "wild", 1, 2, 5, "pale ghost shark with big eyes", A(points=3)),
    fish("hagfish", "Hagfish", "blue", 1, 1, 3, "pale hagfish worm like", A(price=1, per="pond:junk/1")),
    fish("megalodon", "Megalodon", "gold", 3, 7, 14, "giant golden ancient shark", unique=True, lone=15),
]
DEEP_GEAR = [
    gear("isopod", "Giant Isopod", "giant pill bug isopod", 4, effect="bird", power=4, target=["size", 1]),
    gear("vampiresquid", "Vampire Squid", "dark red vampire squid", 5, effect="bird", power=6,
         target=["color", "red"]),
    gear("pressure", "Crushing Depth", "cracked diving helmet", effect="drain", power=3),
    gear("wreckage", "Wreckage", "rusty ship wreck piece", effect="junk"),
    gear("blacksmoker", "Black Smoker", "underwater volcanic vent with smoke", 6, A(times=2, cond=["row"])),
    gear("deeplantern", "Diver Lamp", "brass diving lamp glowing", 5, A(price=2, per="water"),
         A(coins=2, cond=["water"])),
    gear("sonar", "Sonar", "green sonar screen", 5, A(price=4, cond=["even"])),
    gear("divingbell", "Diving Bell", "brass diving bell", effect="grow", power=1),
    gear("pearloyster", "Black Pearl", "oyster with a black pearl", 6, effect="chest", power=14),
    gear("sunkenidol", "Sunken Idol", "golden stone idol underwater", 6, effect="chest", power=0,
         fry=["coelacanth", "toothfish", "pressure"]),
    gear("kraken", "Kraken", "purple kraken tentacles", 6, effect="bird", power=14, target=["size", 3]),
    gear("seacucumber", "Sea Cucumber", "spotted sea cucumber", 3, A(coins=4, per="water")),
    gear("marinesnow", "Marine Snow", "falling glowing white flakes", 6, A(price=1, per="pond:all/10")),
    gear("whalefall", "Whale Fall", "whale skeleton on seabed", 5, A(spawn=["hagfish", 0.6]), A(coins=2)),
    gear("glowjelly", "Glow Jelly", "glowing blue jellyfish", 4, A(price=3, to=["color", "blue"])),
    gear("abyssdice", "Abyss Dice", "black dice with glowing pips", 5, effect="dice", power=8),
]

# ---- bosses: the last tide changes one rule (mods are read by the engines) ------------------
def boss(i, name, color, art, **mod):
    return dict(id=i, name=name, effect="boss", color=color, size=3, price=15, art=art, mod=mod)


BOSSES = {
    "lake": [
        boss("king", "Golden King", "gold", "golden fish with a crown"),
        boss("b_snapper", "Old Snapper", "red", "huge mossy snapping turtle with crown", casts=-1),
        boss("b_matron", "Marsh Matron", "gold", "giant toad queen with lily crown", junk=3),
        boss("b_mooncarp", "Moon Carp", "blue", "pale carp with crescent moon mark", noCenter=1),
        boss("b_weed", "Weed Tyrant", "red", "fish wrapped in green weeds with crown", noTools=1),
        boss("b_stormpike", "Storm Pike", "blue", "pike with lightning fins", halve="red"),
        boss("b_sovereign", "Silver Sovereign", "blue", "regal silver fish with tiara", halve="small"),
    ],
    "river": [
        boss("b_taimen", "Taimen Emperor", "red", "enormous red taimen with golden crown", lines="straight"),
        boss("b_rapids", "Rapids Queen", "blue", "swift fish in foaming rapids with crown", casts=-1),
        boss("b_flood", "Flood Catfish", "blue", "monster catfish in muddy wave", drain=2),
        boss("b_sturgeon", "Stone Sturgeon", "gold", "ancient stone sturgeon with runes", noRods=1),
        boss("b_nighteel", "Night Eel", "blue", "black eel with yellow eyes", halve="blue"),
        boss("b_dam", "Dam Keeper", "gold", "giant beaver boss with crown", lines="rows"),
        boss("b_goldrush", "Gold Rush", "gold", "fish made of gold nuggets", junk=3, noCoins=1),
    ],
    "sea": [
        boss("b_leviathan", "Leviathan", "blue", "sea serpent leviathan", birds=2),
        boss("b_tidemarlin", "Tide Marlin", "red", "glowing marlin leaping over moon", penalty=2),
        boss("b_kelpkraken", "Kelp Kraken", "red", "kraken tangled in kelp", noDraft=1),
        boss("b_reefwarden", "Reef Warden", "gold", "armored reef turtle guardian", noCorners=1),
        boss("b_saltbaron", "Salt Baron", "gold", "pirate fish with hat", tax=1),
        boss("b_stormsword", "Storm Swordfish", "blue", "swordfish in storm", halve="big"),
        boss("b_siren", "Siren", "red", "siren mermaid fish with harp", noCharms=1),
    ],
    "deep": [
        boss("b_abyssangler", "Abyss Angler", "gold", "colossal anglerfish", loner=1),
        boss("b_trenchserpent", "Trench Serpent", "red", "serpent from the trench", twoMost=1),
        boss("b_coldoar", "Cold Oarfish", "red", "frost covered oarfish", capPrice=10),
        boss("b_blind", "Blind Coelacanth", "blue", "eyeless ancient fish", noGrow=1),
        boss("b_rot", "Rot Leviathan", "red", "skeletal zombie fish", rot=1),
        boss("b_paleshark", "Pale Shark", "blue", "white blind shark", need=2),
        boss("b_sunless", "Sunless King", "gold", "dark king fish with broken crown", halve="gold"),
    ],
}

SPOTS = [  # id, name, base fish (r1 b1 r2 g2 b2 b3 r3 g3), add tool, multiply tool, bird, junk, exchange
    dict(id="lake", name="Still Lake", base=["minnow", "perch", "carp", "tench", "bream", "pike", "koi", "trout"],
         tools=["worm", "rain", "heron", "boot"], exchange="reed", drain="plasticbag", water=0),
    dict(id="river", name="Rushing River", base=["dace", "gudgeon", "chub", "barbel", "grayling", "zander", "mahseer", "dorado"],
         tools=["mayfly", "eddy", "bear", "driftwood"], exchange="fishladder", drain="logjam", water=2),
    dict(id="sea", name="Open Sea", base=["sardine", "anchovy", "snapper", "yellowtail", "mackerel", "tuna", "marlin", "mahimahi"],
         tools=["coral", "lighthouse", "cormorant", "oilslick"], exchange="kelp", drain="jellyfish", water=1),
    dict(id="deep", name="The Abyss", base=["lanternfish", "hatchetfish", "sablefish", "roughy", "grenadier", "toothfish", "oarfish", "coelacanth"],
         tools=["glowjelly", "blacksmoker", "vampiresquid", "wreckage"], exchange="divingbell", drain="pressure", water=2),
]

NEW_SYMBOLS = (RIVER_BASE + RIVER_FISH + RIVER_GEAR + SEA_BASE + SEA_FISH + SEA_GEAR
               + DEEP_BASE + DEEP_FISH + DEEP_GEAR)

ROD_NEW = [
    dict(id="recast", name="Recast Rod", cost=5, art="fishing rod with circular arrows"),
    dict(id="swap", name="Swap Rod", cost=4, art="two crossed fishing rods"),
    dict(id="sweep", name="Sweep Rod", cost=4, art="fishing rod with a broom hook"),
    dict(id="clone", name="Mirror Rod", cost=8, art="fishing rod with a small mirror"),
]

# ---- preset challenges: a fixed water, level, seed and one twist for every tide ----------------
# Code version 5, location = index. Seeds come from find_seeds.py (the builder bot can win each one).
def challenge(name, spot, level, seed=0, **mod):
    return dict(name=name, spot=spot, level=level, seed=seed, mods=mod)


CHALLENGES = [
    challenge("Straight Shooter", 0, 0, 1000, lines="straight"),
    challenge("Slant Tide", 1, 0, 1100, lines="slant"),
    challenge("Three Rows", 0, 1, 1208, lines="rows"),
    challenge("Bare Hands", 1, 1, 1310, noRods=1),
    challenge("Empty Toolbox", 2, 0, 1413, noTools=1),
    challenge("Dry Pockets", 0, 2, 1504, noCoins=1),
    challenge("No Gifts", 2, 1, 1600, noDraft=1),
    challenge("Hollow Center", 1, 2, 1701, noCenter=1),
    challenge("Edge of the Pond", 3, 0, 1801, noCorners=1),
    challenge("Short Day", 0, 3, 1901, casts=-1),
    challenge("Red Tide", 2, 2, 2010, halve="red"),
    challenge("Strict Buyers", 3, 1, 2102, penalty=2),
    challenge("Price Ceiling", 1, 3, 2204, capPrice=10),
    challenge("Stunted Pond", 3, 2, 2308, noGrow=1),
    challenge("Toll Gate", 0, 4, 2402, tax=1),
    challenge("Spoiled Catch", 2, 3, 2510, rot=1),
    challenge("Shy School", 1, 4, 2600, loner=1),
    challenge("Tight Net", 3, 3, 2702, twoMost=1),
    challenge("Silent Charms", 2, 4, 2801, noCharms=1),
    challenge("The Gauntlet", 3, 5, 2900, casts=-1, noCorners=1, tax=1),
]
