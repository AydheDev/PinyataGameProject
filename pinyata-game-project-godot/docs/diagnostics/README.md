# Local playtest history

The active Godot 4.8 project is `pinyata-game-project-godot/project.godot`. Its starting scene is `res://scenes/main/Main.tscn`. Use the nested project directory for all commands here.

**Current candidate** · [Pilot results and QA commands](candidate/README.md) · [Preserved reference](baseline/README.md)

Press **F5**, then **F1**. The current settings show `Recording manual` and `86084ccebde94f15`. The recorder takes the base settings before the first pacing adjustment and the resolved Survival deck after setup. The tuning ID includes both combat resources, timing and hit-stop, physics tick rate, the selected encounter preset, slot order, weights, interpolation, transition times and perk values. Seed and later Review adjustments are reported separately. The build ID fingerprints gameplay and recording scripts. The original reference has fewer fingerprint fields, so use the saved archive for historical comparisons.

## Record and find a run

Open the project and press **F5**. Recording starts before the first physics tick. Press **F1** or **Review → Run stats** to check for `History: Recording manual`. **R** closes the current run as a restart and starts another. Loss saves once, even if you subsequently restart. Closing the game saves a quit. A run that loses all candy to escapes ends as `theft`, while running out during normal consumption ends as `depletion`.

Godot's **Project → Open User Data Folder** opens `user://`. On standard Windows settings, open `%APPDATA%\Godot\app_userdata\PinyataGame\playtests\v1\` in Explorer.

| Subfolder | Contents |
| --- | --- |
| `manual/` | Normal desktop or editor playtests |
| `scripted/` | Headless runs and SceneTree scripts, with separate baseline batch folders |
| `exports/` | Explicitly requested JSON reports |

Each file has an anonymous UTC start time and random run suffix. No user or machine ID, raw pointer history, device name, network access or upload is involved. The game leaves older test reports alone. Completed runs are retained across launches. Disk use grows with play time. There is no automatic pruning.

A run begins as a UTF-8 `.partial` file. The recorder flushes its header immediately, then at most 48 queued rows, roughly every two wall seconds while frames run, and on important interruptions and exit. Finalization flushes and closes before renaming to `.jsonl`. A forced stop may leave an incomplete stream. History counts these separately and never infers a death. If storage fails, F1 shows **Storage unavailable** and play can continue. The affected session may have no recoverable file.

## List, filter and export

Use PowerShell after opening the project once. The following setup reads this checkout's configured editor. Use a fresh export filename on each invocation.

```powershell
Set-Location 'D:\GitDesktop_Repository\PinyataGameProject\pinyata-game-project-godot'
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot = $editor -replace 'win64.exe$', 'win64_console.exe'
if (!(Test-Path -LiteralPath $godot)) { $godot = $editor }
& $godot --version
$history = 'res://scripts/diagnostics/history.gd'
& $godot --headless --path . --script $history
& $godot --headless --path . --script $history -- --seed=723 --bucket=30 --export=owner-01.json
& $godot --headless --path . --script $history -- --reason=theft --detail
& $godot --headless --path . --script $history -- --source=scripted --archive=res://docs/diagnostics/baseline/runs.zip --export=reference-01.json
```

Use `--run=PREFIX` with the beginning of a printed ID, or select `--seed`, `--reason`, `--policy`, `--perks`, `--build`, `--protocol` or `--tuning_id` with an exact value after `=`. The default source is manual. Use `--source=scripted --batch=NAME` for one local batch or `--archive=...` with its source for a preserved ZIP. `--detail` prints totals, time buckets, level and selection rows. `--bucket=N` sets whole active seconds per bucket from 1 to 3600. The default is 30. The reader never overwrites an export.

Use `--preset=candidate` to limit reports to the current preset family, or `--preset=legacy` for older recordings that predate preset labels. For an exact comparison, filter by tuning ID and build. The export includes run totals, time buckets, level and card timelines, bonus rolls, Overdrive spans, interruption times, end states, tuning snapshots and cross-run comparisons. Check `matched`, `incomplete` and `rejected` before interpreting the results. The reader checks swing order, elapsed time, candy balance, XP, score, kills and escapes. Missing final records, malformed JSON, unsupported schemas and duplicate IDs cannot enter comparisons.

## Reading the measurements

