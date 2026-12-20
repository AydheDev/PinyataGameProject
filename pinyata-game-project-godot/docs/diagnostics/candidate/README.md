# M03.2 candidate for independent QA

Open the [active project](../../../project.godot) in Godot 4.8 Stable and press **F5**. **F1** should show `Recording manual` and tuning `86084ccebde94f15`. This is a playtest candidate. QA owns the full 24-run comparison.

| Identifier | Value |
| --- | --- |
| Build | `M03.2-95ee282033e8359c` |
| Tuning | `86084ccebde94f15` |
| Protocol | `main-60-v1`, Godot `4.8.stable.official.6b1d9928d`, 60 physics ticks/s |
| Evidence | [Effective settings](settings.json) · [Six pilot streams](pilot.zip) · [Recording pairs](equivalence.txt) · [Archived comparison](../baseline/README.md) |

## How the candidate was selected

The design assumption is that positioning should matter, upgrades should remain valuable and a reasonably accurate run should have a chance of reaching five active minutes. Five minutes is a comparison point. No timer ends the game. The controls, beat-triggered Smash bonus, one-tap picker, theft and retained XP, single hit-stop and Overdrive rules remain in place.

The initial combined branches still cleared virtually everything at entry for the competent and expert pilots. A 5.2 m/s trial ended both casual seed 723 paths at 16.38 s. Raising density alone let strong builds turn more arrivals into more candy and long Overdrive periods. A 12 m crossing at 3 m/s with a 0.65 s beat and 9 HP turtles gave more travel but only **2 of 8** casual openings reached 90 s. The selected combination gave **5 of 8**. The [opening runs](opening.zip) and [shorter alternative](shorter-opening.zip) use the same four seeds and both card paths. They are separate tests with a 90 s cutoff, and overlap the long pilot. Never pool them as independent observations.

The final settings use a 12 m wide, 13.5 m long belt at 3 m/s, or 4.5 s nominal travel. The base interval is 0.82 s before pacing, cluster chance 45%, swing period 0.61 s, tracking response 0.10 s and animal base HP 0.5/3.25/8. This leaves donkeys above ordinary centre damage, keeps the bird rule and gives turtles a larger role as their share rises. The staged mix goes from 40/47/13 to 32/48/20 and 25/45/30, in bird/donkey/turtle order. Only the three implemented animal profiles are enabled.

Sweet Tooth adds 10% per rank in the candidate and 20% in the archived deck. This reduces the income advantage when the player already clears the belt. The Systems branch supplies the new experience curve, reduced Earthquake and Drum Roll peaks and normal drain of 9 + 0.09t + 0.00034t² candy/s. Demand at 300 active seconds is 66.6 candy/s before Overdrive. XP and score diverge on theft. Successful bonus rolls can outnumber offers once legal cards run out.

## Six matched pilot runs

These are deterministic input proxies. First picks the first offered card and Power follows the documented damage-first priority. Limit 390 active seconds with no retries. A cutoff means still alive. Each policy has only one seed in this table, so differences between policies also reflect seed differences.

| Proxy, seed | Path | Old death (s) | Candidate (s) | First level (s), old → new | End level / picks | Entry / middle / exit kills | Escapes |
| --- | --- | ---: | --- | --- | --- | --- | ---: |
| Casual 723 | First | 232.29 | 85.05 depletion | 13.00 → 15.87 | 4 / 3 | 12 / 50 / 16 | 14 |
| Casual 723 | Power | 162.07 | 390 cutoff | 13.00 → 15.87 | 10 / 11 | 578 / 267 / 0 | 0 |
| Competent 2026 | First | 243.77 | 390 cutoff | 11.88 → 14.03 | 11 / 12 | 822 / 56 / 0 | 0 |
| Competent 2026 | Power | 167.80 | 390 cutoff | 11.88 → 14.03 | 10 / 12 | 828 / 34 / 0 | 0 |
| Expert 5014 | First | 256.86 | 390 cutoff | 10.18 → 11.60 | 11 / 12 | 791 / 81 / 0 | 0 |
| Expert 5014 | Power | 138.99 | 382.21 depletion | 10.18 → 11.60 | 10 / 12 | 784 / 44 / 0 | 0 |

