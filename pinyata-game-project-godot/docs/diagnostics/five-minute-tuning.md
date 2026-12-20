# Five-minute balance on the authored map

## Records reviewed

The menu launches `scenes/main/Main.tscn`, which instantiates `CandyFactory.tscn` and applies the saved conveyor and camera overrides. The 14 m deck is scaled by 1.6125535 along its length. With 0.25 m removed at each end, the effective belt is **12 × 22.07575 m**. The current speed is 3 m/s, so an untouched crossing nominally takes **7.36 active seconds**. The fresh recordings confirm these effective dimensions. The earlier QA candidate used 13.5 m and 4.50 s, and the original archive used 18 m and roughly 7.35 s with different spawn, combat and economy settings.

| Evidence | Sample | Use |
| --- | ---: | --- |
| Personal history labeled manual, original current tuning `6d981e942cb9e837` | 2 short quits, 1 partial | Opening context only. Quits at 1.22 and 2.37 s and a partial at 121.07 s lack terminal outcomes. |
| Personal history labeled manual, older 13.5 m map | 7 completed, 2 partial | Excluded from the current comparison. Completed runs include six quits and one theft loss. |
| Project-local manual harness outputs | 7 | Excluded as unattended launch and fixture evidence, even when labeled manual. |
| QA manual export and raw event fixtures | 2 launch quits, 1 synthetic partial, 2 scripted fixtures | Excluded as QA evidence. |
| Original archive and independent QA candidate archive | 24 each | Historical scripted context. Earlier tuning and map differ. |
| Earlier candidate pilot and opening sweeps | 6 + 8 + 8 | Historical scripted trials on shorter maps, with overlapping cases. Excluded from the matched sample. |

The current-map partial shows 227 timed swings out of 257, six choices, 154 animal kills, zero recorded escapes and 24.44 s of Overdrive before the last recorded pause. The first level arrived at 14.65 s. This stream shows active play, but the recorder cannot authenticate the player. There are zero completed current-map human playtests available for estimating five-minute survival.

## Resource change

In `resources/configuration/encounter_schedule.tres`, the 30-second bird/donkey/turtle mix changes from **32/48/20** to **36/48/16**. The final **25/45/30** mix now arrives at **135 s** instead of 90 s. Turtles accounted for 32 of 51 escapes in the three early baseline losses on the casual first-card path. Slowing the ramp gives that path more time to build damage while keeping the same turtle reward and durability. The opening mix, spawn interval, final mix, XP curve, candy drain, theft and Overdrive values are retained.

In Godot, select **Main → Level Balance → Encounters** to edit the resource. **Middle** sets the 30-second weights and **Late S** sets when the last band is fully blended. The corresponding scheduled weights are checked in `tests/combat/check_encounters.gd`.

## Casual first-card results

| Seed | Before | Slower turtle ramp | Animal escapes, before → after |
| --- | ---: | ---: | ---: |
| 119 | 68.40 s, depletion | 80.00 s, depletion | 11 → 14 |
| 723 | 89.65 s, theft | ≥360 s | 16 → 17 |
| 2026 | 121.98 s, theft | ≥360 s | 24 → 4 |
| 5014 | ≥360 s | ≥360 s | 0 → 0 |

In the common first minute, the four pairs had nearly identical animal arrivals (236 → 235). Turtle births fell from 52 to 40. Animal escapes fell from six to three, including turtle escapes from five to one. Average live animal HP fell from 9.66 to 7.80. Entry/middle/exit kills went from 62/136/15 to 84/114/19. Kills moved upstream on balance while most still happened past the entry section. Observed travel time for escaping animals stayed close to 7.36 s.

## Full comparison

Godot 4.8 Stable ran 24 matched pairs on the authored map, using seeds 119, 723, 2026 and 5014 across casual, competent and expert input policies and two card-selection paths. First takes the first offered card. Power takes the first available card in the runner's damage-priority list. The two tuning snapshots differed only in the encounter fields above. All times use the active simulation clock. The test stops observing survivors at 360 s.

