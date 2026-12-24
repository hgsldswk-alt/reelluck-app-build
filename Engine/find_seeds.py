"""Pick a seed for every preset challenge that the builder bot can win, and report how hard each one is.

python -X utf8 -B find_seeds.py
"""
from functools import lru_cache
from multiprocessing import Pool

import sim4

gains = lru_cache(maxsize=None)(sim4.cached_gains)


def run(args):
    n, seed, skip_at = args
    c = sim4.DATA["challenges"][n]
    c["seed"] = seed
    gain, charm_gain, _ = gains()
    g, _ = sim4.play(c["spot"], seed, gain, charm_gain, skip_at, c["level"], game=sim4.challenge(n))
    return g.phase == "won"


def main():
    with Pool(8) as pool:
        for n, c in enumerate(sim4.DATA["challenges"]):
            seeds = range(1000 + n * 100, 1100 + n * 100)
            picky = pool.map(run, [(n, s, 2.0) for s in seeds], chunksize=4)
            greedy = pool.map(run, [(n, s, float("-inf")) for s in seeds], chunksize=4)
            # A board the careful bot wins but the take-everything bot loses asks for some thought.
            pick = next((s for s, p, q in zip(seeds, picky, greedy) if p and not q), None)
            pick = pick or next((s for s, p in zip(seeds, picky) if p), None)
            print(f"{n + 1:2} {c['name']:18} picky {sum(picky)}% greedy {sum(greedy)}% seed {pick}", flush=True)


if __name__ == "__main__":
    main()