Entry kills fell from 2,102/2,146 (97.9%) to 3,815/4,363 (87.4%) across the matched set. Run lengths differ, so this is a pooled share over each observed lifetime. Five of six reached 300 s, compared with zero in those same reference cases. The power path is now viable for the casual proxy. **The remaining imbalance is substantial.** All 14 escapes came from the casual first-card run. The competent and expert pilots still kill at least 90% of animals near entry, while three of four casual first-card openings ended before 90 s. Do not infer an overall win rate, an optimal build or human difficulty from these runs.

### Candy during active seconds 270–300

Values are rounded independently. Refill is after caps and Overdrive discounts. No theft occurred in this window. The casual first-card run had already ended.

| Surviving proxy | Actual refill | Normal drain | Overdrive burn | Reserve at 300 s |
| --- | ---: | ---: | ---: | ---: |
| Casual Power | 2,030 | 1,478 | 564 | 134 |
| Competent First | 2,247 | 1,035 | 1,216 | 157 |
| Competent Power | 2,143 | 1,442 | 623 | 259 |
| Expert First | 2,238 | 1,146 | 1,056 | 211 |
| Expert Power | 2,037 | 1,590 | 400 | 159 |

## Reproduce and compare

Use the PowerShell setup in the [history guide](../README.md). Choose a fresh batch name and export name each time. The runner rejects identity mismatches before simulating. No preset writes to preloaded resources.

```powershell
$runner = 'res://tests/diagnostics/baseline.gd'
& $godot --headless --path . --fixed-fps 60 --script res://tests/diagnostics/check_reference.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/diagnostics/check_history.gd
& $godot --headless --path . --fixed-fps 60 --script $runner -- --preset=candidate --pilot --seconds=390 --batch=pilot-01 --expect=86084ccebde94f15 --expect-build=M03.2-95ee282033e8359c
& $godot --headless --path . --script $history -- --source=scripted --archive=res://docs/diagnostics/candidate/pilot.zip --export=pilot-archive-01.json
```

**QA matrix** · Omit `--pilot` and leave the 600 s limit to run all four seeds, all three policies and both paths. Match on protocol, seed, policy and perk path. Compare 300 s and 600 s separately with known denominators. Compare like-for-like exposure using 30 s buckets. Keep interrupted runs and shortened smoke tests out of the matrix.

```powershell
& $godot --headless --path . --fixed-fps 60 --script $runner -- --preset=candidate --seconds=600 --batch=qa-01 --expect=86084ccebde94f15 --expect-build=M03.2-95ee282033e8359c
& $godot --headless --path . --script $history -- --source=scripted --batch=qa-01 --bucket=30 --export=qa-01.json
& $godot --headless --path . --script $history -- --source=scripted --archive=res://docs/diagnostics/baseline/runs.zip --bucket=30 --export=reference-01.json
```

| Runner preset | Belt, combat defaults and encounters | Systems | Current tuning ID |
| --- | --- | --- | --- |
| `candidate` | Calibrated and staged | Candidate | `86084ccebde94f15` |
| `reference` | Archived and static | Archived | `b1b68f34bdd5a31c` |
| `systems` | Archived and static | Candidate | `8e34c78de3156b5c` |
| `encounters` | Calibrated and staged | Archived | `e0d1ca0baa314c40` |

Use `--seed=723 --policy=competent --perks=first` for a single case. The two mixed presets were checked for startup and settings only. Reference compatibility is documented in the [baseline guide](../baseline/README.md).

## Recording checks

The 29 history checks cover F1 and automatic recording, restart and quit, pause, timing, late group deduplication, theft, retained XP, bounded accounting, phases, separate card events, incomplete input, denied storage and new animal keys. A graphical 180-frame launch closed cleanly and a second process read and exported its manual session. Validation redirected Godot user data to the project-local ignored `.godot/calibration` folder to keep owner histories untouched.

With `--verify --batch=paired-01`, six recording-on/off pairs matched all compared traces, gameplay RNG states, final states and tick counts. At up to 90 active seconds per pair, on took 9.694 s and off 9.256 s over 34,436 ticks per side. The measured difference was 12.7 microseconds per tick (4.73% of accelerated headless runtime). This single local measurement includes finalization and excludes scene setup. It is not a device frame-rate estimate. The existing Windows certificate-store diagnostic appeared on startup. No network operation was required. Physical touch, audio quality, human pacing and the full final matrix remain unverified.
