"""212 charms: 95 rule charms plus species and gear talismans. Imported by make_rules_v4.py."""
from content4 import A


def C(i, name, rarity, art, *abilities, **flags):
    d = dict(id="c_" + i, name=name, rarity=rarity, cost=(0, 4, 6, 9)[rarity], art=art)
    if abilities:
        d["abilities"] = list(abilities)
    if flags:
        d["flags"] = flags
    return d


def color(c):
    return ["color", c]


ORIENT = (("row", "Banner", "a small flag"), ("col", "Mast", "a ship mast"), ("diag", "Kite", "a diamond kite"))
COLORS = (("red", "Red"), ("blue", "Blue"), ("gold", "Gold"))

GENERIC = [C(f"{c}_{o}", f"{n} {o_name}", 1, f"{c} {o_art}", A(price=4, cond=[o], to=color(c)))
           for c, n in COLORS for o, o_name, o_art in ORIENT]
GENERIC += [
    C("ruby", "Ruby Float", 2, "red gem fishing float", A(price=1, to=color("red"))),
    C("sapphire", "Sapphire Float", 2, "blue gem fishing float", A(price=1, to=color("blue"))),
    C("amber", "Amber Float", 2, "amber gem fishing float", A(price=2, to=color("gold"))),
    C("scoop", "Minnow Scoop", 1, "tiny wooden scoop net", A(price=2, to=["size", 1])),
    C("creel", "Wicker Creel", 1, "wicker fishing basket", A(price=2, to=["size", 2])),
    C("trophyhook", "Trophy Hook", 2, "large golden fish hook", A(price=3, to=["size", 3])),
    C("cornerstones", "Corner Stones", 1, "four stones in a square", A(price=3, to=["pos", "corner"])),
    C("bullseye", "Bullseye", 1, "red white target", A(price=5, to=["pos", "center"])),
    C("edgereeds", "Edge Reeds", 1, "row of green reeds", A(price=2, to=["pos", "edge"])),
    C("level", "Spirit Level", 1, "yellow spirit level tool", A(price=1, cond=["row"])),
    C("plumb", "Plumb Line", 1, "brass plumb bob on string", A(price=2, cond=["col"])),
    C("slant", "Slant Rule", 1, "wooden triangle ruler", A(price=2, cond=["diag"])),
    C("dawn", "Dawn Chorus", 2, "rising sun with a singing bird", A(times=2, cond=["first"])),
    C("lastlight", "Last Light", 2, "sunset over water", A(times=2, cond=["last"])),
    C("oddtackle", "Odd Tackle", 1, "red tackle box with number one", A(price=3, cond=["odd"])),
    C("evenkeel", "Even Keel", 1, "small wooden boat keel", A(price=3, cond=["even"])),
    C("fullhouse", "Full House", 1, "three fish cards", A(price=2, cond=["full"])),
    C("solitaire", "Solitaire", 2, "single playing card with a fish", A(times=3, cond=["lone"])),
    C("tricolor", "Tricolor Flag", 2, "flag with red blue gold stripes", A(coins=5, cond=["trio"])),
    C("ribbon", "Rainbow Ribbon", 2, "rainbow award ribbon", A(points=4, cond=["trio"])),
    C("redsash", "Red Sash", 1, "red silk sash", A(price=2, cond=["red"], to=color("red"))),
    C("bluesash", "Blue Sash", 1, "blue silk sash", A(price=2, cond=["blue"], to=color("blue"))),
    C("goldsash", "Gold Sash", 2, "gold silk sash", A(price=3, cond=["gold"], to=color("gold"))),
    C("matched", "Matched Set", 2, "three equal wooden blocks", A(price=3, cond=["samesize"])),
    C("twinhooks", "Twin Hooks", 2, "two linked fish hooks", A(price=4, cond=["pair"])),
    C("openwater", "Open Water", 1, "blue water ripple rings", A(price=2, per="water")),
    C("stillpool", "Still Pool", 1, "calm pond with lily pad", A(coins=2, cond=["water"])),
    C("toolbelt", "Tool Belt", 2, "leather tool belt", A(price=2, per="tool")),
    C("recycler", "Recycler", 1, "green recycle bin", A(coins=4, cond=["junk"])),
    C("ragpicker", "Ragpicker", 1, "patched cloth sack", A(price=3, cond=["junk"])),
    C("junkdiary", "Junk Diary", 1, "worn notebook with a boot", A(points=1, per="pond:junk/1")),
    C("filter", "Water Filter", 2, "blue water filter jar", noDrain=1),
    C("scarecrow", "Scarecrow", 2, "straw scarecrow", noBirds=1),
    C("redledger", "Red Ledger", 2, "red account book", A(price=1, per="basket:red/3")),
    C("blueledger", "Blue Ledger", 2, "blue account book", A(price=1, per="basket:blue/2")),
    C("goldledger", "Gold Ledger", 2, "golden account book", A(price=2, per="basket:gold/2")),
    C("bigtally", "Big Catch Tally", 2, "wooden tally board", A(price=2, per="basket:size3/2")),
    C("stringer", "Stringer", 2, "fish stringer with rope", A(points=1, per="basket:all/4")),
    C("cooler", "Cooler Box", 1, "blue ice cooler box", A(price=3, cond=["basketMin:5"])),
    C("traplog", "Trap Log", 1, "small log book with a net", A(coins=1, per="basket:size1/3")),
    C("smallpond", "Small Pond", 2, "tiny round pond", A(price=3, cond=["pondMax:15"])),
    C("teeming", "Teeming Waters", 3, "pond full of fish", A(times=2, cond=["pondMin:18"])),
    C("nursery", "Nursery", 2, "fish eggs in a jar", A(price=1, per="pond:fish/8")),
    C("shallows", "Clear Shallows", 1, "clear shallow water with pebbles", A(coins=3, cond=["pondMax:12"])),
    C("tincan", "Tin Can", 2, "tin can with coins", A(coins=1)),
    C("jackpot", "Jackpot Jar", 1, "glass jar full of coins", A(coins=2, cond=["full"])),
    C("piggy", "Piggy Float", 1, "piggy bank fishing float", A(coins=3, on="tide")),
    C("wallet", "Wallet", 1, "brown leather wallet", carry=5),
    C("deeppockets", "Deep Pockets", 2, "coat with big pockets", carry=12),
    C("haggler", "Haggler", 2, "handshake", discount=1),
    C("freereturn", "Free Return", 1, "fish jumping back to water", releaseFree=1),
    C("skipstone", "Skip Stone", 1, "flat skipping stone", skip=2),
    C("fishmonger", "Fishmonger", 2, "market fish stall", sale=1),
    C("tipjar", "Tip Jar", 2, "tip jar with a note", A(coins=2, per="order", on="tide")),
    C("thrift", "Thrift Net", 1, "patched old net", A(coins=4, cond=["coinsMax:2"])),
    C("banker", "Banker", 2, "banker top hat", A(price=2, cond=["coinsMin:8"])),
    C("gullbounty", "Gull Bounty", 1, "gull feather with coin", birdCoins=3),
    C("chestpolish", "Chest Polisher", 1, "polished treasure key", chestCoins=4),
    C("widenet", "Wide Net", 3, "wide fishing net", offer=1),
    C("secondlook", "Second Look", 2, "magnifying glass", redraw=1),
    C("shelf", "Extra Shelf", 1, "wooden shop shelf", shopStock=2),
    C("bracelet", "Charm Bracelet", 2, "silver charm bracelet", charmOffer=1),
    C("schoolbell", "School Master", 1, "brass school bell", pack=1),
    C("luckytwins", "Lucky Twins", 3, "two identical lucky cats", copy=30),
    C("overtime", "Overtime", 3, "moon and clock", finalCast=1),
    C("sharktooth", "Shark Tooth", 2, "white shark tooth necklace", predator=1),
    C("owleye", "Owl Eye", 1, "big owl eye", predatorCoins=6),
    C("hawkhood", "Hawk Hood", 1, "falconry hood", birdShy=1),
    C("falcon", "Falcon Glove", 2, "leather falconry glove", birdPoints=3),
    C("nestegg", "Nest Egg", 2, "bird nest with golden egg", birdFry=1),
    C("talons", "Keen Talons", 3, "sharp bird talons", birdTwice=1, birdCoins=2),
    C("redstamp", "Red Stamp", 1, "red wax stamp", orderRed=6),
    C("bluestamp", "Blue Stamp", 1, "blue wax stamp", orderBlue=6),
    C("goldstamp", "Gold Stamp", 2, "golden wax stamp", orderGold=10),
    C("sizeseal", "Size Seal", 1, "ruler seal", orderSize=6),
    C("twinseal", "Twin Seal", 2, "two fish seal", orderPair=10),
    C("silkgloves", "Silk Gloves", 1, "white silk gloves", penalty=2),
    C("express", "Express Slip", 1, "delivery slip with wings", expressBonus=6),
    C("perfect", "Perfect Delivery", 2, "gift box with bow", perfectBonus=15),
    C("doubleentry", "Double Entry", 1, "open ledger with two coins", orderCoins=2),
    C("scorecard", "Scorecard", 2, "scorecard with pencil", A(points=2, per="big")),
    C("blueribbon", "Blue Ribbon", 2, "blue first prize ribbon", A(points=1, per="blue")),
    C("goldmedal", "Gold Medal", 1, "gold medal", A(points=2, cond=["full"])),
    C("redbadge", "Red Badge", 2, "red round badge", A(points=1, per="red")),
    C("tidetrophy", "Tide Trophy", 2, "silver trophy cup", tidePoints=5),
    C("diary", "Angler's Diary", 2, "leather diary with bookmark", A(points=1, per="basket:species/3")),
]

