# M04 · Chaos & Build Synergies

This is a playable proposal. The project records reviewed for this assignment describe the earlier milestones and [five-minute tuning](../diagnostics/five-minute-tuning.md). They do not contain a detailed approved M04 checklist. The four combinations, names, numbers and stacking rules below are playtest choices. The existing timer, authored map and camera, progression costs, encounter ramp, perk weights, rank limits and shared tag budgets remain in place.

## Try a build

Open this project's `project.godot` in Godot 4.8 Stable. Press **F5 → Play**, or open `scenes/main/Main.tscn` and press **F6**. Follow the partner hint on a card. A mint border marks a choice that completes a pair. Pick either half first. Extra ranks still improve the original perk and never unlock a second copy of a pair.

Aim with the mouse or drag. Click or tap on gold just before impact or purple just after. Try striking a bird with another animal **just outside** the impact circle. A short bolt and the Arc count show secondary hits. Press **F1** for the build, hits, kills and extra candy. **R** or **Play again** starts a clean run.

| Pair | Pick both | Effect |
| --- | --- | --- |
| Live Wire | Long Barrel + Quick Hands | Timed animal kill adds up to 2 jumps, each 4.2 m and 2 HP. |
| Shatter | Heavy Hitter + Anvil | Timed animal kill adds 1 jump, 3.2 m and 3.5 HP. |
| Thunderclap | Earthquake + Drum Roll | On every third or fourth successful animal contact, a timed kill adds up to 2 jumps, 4.8 m and 5 HP. Both triggers together count once. |
| Candy Combo | Sweet Tooth + Jackpot | Ordinary or timed swings earn +3 per extra animal destroyed, including secondary kills. Maximum +9. This flat bonus counts towards score, XP and normal refill rules. |

One path starts at the closest direct animal kill. Every jump chooses the nearest untouched animal in reach, breaking ties by ID. It stops on a survivor or when out of targets. Parcels never participate. Active jump counts add up to four. The best range and damage apply to all jumps. Damage is flat and respects the weak rule. Secondary hits cause no new swings, trigger counts or independent freezes. A late tap settles the original swing once. The forecast models jumps for an already armed next strike and assumes no future taps.

## Edit safely

Select **Main → Level Balance → Survival Rules → Level Rewards → Progression → Cards → Synergies**. The shared deck is [progression.tres](../../resources/configuration/progression.tres). For one map, make Survival Rules unique, then make Progression and the recipe you change unique. Save the level copy. Each run also receives an isolated deep copy.

Use two distinct existing perk IDs in **First** and **Second**. Set **On Trigger** only for a pair with an every-Nth-hit perk. Tune **Jumps**, **Reach M**, **Damage** or **Candy Per Extra**. Clear the Synergies array on a private deck to play the same cards without pairs. Keep one partner per card for unambiguous hints. Recipe IDs and titles should be unique. The hard limits are four jumps, 8 m, 10 HP and three extra paid kills at up to 10 candy each.

## Measured comparison

[24 paired runs](comparison.csv) use the upstream tuned gameplay export and a new scripted sample. Same Main scene, candidate preset, main-60-v1 protocol, four seeds (723, 2026, 5014, 119), three aim/tap policies and two pick policies. First takes the first offered card. Power follows the existing damage priority list. Neither optimizes for pairs. The 360 s cutoff means still alive. These are active seconds and scripted proxies.

| Policy and picks | Tuned → M04 at 300 s | Tuned → M04 at 360 s |
| --- | --- | --- |
| Casual First | 3 → 2 | 3 → 2 |
| Casual Power | 4 → 4 | 3 → 1 |
| Competent First | 4 → 4 | 4 → 4 |
| Competent Power | 4 → 4 | 3 → 3 |
| Expert First | 4 → 4 | 4 → 4 |
| Expert Power | 4 → 4 | 4 → 4 |
| Total | **23 → 22** | **21 → 18** |

