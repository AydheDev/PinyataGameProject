# M03.2 preserved reference

The four files in this directory are the **pre-calibration reference**. The original Lead ran 24 scripted Main scenes on Godot 4.8 Stable, with no retries. They are local simulations, with no owner playtests mixed in.

| Evidence | Meaning |
| --- | --- |
| [runs.csv](runs.csv) | One row per independent run, with rounded figures for quick comparison |
| [runs.zip](runs.zip) | Full JSONL streams including tuning, starts, contacts, samples, levels, picks and terminal records |
| [tuning.json](tuning.json) | Reference settings under tuning ID `1434aaeb2688b93e` |
| [equivalence.txt](equivalence.txt) | Original six recording-on/off pairs, before integration |

Original instrumented build `M03.2-730f97b9b034a3d2`, protocol `main-60-v1`, 60 Hz. The original Git revision and trees are in the [history guide](../README.md). The archived mix was constant at 40/47/13 bird/donkey/turtle, with a 7.35 s nominal crossing, a 160 XP opening threshold and the previous capped XP curve.

## What the reference measured

All 24 runs depleted before 300 active seconds. No run escaped observation through a cutoff. There were 8,392 entry kills among 8,611 animal kills (97.5%) and zero animal escapes. These runs mainly measure the effect of rising consumption and candy income. They provide little evidence about mistakes near the belt exit.

| Aim and tap proxy | First offered card, mean seconds | Power priority, mean seconds |
| --- | ---: | ---: |
| Casual | 242.51 | 152.10 |
| Competent | 240.92 | 156.12 |
| Expert | 244.77 | 165.50 |

The first card path averaged 242.73 s, the power path 157.91 s across 12 runs each. The reference has 10,701 swings, including 355 late upgrades. It has 304 level earns and 251 picks. Of 39 successful bonus rolls, 31 produced an available choice. Eight came after the legal pool was exhausted.

## Reproduce the comparison

Use the PowerShell setup in the [history guide](../README.md). All commands assume the active nested project as working directory.

```powershell
& $godot --headless --path . --fixed-fps 60 --script res://tests/diagnostics/check_reference.gd
& $godot --headless --path . --script $history -- --source=scripted --archive=res://docs/diagnostics/baseline/runs.zip --export=archived-01.json
$runner = 'res://tests/diagnostics/baseline.gd'
& $godot --headless --path . --fixed-fps 60 --script $runner -- --preset=reference --policy=competent --perks=first --seed=723 --batch=restore-01
```

The archive check verifies all four SHA-256 digests, the ZIP's 24 unique combinations, stored tuning fields against the current reference preset, CSV identity and selected totals, event reconciliation and protocol. The rebuilt reference has a different build and tuning fingerprint because it now records the encounter preset, both combat resources, hit-stop, physics rate and curve metadata. The restored 723 competent/first run reproduced the archived 234.926 s depletion, 14,002 XP, 432 kills, zero escapes, final perk ranks, totals and all 30 s buckets. Reproducing one scene is a compatibility check. The preserved matrix remains the comparison source.

## Protocol

Each independent scene gets one of 723, 2026, 5014 and 119 before setup. The runner calls the live aim projection, primary press/release handler and selection signal. The real bat, movement, timing windows, hit-stop, production and choices keep advancing under Main. It runs until the first loss or the configured active-time limit, normally 600 seconds. A cutoff before 300 seconds cannot be counted as a death or as survival to five minutes. Report both the observation limit and denominator.

- **Casual** aims at the oldest target every 480 ms with deterministic lateral and depth errors. Two of ten swings get an in-window tap and a third gets an early attempt.
- **Competent** updates every 200 ms, leads the oldest target and adds a small lateral error. Seven of ten swings target the early window, one targets the late window.
- **Expert** updates every 100 ms, scores clusters with a depth preference and tries to time every swing.
- **First** takes the first offered legal card. **Power** takes the first available from Anvil, Earthquake, Drum Roll, Heavy Hitter, Long Barrel, Quick Hands, Sweet Tooth and Jackpot, falling back to the first card.

These proxies know game state and choose cards immediately. They model different input patterns. They do not measure human reaction time, touchscreen feel or enjoyment. Keep protocol, seed, policy and path matched when comparing revisions. Never replace this archive with a rerun. The adjacent `.gdignore` keeps Godot from treating the report CSV as localization input.
