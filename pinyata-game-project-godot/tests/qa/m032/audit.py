"""Reconcile raw streams and compare matched protocol runs."""
import csv
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median
from zipfile import ZipFile, ZIP_DEFLATED

qa = Path("docs/qa/m032")
playtests = qa / "runtime/Godot/app_userdata/PinyataGame/playtests/v1"


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def audit(path):
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8-sig").splitlines()]
    header, end = rows[0], rows[-1]
    assert header["event"] == "start" and end["event"] == "end"
    events = defaultdict(list)
    for row in rows[1:-1]:
        events[row["event"]].append(row)

    swings = events["swing"]
    assert [s["id"] for s in swings] == list(range(1, end["swings"] + 1))
    kills = [(s["t"], h) for s in swings for h in s["hits"] if h["kill"]]
    assert len({h["id"] for _, h in kills}) == len(kills)
    animals = [(t, h) for t, h in kills if h["kind"] != "positive"]
    exits = [e for e in events["escape"] if e["kind"] != "positive"]
    assert len(animals) == end["kills"] and len(exits) == end["escapes"]
    assert {e["id"] for e in exits} == {e["id"] for e in events["theft"]}
    assert not {h["id"] for _, h in kills} & {e["id"] for e in events["escape"]}
    earned = sum(c["points"] for c in events["credit"])
    assert earned == end["xp"]
    assert earned - sum(e["score_loss"] for e in events["theft"]) == end["score"]
    rules = header["tuning"]["survival"]
    quota = rules["capacity"] * rules["start_fraction"]
    quota += sum(c["refill"] for c in events["credit"])
    quota -= sum(e["quota_loss"] for e in events["theft"])
    quota -= sum(s["drain"] + s["burn"] for s in events["sample"])
    assert abs(quota - end["quota"]) < .001
    assert abs(sum(s["dt"] for s in events["sample"]) - end["t"]) < .0001

    def phase(t):
        t = round(t, 9)
        return "opening" if t < 30 else "middle" if t < 90 else "late"

    for name in ["opening", "middle", "late"]:
        bucket = end["belt"]["phases"][name]
        hits = [h["belt_pct"] for t, h in animals if phase(t) == name]
        assert len(hits) == bucket["kills"]
        assert sum(phase(e["t"]) == name for e in exits) == bucket["escapes"]
        if hits:
            assert abs(sum(hits) / len(hits) - bucket["mean_pct"]) < 1e-6
    return header, end, events


def equivalent(left, right):
    # Godot parses and serializes JSON floating-point data on export.
    if isinstance(left, dict) and isinstance(right, dict):
        return left.keys() == right.keys() and all(equivalent(left[k],right[k]) for k in left)
    if isinstance(left, list) and isinstance(right, list):
        return len(left) == len(right) and all(equivalent(a,b) for a,b in zip(left,right))
    if isinstance(left, float) and isinstance(right, float):
        return abs(left-right) <= 1e-9
    return left == right


def key(run):
    return tuple(run[field] for field in ["protocol", "seed", "policy", "perks"])


def show(label, runs):
    times = [run["end"]["t"] for run in runs]
    deaths = Counter(run["end"]["reason"] for run in runs)
    tot = lambda field: sum(run["total"][field] for run in runs)
    zone = [sum(run["total"]["belt"][i] for run in runs) for i in range(3)]
    xp_intervals = [level["interval_s"] for run in runs for level in run["levels"] if level["interval_s"] > 0]
    level_first = [run["levels"][0]["t"] for run in runs if run["levels"]]
    counts = [run["total"]["choices"] for run in runs]
    print(label, f"active={min(times):.2f}/{median(times):.2f}/{max(times):.2f}",
          f"300={sum(t >= 299.999 for t in times)}/{len(runs)} 600={sum(t >= 599.999 for t in times)}/{len(runs)}",
          dict(deaths), f"first_lvl={median(level_first):.2f} median_lvl_interval={median(xp_intervals):.2f}",
          f"picks={min(counts)}-{max(counts)} entry={100*zone[0]/sum(zone):.1f}%",
          f"esc={tot('escapes')} od_s={tot('od_s'):.1f} uptime={100*tot('od_s')/sum(times):.1f}%",
          f"useful/s={tot('useful')/sum(times):.2f}")
    phases = [("opening", 0), ("middle", 30), ("late", 90)]
    for phase, _ in phases:
        groups = [run["end"]["belt"]["phases"][phase] for run in runs]
        kills = sum(g["kills"] for g in groups)
        if kills:
            mean = sum(g["kills"] * (g["mean_pct"] or 0) for g in groups) / kills
            print(f"  {phase} kills={kills} mean_pct={mean:.1f} escapes={sum(g['escapes'] for g in groups)}")


