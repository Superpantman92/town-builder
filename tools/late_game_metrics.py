#!/usr/bin/env python3
"""Issue #195: late-game metrics from a playtest JSON (tools/playtest.sh).

  python3 tools/late_game_metrics.py report.json [--from-min 30]

A match is *flat* when, from --from-min on, the crown leader never changes
and the crowns of all lords move by at most 3 in total (sum of |delta|
between samples). Prints winners, average length, flat count and the
late-game movement per match.
"""
import json
import sys


def leader(crowns):
    if not crowns:
        return ""
    return max(sorted(crowns), key=lambda o: crowns[o])


def main():
    args = sys.argv[1:]
    start = 30.0
    if "--from-min" in args:
        i = args.index("--from-min")
        start = float(args[i + 1])
        del args[i:i + 2]
    data = json.load(open(args[0]))
    runs = data["runs"]
    flat = 0
    winners = {}
    lengths = []
    moves_all = []
    swaps_all = []
    late_runs = 0
    static = 0
    for r in runs:
        s = r.get("summary", {})
        arc = s.get("arc", {})
        w = arc.get("crown_winner", s.get("winner", ""))
        winners[w] = winners.get(w, 0) + 1
        lengths.append(float(r.get("duration_s", 0)) / 60.0)
        samples = [x for x in r.get("samples", []) if float(x["t"]) >= start * 60.0 and x.get("crowns")]
        if len(samples) < 2:
            continue
        late_runs += 1
        moves = 0
        swaps = 0
        prev = samples[0]["crowns"]
        lead = leader(prev)
        for x in samples[1:]:
            c = x["crowns"]
            for o in set(c) | set(prev):
                moves += abs(int(c.get(o, 0)) - int(prev.get(o, 0)))
            nl = leader(c)
            if nl != lead:
                swaps += 1
                lead = nl
            prev = c
        moves_all.append(moves)
        swaps_all.append(swaps)
        if swaps == 0 and moves <= 3:
            flat += 1
        if swaps == 0:
            static += 1
    n = len(runs)
    print("matches %d, avg length %.1f min" % (n, sum(lengths) / max(n, 1)))
    print("winners " + ", ".join("%s %d" % (k, v) for k, v in sorted(winners.items())))
    print("late (>= %.0f min) matches %d: flat %d, avg crown moves %.1f, avg lead changes %.2f, no lead change %d" % (
        start, late_runs, flat, sum(moves_all) / max(late_runs, 1), sum(swaps_all) / max(late_runs, 1), static))
    reasons = {}
    for r in runs:
        reason = r.get("summary", {}).get("arc", {}).get("reason", "")
        reasons[reason] = reasons.get(reason, 0) + 1
    print("reasons " + ", ".join("%s %d" % (k, v) for k, v in sorted(reasons.items())))
    late = [r.get("summary", {}).get("arc", {}).get("late_game", {}) for r in runs]
    late = [x for x in late if x]
    if late:
        keys = {}
        for x in late:
            for k, v in x.items():
                if isinstance(v, (int, float)):
                    keys[k] = keys.get(k, 0) + v
        print("late game totals " + ", ".join("%s %s" % (k, v) for k, v in sorted(keys.items())))


if __name__ == "__main__":
    main()