Across full observations, escapes rose from 35 to 36. M04 recorded 335 secondary hits, 197 secondary kills and 3,012 extra candy. The 22 pairs alive at five minutes had 92.9% → 93.9% entry kills. Mean five-minute XP for First rose from 19,985 to 20,214 across 10 pairs. Power stayed close at 15,920 → 15,911 across 12 pairs. Candy Combo appeared only on First. Strong entry dominance persists.

Casual First seed 723 dropped from the cutoff to theft at 119.467 s. Seed 119 depleted near 80 s in both. Casual Power seeds 723 and 2026 now depleted between 353 and 356 s. A changed kill can shift later aim, refill, choices and spawn timing. Four seeds per group do not isolate a single cause or estimate human survival. Prioritize those paths in human review before retuning.

CSV columns ending in 300 use 30 s buckets starting before 300 s. XP and quota are the last bucket readings, blank on early death. Kill and entry counts cover up to 300 s or death. Other totals, final links and ordered perk IDs cover the entire observed run. Old and new IDs refer to the isolated scripted exports. In normal play use **Project → Open User Data Folder → playtests/v1/manual**. [History guide](../diagnostics/README.md) explains filtering and export. Per-choice `links`, hit `chain` and credit `combo_candy` feed the totals and time buckets. Older runs default to zero.

## Reproduce

Use a fresh PowerShell in the Godot project directory. These commands isolate generated histories for this shell. Use a new batch and export name for repeats.

```powershell
$editor=((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g=$editor -replace 'win64.exe$', 'win64_console.exe'
if (!(Test-Path -LiteralPath $g)) { $g=$editor }
$env:APPDATA=Join-Path (Get-Location) '.godot/m04-lead'
$env:LOCALAPPDATA=$env:APPDATA
[void](New-Item -ItemType Directory -Force -Path $env:APPDATA)
& $g --path . --headless --fixed-fps 60 --quit-after 450 --script res://tests/m04/check_synergies.gd
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 450 --script res://tests/m04/check_synergies.gd
& $g --path . --headless --fixed-fps 60 --script res://tests/diagnostics/baseline.gd -- --preset=candidate --seconds=360 --batch=m04-repeat
& $g --path . --headless --script res://scripts/diagnostics/history.gd -- --source=scripted --batch=m04-repeat --bucket=30 --export=m04-repeat.json
```

For the theft case append `--policy=casual --perks=first --seed=723` to the runner command. The tuned input files are `slower-ramp-01.json` and `slower-ramp-retry.json` in the upstream isolated `.godot/tuning-five-minute` user data. The M04 export is `m04-pairs-01.json` under `.godot/m04-lead/Godot/app_userdata/PinyataGame/playtests/v1/exports`. These local caches can be absent on another checkout. The CSV preserves the comparison.

- Upstream build `M03.2-84482383e4e6cf71`, tuning `83ef50b55e2f619b`. Matrix build `M04-3f902f67f808c86f`, tuning `046968a5c4a71b1f`. 24 complete records, zero rejected.
- Final build `M04-4e674d141a6510c1`, same M04 tuning. Presentation changes include compact hints, narrow F1 wrapping and support for effects without hit rows. Final seed 723 replay confirmed 119.467 s, score 2,912, XP 3,007 and seven escapes. The full matrix predates those presentation fixes.
- 109 checks passed each in headless and graphical Godot 4.8 Stable. These exercise the menu's Play signal, game, queued touch selections, loss, Play again and return to menu. Fixtures force offers, positions and some ranks for repeatability. The matrix uses ordinary progression. History 29, systems 68 and capacity 194 checks passed. Five initial presentation failures on older result shapes were corrected and the fixed-rate presentation suite passed. Windows logged a certificate-store error at startup. All final checks exited successfully.
- Manual play, visual clarity, physical touch and audio quality remain unverified. The graphical fixture used dummy audio.