if __name__ == "__main__":
    _, end, e = audit(qa/"fixture.jsonl")
    _, theft_end, theft_events = audit(qa/"fixture-theft.jsonl")
    assert theft_end["reason"] == "theft" and theft_end["quota"] == 0
    assert theft_end["escapes"] == len(theft_events["theft"]) == 12
    printed = load(qa/"fixture-export.json")["runs"][0]
    assert printed["end"] == end
    assert (end["swings"], end["kills"], end["escapes"], end["xp"], end["score"]) == (5, 5, 3, 320, 290)
    assert printed["total"]["late"] == 1 and printed["total"]["timed"] == 3
    assert printed["total"]["misses"] == 2 and printed["total"]["burn"] > 0
    assert e["swing"][-1]["open_at_exit"] and e["swing"][-1]["hits"] == []
    assert e["level"][0]["t"] == e["choice"][0]["t"]
    assert e["choice"][0]["wall"] > e["level"][0]["wall"]
    assert all(printed["interruption_wall_s"][reason] > 0 for reason in ["pause","choice","hit_stop"])
    print("Fixture matches export and live events", printed["interruption_wall_s"], "burn", printed["total"]["burn"])
    if "--matrix" not in sys.argv:
        sys.exit(0)
    old = {key(run): run for run in load(playtests/"exports/qa-reference.json")["runs"]}
    new = {key(run): run for run in load(playtests/"exports/qa-candidate-complete.json")["runs"]}
    assert len(old) == 24 and old.keys() == new.keys()
    raw_by_key = {}
    for path in sorted((playtests/"scripted/qa-matrix-01").glob("*.jsonl")):
        header, end, events = audit(path)
        raw_by_key[key(header)] = events
        assert equivalent(new[key(header)]["end"], end), key(header)
    assert raw_by_key.keys() == new.keys()
    total_kills = sum(r["end"]["kills"] for r in new.values())
    for group_key, events in raw_by_key.items():
        run = new[group_key]
        drives = sum(r["duration_s"] for kind in ["od_end","od_cut"] for r in events[kind])
        assert abs(drives - run["total"]["od_s"]) < 0.0001
    print("Collected animal kills", total_kills)
    for name, group in [("reference", old), ("candidate", new)]:
        print(name, "phase spawn mix (natural animal births)")
        for phase, start, stop in [("opening",0,30),("middle",30,90),("late",90,600)]:
            counts = Counter()
            seconds = 0
            hp = 0
            for run in group.values():
                for b in run["buckets"]:
                    if start <= b["from_s"] < stop:
                        seconds += b["seconds"]
                        hp += (b["avg_hp"] or 0)*b["seconds"]
                        for k,kinds in b["by_kind"].items():
                            if k != "positive":
                                counts[k] += kinds["spawns"]
            print(phase, dict(counts), f"arrivals/s={counts.total()/seconds:.2f} avg_active_hp={hp/seconds:.2f}")
    for policy in ["casual", "competent", "expert"]:
        for name, data in [("reference", old), ("candidate", new)]:
            windows = [r["buckets"][0] for r in data.values() if r["policy"] == policy]
            kills = [sum(b["belt"][i] for b in windows) for i in range(3)]
            print("opening", policy, name, "kill zones", kills, "escapes", sum(b["escapes"] for b in windows))
    for name, data in [("candidate", raw_by_key)]:
        path, at = max(((k, s) for k,e in data.items() for s in e["swing"]),key=lambda ks:ks[1]["max_damage"])
        ranked = new[path]
        cards = [c["id"] for c in ranked["choices"] if c["t"] <= at["t"]]
        print(name,"peak centre damage",path,at["t"],at["max_damage"],"timed",at["timed"],"cards",cards)
    with ZipFile(qa/"candidate-streams.zip", "w", ZIP_DEFLATED) as archive:
        for path in sorted((playtests/"scripted/qa-matrix-01").glob("*.jsonl")):
            archive.write(path,path.name)
    print("24 candidate streams reconciled with export and paired archive")
    for policy in ["casual", "competent", "expert"]:
        for perks in ["first", "power"]:
            for version, data in [("reference", old), ("candidate", new)]:
                runs = [r for r in data.values() if r["policy"] == policy and r["perks"] == perks]
                show(f"{version} {policy}/{perks}", runs)
    with (qa/"comparison.csv").open("w", newline="") as file:
        writer = csv.writer(file)
        writer.writerow(["seed","policy","perks","reference_s","candidate_s","candidate_reason","first_level_s",
                         "candidate_picks","kills","escapes","od_s","peak_centre_hp","refill_270_300",
                         "drain_270_300","burn_270_300","theft_270_300","quota_300"])
        for k, run in sorted(new.items()):
            e = raw_by_key[k]
            bucket = next((b for b in run["buckets"] if b["from_s"] == 270), {})
            quota = next((s["quota"] for s in e["sample"] if abs(s["t"]-300)<1e-6), None)
            writer.writerow([run["seed"],run["policy"],run["perks"],old[k]["end"]["t"],run["end"]["t"],
                             run["end"]["reason"],run["levels"][0]["t"] if run["levels"] else None,
                             len(run["choices"]),run["end"]["kills"],run["end"]["escapes"],run["total"]["od_s"],
                             max(s["max_damage"] for s in e["swing"]),
                             *[bucket.get(field) for field in ["refill","drain","burn","theft"]],quota])




