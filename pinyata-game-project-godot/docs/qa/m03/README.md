# M03 independent QA

Core M03 runtime checks passed in the integrated candidate. One reproducible startup layout error remains. The three input versions produced the same controlled Sweep outcome. Their usability remains an owner playtest decision.

## Candidate and scope

Tested the nested project at `pinyata-game-project-godot/project.godot`, which launches `res://scenes/main/Main.tscn` and mounts the production Assembly. All 52 inputs matched the Lead manifest SHA-256 `64FD84BC665C8991669F413C09777A6CB870BFBFA74541E556BC30B7A216B6F7`. Local candidate only. Changed QA fixtures and evidence under `tests/qa/m03` and `docs/qa/m03`. [Manifest](candidate.sha256)

Godot 4.8.stable.official.6b1d9928d launched graphically on Windows x64 in Compatibility OpenGL 3.3, NVIDIA RTX 5090 Laptop GPU, driver 621.24. No standalone executable or export preset appeared in the checkout. The standard Windows x64 export template was absent. Use the Godot fallback. The Windows root certificate store diagnostic also occurred on successful launches. [Direct launch](direct.log)

## Variant comparison

At seed 723 all versions start in Smash with identical production settings. Each fixture used the same downstream Sweep heading and landing positions after verifying the respective inputs. The rightward Swipe projected downstream, confirming the left-to-right orientation. The fixture paused during hit-stop, checked that a blocked tap could not settle it, resumed and used a valid late tap. Each version produced exactly one settled hit, one safe hazard clear, one bird kill and 10 candy/XP, with zero hazard breaks. Press repetition and release over UI left no stuck strike input.

| Version | Mouse | Simulated touch | After contact |
|---|---|---|---|
| A Toggle | Right click | Move button | Sweep remains selected. Another toggle is needed to return to Smash. |
| B Hold | Hold right button | Hold Sweep pad and use another finger for the late strike | Returns to Smash on release. Manual pause also clears the modifier while preserving the open contact. |
| C Swipe | Left drag right | Right flick | Returns to Smash after one contact. Gesture supplies direction. |

All six input paths used the actual viewport event dispatch. Exact combat placement used test fixtures, so equal scores measure consistency. Hardware touch, two-finger ergonomics, accidental gestures and preference remain unverified. [Graphical check](integrated-settled.log) ? [Headless check](integrated-headless.log)

## Cross-system checks

| Area | Result |
|---|---|
| Safe Sweep versus explosion | Pass. Safe Sweep cleared the hazard without spoilage or any negative break. Timed Smash detonated one and spoiled a surviving turtle. Killing that turtle later paid zero. |
| Late strike and pause | Pass. Pause froze the feedback/late-window state and blocked settlement on all six paths. The post-resume tap upgraded the existing swing once. |
| Score, XP and loss | Pass. Score equalled XP on controlled and natural runs. Thirteen animal escapes incurred no old mistake loss. Reserve reaching zero froze the run, showed terminal UI and retained final score in a detached summary while live progression reset. |
| Rare reward and multiple levels | Pass on forced fixture. One parcel with chance set to 100% and value set to 1300 queued eight picks including one rare pick. The modal froze production. All eight resolved and resumed play. Shipped chance remains 4%. |
| Stacking and unique effects | Pass. Heavy Hitter reached rank 3, Anvil stayed at rank 1 and was excluded from later offers. Effective Smash damage factor was 3.5 versus 1.75 for Sweep. Other unique triggers use upstream Systems checks. |
| Refillable Overdrive | Pass. Entry at full overflow increased cadence. A kill earned 15 score/XP and moved reserve from 268.374 to 271.674 at settlement, a 3.30 candy refill. Subsequent drain exited Overdrive below 150 while the run stayed active. |
| Restart | Pass. Keyboard restart and trial changes reloaded Main, cleared prior progression, input, pending contact records and effect nodes, and started in Smash. |

## Reproducible error

**M03-QA-01, early trial reload.** In the graphical fixture, dispatch key 1 immediately on the first `scene_changed`, before waiting a frame. Godot reports `Cannot call method 'get_visible_rect' on a null value` at `scripts/core/review.gd:115` in `_layout`. The replacement scene recovers and assertions still complete. With `--settled`, which waits four physics frames first, the same 81 assertions pass with no layout error. The failing window is test-reproducible. Frequency with normal human input is unverified. Verify deferred layout during scene teardown and retest rapid startup/reload after any fix. [Early switch](integrated.log) ? [Settled switch](integrated-settled.log)

## Actual pacing

The same seeded natural belt and oldest-fresh-animal aiming policy ran through the integrated assembly in all three versions. Both policies used Smash throughout to isolate the control presets from move differences and used the first card on each offer. All variants produced identical results within each policy.