# species talismans: one effect style per species so each species grows its own build
STYLE = {
    "P": ("Idol", "small stone idol of a {}", lambda k: A(price=6, cond=["has:" + k], to=["kind", k])),
    "S": ("Bell", "brass bell engraved with a {}", lambda k: A(price=3, per="same", to=["kind", k])),
    "C": ("Coin", "gold coin stamped with a {}", lambda k: A(coins=3, cond=["has:" + k])),
    "Q": ("Medal", "bronze medal showing a {}", lambda k: A(points=3, cond=["has:" + k])),
    "D": ("Slant", "slanted wooden sign with a {}", lambda k: A(times=2, cond=["has:" + k, "diag"], to=["kind", k])),
    "R": ("Lintel", "horizontal carved plank with a {}", lambda k: A(times=2, cond=["has:" + k, "row"], to=["kind", k])),
    "F": ("Sunrise", "sunrise postcard with a {}", lambda k: A(times=3, cond=["first"], to=["kind", k])),
    "L": ("Sunset", "sunset postcard with a {}", lambda k: A(times=3, cond=["last"], to=["kind", k])),
    "B": ("Roe", "jar of roe with a {} label", lambda k: A(spawn=[k, 0.3], cond=["has:" + k])),
    "G": ("Tonic", "potion bottle with a {} label", lambda k: A(grow=1, price=2, to=["kind", k])),
    "W": ("Tide Stone", "wet round stone carved with a {}", lambda k: A(price=3, per="water", to=["kind", k])),
    "T": ("Toolkit", "small toolbox with a {} sticker", lambda k: A(price=4, per="tool", to=["kind", k])),
    "M": ("Palette", "paint palette with a {}", lambda k: A(times=2, cond=["mono"], to=["kind", k])),
    "V": ("Crown", "tiny crown with a {} charm", lambda k: A(times=3, cond=["lone"], to=["kind", k])),
}

