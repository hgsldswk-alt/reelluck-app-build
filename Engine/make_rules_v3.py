"""Build Sources/ReelLuckEngine/Rules_v3.json from the v2 rules plus the lake draft (step 1 of build/v3移植计划.md).
Rules.json (v2) is left untouched so v2 challenge codes stay playable.
python -X utf8 -B make_rules_v3.py"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "Sources/ReelLuckEngine"
v2 = json.loads((SRC / "Rules.json").read_text(encoding="utf-8"))
draft = json.loads((ROOT / "content_lake_draft.json").read_text(encoding="utf-8"))

v3 = dict(v2)
v3["version"] = 3
v3["casts"] = 4
v3["draftOffer"] = 3          # pieces shown after every collect; the player takes one or skips
known = {s["id"] for s in v2["symbols"]}
added = [s for s in draft["symbols"] if s["id"] not in known]
v3["symbols"] = v2["symbols"] + added
# offered in the 1-of-3 pick: anything with a price (the plastic bag only comes out of the wreck chest);
# unique pieces are offered only while the player has none
v3["draftPool"] = [s["id"] for s in added if "cost" in s]
v3["specials"] = v2["specials"] + [s["id"] for s in added if "cost" in s and not s.get("unique")]

ids = [s["id"] for s in v3["symbols"]]
assert len(ids) == len(set(ids)), "duplicate symbol id"
assert len(ids) == 40, len(ids)
for s in added:
    for ref in (s.get("spawn") or [None])[:1] + (s.get("fry") or []):
        assert ref is None or ref in ids, (s["id"], ref)

out = SRC / "Rules_v3.json"
out.write_text(json.dumps(v3, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
print(out, "symbols", len(ids), "draftPool", len(v3["draftPool"]), "specials", len(v3["specials"]))