- The header records source, seed, independent RNG seeds, game, engine, physics rate, build fingerprint, effective default resources and a tuning fingerprint independent of the seed. `adjust` marks live Review changes. Raw rows use `t` for simulation seconds and `wall` for monotonic seconds since recording began. Scripted fixed-FPS runs can simulate many seconds per wall second.
- Active time comes from Survival. Manual pause, perk selection and hit-stop halt this clock. `blocked` and `resumed` record interruption spans in wall seconds. Reasons can overlap, so do not sum them to calculate active time. The final record retains earned XP, spendable score, ranks and belt phases even after Survival clears the live state.
- A level counts every threshold crossed, including multiple crossings at one instant. A parcel bonus can add a choice without a level. `bonus_rolls` includes successful rolls after eligible cards run out. `bonus_queued`, `bonus_offers` and `bonus_picks` describe queued, presented and accepted rewards using the picker's bonus-first order. Offers and accepted choices are separate events. `interval_s` and `interval_wall_s` measure from the previous event of that type, initially from run start. `offer_wall_s` measures time to choose. An interrupted choice can have an offer with no pick.
- One settled swing contributes once, including all its target rows. A late upgrade replaces the ordinary result. A pending ordinary hit on quit/restart is logged once as `open_at_exit` without closing the gameplay window. Swing buckets use contact time. Positive lead means an early tap and negative lead means a late tap. No timed input gives null. Accuracy is swings hitting at least one animal divided by swings. Timing rate is boosted swings divided by swings. Timed hits require both. Empty swings are misses. A parcel-only swing is neither an animal hit nor an empty miss.
- Damage, useful damage and excess use the combat result in HP, including parcels. Useful DPS divides useful HP removed by active seconds. Weak one-hit targets can lose more HP than nominal damage. Overkill measures applied damage above pre-hit HP. Missing denominators yield null.
- Spawn rate is animal arrivals per active second. Active count, remaining animal HP and animals per square metre use approximately one-second observations weighted by active interval. Peak active count is sampled. The recorder also logs spawns and exits individually. By-kind counts preserve new kinds and list positive parcels separately. Kill locations use 0% at entry and 100% at exit. Zones are 0–20%, 20–80% and 80–100%, with the boundary going to the next zone. The final belt summary keeps five equal sections and phases before 30 s, from 30 to under 90 s, and from 90 s onward.
- Quota is candy, with 150 equal to 100% under the reference settings. The average uses a time integral over production ticks with trapezoidal interpolation. Minimum includes post-theft and pre-refill lows. Starting reserve + actual capped refill − normal drain − Overdrive burn − theft equals terminal quota. Score loss is tracked independently. Overdrive intervals use active seconds through exit or run end. Uptime divides their sum by active seconds. Peak burn is candy/s at the highest observed Overdrive rate.
- Event buckets include their left edge. Integrated samples belong to the second just completed. Comparisons separate source, build, tuning, protocol, time limit, policy, perk path and adjusted runs. Means use one observation per run, including early exits. Group DPS and uptime pool active seconds. Accuracy and timing pool swings. Survival at 300/600 divides runs reaching the mark by runs with a known outcome there. A shorter cutoff, quit or restart is censored before that mark. Inspect the denominator before comparing.

## Matched runs and ownership

See the [candidate report](candidate/README.md) for commands, presets and results. The Lead owns Main, Review, assembly, `scripts/diagnostics/`, `tests/diagnostics/`, integrated resource tuning and this guide. Systems owns progression and survival implementation. Gameplay owns encounter and combat implementation. Keep the archived reference immutable. QA can read either the ZIP or a newly named batch.

The observation contract uses `Main.spawned(id)` immediately after append, live targets with `id/kind/max_hp/remaining_hp`, and `Population.exits_resolved(rows)` with `id/kind/remaining_hp`. Final `swing_resolved` needs increasing `swing_id`, `contact_s`, `boosted/late/press_lead_s`, `animal_hit`, `radius/max_damage` and `hits` with `id/kind/position/applied/useful/excess/destroyed`. The position is a belt X/Z pair. Retain the actual ordinary result in `pending` during the late window. Feedback signals overlap and are excluded from strike totals.

The two read-only Survival signals are `credited(swing_id, points, bonus_picks, actual_refill)` after a credit transaction and `overdrive_ended(active_s)` before the Overdrive clock resets. Existing `candy_stolen` provides `id/kind/score_loss/quota_loss`. Preserve `hud()`, `summary()`, `belt_stats()`, progression choices, ranks, XP and level. Assembly observes production before population movement, records an offer when the picker can open, records a pick only after successful selection, and finalizes after simultaneous exits settle. Any new animal needs a stable kind key and participation in the game's animal counts. Only `positive` is classified as a parcel.

## Untouched reference

The clean checkout before instrumentation was `b635c3f92c765ed02a31a646b7dcdd2ffe06c81a`. The configuration tree was `be273e3e9834854a3ce0aedda5238f5bb81796ca` and the scripts tree was `e9501a0801a57b89f15d1c46c5e7f406b8e1ebdb`. Script defaults matter because several resources inherit them.

The starting seed is 723. The first level costs 160 XP. The reserve starts at 150 candy and initially drains at 9 candy/s. Birds, donkeys and turtles have spawn weights 40/47/13. A positive parcel is recorded separately. The available project records do not define additional animal classes.