SPECIES = {  # 20 per spot, styles spread evenly
    "lake": [("minnow", "Minnow", "S"), ("carp", "Carp", "P"), ("koi", "Koi", "Q"), ("perch", "Perch", "S"),
             ("bream", "Bream", "R"), ("pike", "Pike", "D"), ("tench", "Tench", "C"), ("trout", "Trout", "L"),
             ("whitebait", "Whitebait", "M"), ("bitterling", "Bitterling", "B"), ("redtail", "Redtail", "F"),
             ("bluegill", "Bluegill", "T"), ("catfish", "Catfish", "P"), ("crucian", "Crucian", "B"),
             ("tilapia", "Tilapia", "Q"), ("sturgeon", "Sturgeon", "G"), ("mudskipper", "Mudskipper", "C"),
             ("gar", "Gar", "C"), ("lakebass", "Lake Lord", "V"), ("rainbow", "Rainbow Carp", "R")],
    "river": [("dace", "Dace", "S"), ("gudgeon", "Gudgeon", "M"), ("chub", "Chub", "P"), ("barbel", "Barbel", "C"),
              ("grayling", "Grayling", "R"), ("zander", "Zander", "D"), ("mahseer", "Mahseer", "Q"),
              ("dorado", "Dorado", "L"), ("salmon", "Salmon", "F"), ("sockeye", "Sockeye", "D"),
              ("rainbowtrout", "Rainbow Trout", "R"), ("browntrout", "Brown Trout", "Q"), ("roach", "Roach", "G"),
              ("loach", "Loach", "W"), ("eel", "Eel", "D"), ("sterlet", "Sterlet", "C"), ("wels", "Wels", "T"),
              ("ayu", "Ayu", "F"), ("masu", "Masu", "S"), ("arapaima", "Arapaima", "V")],
    "sea": [("sardine", "Sardine", "S"), ("anchovy", "Anchovy", "M"), ("snapper", "Snapper", "Q"),
            ("yellowtail", "Yellowtail", "P"), ("mackerel", "Mackerel", "R"), ("tuna", "Tuna", "C"),
            ("marlin", "Marlin", "D"), ("mahimahi", "Mahi", "L"), ("herring", "Herring", "B"),
            ("clownfish", "Clownfish", "G"), ("parrotfish", "Parrotfish", "F"), ("flyingfish", "Flying Fish", "T"),
            ("pufferfish", "Puffer", "V"), ("halibut", "Halibut", "W"), ("cod", "Cod", "Q"),
            ("swordfish", "Swordfish", "P"), ("sailfish", "Sailfish", "L"), ("seahorse", "Seahorse", "C"),
            ("shark", "Reef Shark", "D"), ("sunfish", "Sunfish", "V")],
    "deep": [("lanternfish", "Lanternfish", "S"), ("hatchetfish", "Hatchet", "M"), ("sablefish", "Sable", "P"),
             ("roughy", "Roughy", "C"), ("grenadier", "Grenadier", "R"), ("toothfish", "Toothfish", "D"),
             ("oarfish", "Oarfish", "Q"), ("coelacanth", "Coelacanth", "L"), ("anglerfish", "Angler", "W"),
             ("viperfish", "Viper", "G"), ("dragonfish", "Dragonfish", "W"), ("barreleye", "Barreleye", "P"),
             ("blobfish", "Blobfish", "V"), ("snailfish", "Snailfish", "T"), ("tripodfish", "Tripod", "R"),
             ("lumpsucker", "Lumpsucker", "B"), ("seadevil", "Sea Devil", "Q"), ("ghostshark", "Ghost Shark", "C"),
             ("goblinshark", "Goblin Shark", "P"), ("megalodon", "Megalodon", "V")],
}