| Input policy and card path | Reached 300 s, before → after | Reached 360 s, before → after |
| --- | ---: | ---: |
| Casual, First | 1/4 → 3/4 | 1/4 → 3/4 |
| Casual, Power | 4/4 → 4/4 | 3/4 → 3/4 |
| Competent, First | 4/4 → 4/4 | 4/4 → 4/4 |
| Competent, Power | 4/4 → 4/4 | 4/4 → 3/4 |
| Expert, First | 4/4 → 4/4 | 4/4 → 4/4 |
| Expert, Power | 4/4 → 4/4 | 4/4 → 4/4 |
| **All** | **21/24 → 23/24** | **20/24 → 21/24** |

All animal escapes came from casual First. Casual Power seed 5014 depleted at 317.49 s after tuning versus 349.17 s before. Competent Power seed 5014 depleted at 313.91 s after tuning and reached the 360 s cutoff before.

The first level arrived at a median 14.03 s on both sides. In the 21 pairs that both reached five minutes, the median was ten choices by 300 s on both sides. Median active time between successive choices was 21.90 → 22.60 s across 198 intervals each. Over that same window the entry share of animal kills was 93.6% → 94.0%, where entry is the first 20% of the usable belt. Strong opening clearance therefore remains a limitation.

| Seconds 270–300, 21 pairs alive on both sides | Before | After |
| --- | ---: | ---: |
| Median actual reserve refill | 2,111.01 | 2,106.40 |
| Median normal drain | 1,339.02 | 1,328.28 |
| Median Overdrive burn | 780.62 | 794.26 |
| Median reserve at 300 s | 208.04 | 205.84 |
| Pooled Overdrive uptime | 29.0% | 28.7% |

Refill reflects the cap and Overdrive conversion. The medians summarize different runs and are computed independently. No theft occurred in this window. A reserve reconciliation from the raw events agreed with the terminal reserve within 0.001 candy for all 48 valid runs.

The history reader accepted 24 baseline streams and 24 revised streams with zero rejected records. The last revised case was interrupted and left a partial. It was repeated once with the same build, tuning, seed and policies in a separate batch. The incomplete stream is preserved and excluded. All 53 encounter checks passed.

The 24 pairs reuse four seeds and scripted inputs. They establish the observed trade-off on this map. They provide limited evidence about human survival and expert run lengths past six minutes. For M04 comparison, use the same map and pair keys and record completed human sessions alongside the scripted matrix, especially casual First. The current settings supply a measured reference for evaluating later changes to perk builds or demand.

## Reproduce

Run from `pinyata-game-project-godot` with the Godot 4.8 Stable console beside the configured editor. Isolate APPDATA and LOCALAPPDATA for this process in a new project-local folder. The recorded batches are `current-01`, `slower-ramp-01` and `slower-ramp-retry` under `.godot/tuning-five-minute`, with corresponding history exports. Leave the original recording directories intact and supply new batch and export names.

For a reference run, set **Middle** to 32/48/20 and **Late S** to 90 in the encounter resource. The runner's historical `reference` preset changes the geometry and other gameplay values, so both sides of this comparison use `candidate`. The tested build was `M03.2-84482383e4e6cf71`.

```powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) '.godot/five-minute-repeat'
$env:LOCALAPPDATA = $env:APPDATA
$runner = 'res://tests/diagnostics/baseline.gd'
$history = 'res://scripts/diagnostics/history.gd'
& $godot --headless --path . --fixed-fps 60 --script $runner -- --preset=candidate --seconds=360 --batch=current-repeat --expect=6d981e942cb9e837 --expect-build=M03.2-84482383e4e6cf71
# Restore the new resource values before the second run.
& $godot --headless --path . --fixed-fps 60 --script $runner -- --preset=candidate --seconds=360 --batch=ramp-repeat --expect=83ef50b55e2f619b --expect-build=M03.2-84482383e4e6cf71
& $godot --headless --path . --script $history -- --source=scripted --batch=current-repeat --bucket=30 --export=current-repeat.json
& $godot --headless --path . --script $history -- --source=scripted --batch=ramp-repeat --bucket=30 --export=ramp-repeat.json
& $godot --headless --path . --fixed-fps 60 --script res://tests/combat/check_encounters.gd
```