| Policy | Elapsed simulation | Arrivals | Score | Peak population |
|---|---:|---:|---:|---:|
| No timing taps | 22.449 s to game over | 21 | 80 | 9 |
| Early timing taps | 120.017 s at cutoff, still alive | 184 | 4025 | 17 |

In timed play the mean spawn interval went from 1.044 s at opening to 0.846 s at 30 s, 0.627 s at 60 s and 0.494 s at 110 s. Normal drain rose from 10.04 candy/s at 10 s to 32.01 at 100 s. The hazard share reached 8% by 70 s. The timed policy resolved 13 picks and 247 swings per variant without duplicate settlement IDs. These are deterministic input-policy outcomes. Human timing and balance still need playtesting. Systems' four-seed evidence covers later simulated pressure and the no-refill control. [Ordinary](pace.log) ? [Timed](pace-timed.log) ? [Systems evidence](../../M03/decisions.md)

## Question mapping and next review

* Q01-Q07 use the grouped production, score/XP, spoilage and overflow implementation. The exact item-by-item wording is unavailable.
* Q08 is the Lead's reversible Toggle/Hold/Swipe control trial. The original question wording is unavailable. Compare all three on the same belt seed, especially Sweep-to-Smash transitions and hazard aiming during hit-stop.
* Q20 and Q31 cover stack limits and strong unique perks. Q21's rare parcel choice and 4% rate are provisional. The forced branch proves the queue and award path. Natural reward frequency remains unverified.
* Q23 retains the detached terminal summary and resets the run. The original subjects or recommendations for Q09-Q19, Q22 and Q24-Q30 are unavailable. Do not infer their meanings from these QA results.

Assess physical touch and control preference, the large difference between ordinary and well-timed opening outcomes, and whether spoilage is readable during a real run. QA used upstream Lead layout and contract evidence, Combat's 53 checks, and Systems' 36 checks and balance comparison. Those full upstream suites were not rerun.

## Reproduction

PowerShell from the nested project. Use `--path .` alone for interactive review.

~~~powershell
$g='C:/Users/pdziubek/Downloads/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe'
$env:APPDATA="$PWD/docs/qa/m03/runtime"
$env:LOCALAPPDATA=$env:APPDATA
& $g --path . --quit-after 180 --log-file docs/qa/m03/direct.log
& $g --path . --fixed-fps 60 --quit-after 2500 --script tests/qa/m03/integrated.gd --log-file docs/qa/m03/integrated.log
& $g --path . --fixed-fps 60 --quit-after 2500 --script tests/qa/m03/integrated.gd --log-file docs/qa/m03/integrated-settled.log -- --settled
& $g --path . --headless --fixed-fps 60 --quit-after 2500 --script tests/qa/m03/integrated.gd --log-file docs/qa/m03/integrated-headless.log -- --settled
& $g --path . --headless --fixed-fps 60 --quit-after 62000 --script tests/qa/m03/pace.gd --log-file docs/qa/m03/pace.log
& $g --path . --headless --fixed-fps 60 --quit-after 62000 --script tests/qa/m03/pace.gd --log-file docs/qa/m03/pace-timed.log -- --timed
& $g --path . --max-fps 60 --script tests/qa/m03/soak.gd --log-file docs/qa/m03/soak.log
~~~

## Studio Board dependencies

Lead integration task 33bab181-df82-434d-8d20-a116b7bfeee6, Gameplay bcf7d943-1aea-426e-a1ba-94c28e8fe8dc, Systems 2fa8ce95-22a4-4504-ad9b-bfdfdd330091 and Art b14fc97d-e5d5-4a91-8372-2390fd7d6738 were listed completed. The Lead handoff and inbox matched the 52 input hashes. No M03 QA task UUID was exposed. The QA tests rely on Main routing actual input events, Population settling one result per swing, Survival consuming that result, and the picker sending selected IDs. No production integration edits are needed to run the QA fixtures.

## Five-minute graphical stability

Passed in 300.014 wall-clock seconds, with 14 clean terminal reloads and 5/5/4 terminal runs for Toggle/Hold/Swipe. This repeated unattended play in default Smash while cycling control profiles. Each completed run reached zero reserve at 19.847 simulation seconds with score and XP both 50. The previous scene was freed and the replacement opened in Smash with empty held input, effect waiting and pending contact state. Peak active population was nine. 30-second samples after startup showed 59-60 FPS, 183-261 nodes and 2005-2090 engine objects. Counts varied with the population and reset phase. The test recorded zero cleanup errors and exited 0. It sampled FPS rather than frame-time percentiles. [Stability log](soak.log)