SPECIES_CHARMS = [
    C(f"t_{key}", f"{name} {STYLE[s][0]}", 2 if s in "DRFLV" else 1, STYLE[s][1].format(name.lower()), STYLE[s][2](key))
    for spot in SPECIES.values() for key, name, s in spot
]

# gear talismans make a chosen tool much better (37)
GSTYLE = {
    "c": ("Case", "small leather case holding a {}", lambda k: A(coins=2, cond=["has:" + k])),
    "q": ("Ribbon", "award ribbon with a {}", lambda k: A(points=2, cond=["has:" + k])),
    "a": ("Oil", "oil bottle with a {} label", lambda k: A(price=2, cond=["has:" + k])),
    "g": ("Grease", "tin of grease with a {} label", lambda k: A(grow=1, cond=["has:" + k])),
    "x": ("Prism", "glass prism reflecting a {}", lambda k: A(times=2, cond=["has:" + k, "diag"])),
}

GEAR = [
    ("worm", "Worm", "a"), ("paste", "Bait", "c"), ("rain", "Rain", "q"), ("redlure", "Spinner", "g"),
    ("nightlamp", "Lamp", "q"), ("turtle", "Turtle", "a"), ("bobberdice", "Dice", "x"), ("arrow", "Arrow", "c"),
    ("bottle", "Bottle", "q"), ("mayfly", "Mayfly", "c"), ("dragonfly", "Dragonfly", "a"), ("spinner", "Lure", "g"),
    ("eddy", "Eddy", "c"), ("waterfall", "Falls", "q"), ("waterwheel", "Wheel", "a"), ("beaver", "Beaver", "x"),
    ("crayfish", "Crayfish", "a"), ("stepstone", "Stepping Stone", "c"), ("weir", "Weir", "g"),
    ("riverlamp", "River Lantern", "q"), ("lighthouse", "Lighthouse", "c"), ("buoy", "Buoy", "q"),
    ("anchor", "Anchor", "g"), ("coral", "Coral", "c"), ("dolphin", "Dolphin", "a"), ("crab", "Crab", "x"),
    ("octopus", "Octopus", "c"), ("tidemoon", "Moon", "c"), ("blacksmoker", "Smoker", "c"),
    ("deeplantern", "Diver", "q"), ("sonar", "Sonar", "g"), ("seacucumber", "Cucumber", "a"),
    ("marinesnow", "Snow", "c"), ("whalefall", "Whale", "q"), ("glowjelly", "Jelly", "c"),
    ("abyssdice", "Abyss", "x"), ("lobsterpot", "Lobster", "q"),
]

GEAR_CHARMS = [C(f"g_{key}", f"{name} {GSTYLE[s][0]}", 2 if s == "x" else 1, GSTYLE[s][1].format(name.lower()),
                 GSTYLE[s][2](key)) for key, name, s in GEAR]

CHARMS = GENERIC + SPECIES_CHARMS + GEAR_CHARMS
