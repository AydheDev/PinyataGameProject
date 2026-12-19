# M02 independent QA

The integrated candidate launches and the survival, timing, scoring and feedback checks pass. The collapsed Review control keeps its size on phones. With the developer drawer and F1 metrics both expanded in portrait, the overlay covers most of the belt and blocks aiming within its area. A game-local mouse move at the rendered belt centre kept the old target while the overlay was open. Close the drawer and metrics for play. If reviewing metrics while playing on a phone is required, route the layout to the UI owner and retest aim with both open. [Portrait render](portrait.png)

## Candidate and reproduction

Active project: pinyata-game-project-godot/project.godot. Configured scene: res://scenes/main/Main.tscn, using scripts/integration/assembly.gd. Tested local uncommitted files on base 4cac5fa09198ff7cb93955320ff5a5759116b994. SHA-256 per input is recorded in [candidate.sha256](candidate.sha256). QA edited only tests/qa and docs/qa within the active project. Main routes filtered input to Bat, Population produces a single swing result, Survival scores it, and Effects consume the same result. The independent boundary and stability fixtures use the real Main.

Run in PowerShell from the active project. Godot 4.8.stable.official.6b1d9928d, Windows x64, Compatibility OpenGL 3.3 on RTX 5090 Laptop GPU, driver 621.24.

~~~powershell
$g='C:/Users/pdziubek/Downloads/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe'
$env:APPDATA="$PWD/docs/qa/runtime"
$env:LOCALAPPDATA=$env:APPDATA
& $g --path . --quit-after 120 --log-file docs/qa/m02/direct.log
& $g --path . --max-fps 60 --script tests/qa/m02_soak.gd --log-file docs/qa/m02/soak.log
& $g --path . --fixed-fps 60 --script tests/qa/m02_boundaries.gd --log-file docs/qa/m02/boundaries.log -- --render
~~~

For the rest, use `& $g --path . --fixed-fps 60 --script <path>` with the following paths and use `--headless` for rows marked headless. Direct graphical launch exited 0. All logs contain the offline Windows root certificate store diagnostic. Recursive local lookup found no Windows review executable or export preset in the checkout. Both standard 4.8.stable Windows x64 templates are missing. The direct Godot launch is the verified fallback.

| Fixture | Mode | Outcome |
| --- | --- | --- |
| scripts/integration/check_m02.gd | Window | 32 passed |
| tests/qa/aspects.gd | Window | Zero failures |
| tests/combat/check_timed_strikes.gd | Headless | 25 passed |
| tests/combat/check_gameplay.gd | Headless | Zero failures |
| tests/balance/check_rules.gd | Headless | 17 passed |
| tests/capacity/check_capacity.gd | Headless | 194 passed |
| scripts/effects/check_smash.gd | Headless | Zero failures |
| tests/balance/compare.gd | Headless | Passed four-seed M02 opening and later comparison |
| tests/qa/forecast_replay.gd | Headless | 267 centres across 36 scenarios passed |
| tests/qa/early_balance.gd | Headless | Legacy threshold failed. See below. |

## Cases

| Case | Result and observation |
| --- | --- |
| Prior combat | Pass. Bird rule at all power steps, radial falloff, outside miss, turtle/donkey health, spawn scaling and duplicate rejection passed. Dense fixture peaked at 84 active before draining. |
| Prior forecast | Pass. One reachable centre, deadlines, overlap, weak-damage accounting, state isolation and pressure. Fixed 10.5 HP yielded 3.5 useful and 7 remaining, with distant donkey still at 4. |
| Aim and beat | Pass. Simulated mouse reversal changed the target from +3 to -3 m without moving the bat at event time. Its first physics step was 0.096 m. Auto beat continued unattended and produced miss feedback. Default period was 565.2 ms. |
| Mouse and touch timing | Pass with simulated events. 121 ms rejected, 120/119/1 ms accepted, and 1 ms after contact rejected for the next beat. Held early input, concurrent pointers, duplicate presses, emulated mouse and UI-owned presses did not rearm. Release over UI cleared held state. |
| Boost and hazards | Pass. Single-beat boost extended the radius from 2.15 to 2.9025 m and centre damage from 3 to 4.95. A target at 2.5 m died in the integrated boosted group. Direct hazard boundary remained 0.75 m with a boost, and a hazard at 0.7501 m took reduced graze damage. |
| Awards and game over | Pass. Mixed group scored once, bonus added 50, direct hazard added three mistakes, animals escaping added one each, props escaping added none. Terminal mixed swing finished at 80 points and 12 mistakes, with Play again visible. Duplicate results did not award again. Unattended play reached game over at 24.45 simulation seconds in the seeded Main fixture. |
| Freeze and multi-kill | Pass. Distinct bursts at feedback ticks 4, 8, 12 (about 67, 133, 200 ms at 60 Hz). Belt, bat, spawn and forecast clocks held. Manual pause held feedback too. Resume, terminal drain and restart during paused hit-stop cleared the pending pointer and effect state. |
| Shake | Pass. Miss/hit/kill/excess envelopes 0.021/0.039/0.057/0.092 m in controlled inputs, capped under large group load and recovered to zero. Stable camera projection stayed within 0.001 m under shake. |
| Controls | Pass for simulated input and collapsed Review sizing. 131x44 pixels at 1152x720, 390x844 and 844x390. Portrait debug overlap as documented above. Hardware touch and device event latency unverified. |

## Opening and later pressure

The M02 comparison used identical seeds and an off-centre pointer policy. Timed runs applied one timed input every third swing. No test participant was involved. Under current pacing both policies survived all four 120-second runs without animal escapes. With ordinary swings, mean active HP rose from 2.05 in the first 15-second checkpoint to 11.98 in the final 30-second segment. Timed swings reduced those values to 1.65 and 5.54. Projected escaping HP at 120 s was 1.92% ordinary and 0.03% timed. At 60 s without pacing, ordinary swings had 12 escapes across the seeds and one run ended. The paced opening had zero and all four remained active. The comparison drives survival, population and bat clocks directly and does not measure presentation delays or human skill. [Balance log](compare.log)

The older early_balance.gd fixture failed its 24?38% incoming-HP reduction band. Observed reduction was 62.11% (5.813 to 2.202 HP/s). It manually advances population and bat and overrides some baseline settings. This is a reproducible legacy threshold failure. Use the M02 comparison above to judge the implemented survival pacing. Keep the old assertion visible until its intended baseline is confirmed. [Legacy log](early_balance.log)

## Owner playtest priorities

Use the Godot project for a real mouse and touchscreen pass. Compare the first minute with ordinary swings and timed taps, then reassess pressure after 90 seconds. Check the gold-to-cyan cue at speed, how easily hazard grazes can be distinguished from direct hits, the feel of staggered impacts, and whether the portrait controls remain practical while aiming. Device latency and subjective feel remain unverified.

Studio Board listed four M02 specialist tasks completed: Lead 5c0e09ec-172e-4433-ab05-4129de563f10, Artist 834d773a-a17b-4965-ad10-8df7f4c8c12a, Gameplay e685118b-3923-4ba6-938d-28d28ac438d8, Systems d65c7314-2598-4fd4-a576-4d000da14167. No M02 QA UUID was exposed. Board states reflect assignment records. QA findings refer to the local candidate.


## Five-minute graphical stability

Pass. The same windowed process ran 300.016 wall-clock seconds at a 60 FPS cap, cycling through natural game over and 10 complete scene reloads. This was a five-minute process run with repeated runs of survival. After each game over the test waited 150 process frames, checked that bursts, flashes and holds drained, and checked that the old scene was freed and the new run started without score, mistakes or active animals. Zero cleanup failures, exit 0. Peak active population 9. All 30-second checkpoints after startup showed 60 FPS. Sampled node counts were 157 to 273 and engine object counts 1908 to 2032 after startup. Counts fluctuated and did not climb monotonically. One burst appeared at the 210-second checkpoint and drained. No frame-time histogram was collected. [Stability log](soak.log)
