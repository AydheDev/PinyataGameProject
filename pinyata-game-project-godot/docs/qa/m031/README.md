# M03.1 integrated verification

**Candidate** — Local shared checkout on 19 December 2026, Godot 4.8.stable.official.6b1d9928d. Both direct launches exited 0. The configured entry is `pinyata-game-project-godot/project.godot` → `res://scenes/main/Main.tscn`. Compatibility used OpenGL 3.3 on an NVIDIA GeForce RTX 5090 Laptop GPU. Windows audio reported WASAPI.

## Reproduction

Run in PowerShell. The log directory is under the existing ignored build folder.

```powershell
Set-Location 'D:\Personal\Git\PinyataGameProject\pinyata-game-project-godot'
$godot = 'C:\Users\pdziubek\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
& $godot --version
& $godot --path . --log-file build/m031-direct.log --quit-after 180
& $godot --path . --log-file build/m031-boot.log --headless --fixed-fps 60 --quit-after 1200
& $godot --path . --log-file build/m031-integrated-headless.log --headless --fixed-fps 60 --script tests/qa/m031/integrated.gd --quit-after 1800
& $godot --path . --log-file build/m031-integrated.log --fixed-fps 60 --script tests/qa/m031/integrated.gd --quit-after 1800
& $godot --path . --log-file build/m031-soak.log --script tests/qa/m031/soak.gd
```

During the recorded runs, the child shell used directories under `build/m031-lead/` for its local and roaming application caches. Look for the final check totals as well as exit codes. The engine logged its Windows certificate-store read error on startup. No script error, missing resource or deferred layout error appeared in these runs.

## Results

The same 82 checks passed in headless and windowed modes. These are integration checks against the production scene. Pointer and key events are injected into Godot's viewport. The device-independent tests validate event handling and geometry. Physical touch, audible quality, latency and human difficulty remain unverified.

- **Startup and input** — Six immediate R reloads from scene change in each run, including the lifecycle window of M03-QA-01. The deferred Review callback now checks tree membership. Number keys and Shift left gameplay in Smash. Mouse aim, touch drag, release over controls and pause during a pending strike passed. Three birds paid at contact and a late fourth paid once, for 40 total.
- **Theft** — Simultaneous bird, donkey, turtle and parcel exits emitted three animal losses of 5, 10 and 15. The meter lost 30 beyond normal drain. Score fell from 40 to 10 with 40 XP retained. The labels matched each event, trails expired and the WASAPI theft voice received the expected sample. A subsequent turtle exit exhausted a reserve below 6, capped the score loss at 10 and prevented a same-tick swing. Terminal score was zero with 40 XP and four animal escapes. The terminal overlay supersedes the final trail and pauses audio.
- **Cards** — A normal parcel paid 50. The fixture then set a run-local guaranteed bonus and 110-point second parcel to force two levels and one rare pick. Three cards tracked the projected belt at 390×844, 844×390 and 1152×720. Touch hold persisted after release. The next tap dismissed the preview and the following tap selected one card. Mouse hover/click and a final touch resolved the queue without spending a strike or leaking aim or drain. The terminal panel fits both phone layouts after a shorter landscape layout was applied.
- **Overdrive** — A parcel from 290 reserve reached 300. The inherited beat accelerated, the factory changed colour and the HUD reflected the 1.15 animal rate. The fixture moved the independent bonus timer close to an arrival with ordinary spawns disabled and verified an animal spawned. A 15-point bird extended the modeled burn from 4.043 to 4.116 simulation seconds. The fixture checked actual expiry, paused voices and stable light, then normal beat, music stop, world reset and rate restoration. WASAPI reported kick playback. Dummy skips device playback.
- **Locations** — With three deliberately placed birds at controlled run times, the five bins were 1, 0, 1, 0, 1. Phase means were 11.13%, 50.04% and 88.95%. The combined mean was 50.0%. These placements validate the report. Use ordinary runs for balance judgments.

[Windowed integration log](integrated.log) · [Headless log](integrated-headless.log) · [Direct launch](direct.log) · [Headless boot](boot.log)

## Stability

A windowed run with WASAPI and a 60 FPS cap completed 300.005 seconds of wall time with zero fixture errors. It recorded 647 settled swings, 25 Overdrive entries, 27 perk picks, 27 thefts and one automatic retry. Peak counts were nine active targets, nine bursts and 354 nodes. Every 30-second FPS sample after startup read 60. The fixture observed both the kick and theft voices playing. These are periodic samples and voice states, without frame-time percentiles or an acoustic recording.

The first unattended run ended at 16.58 simulation seconds with score 10, XP 50, four kills and five escapes. After retry, the fixture used scripted targeting, timed presses and the first offered perk, then stopped aiming and tapping at 120 active seconds. This exercises cleanup, effects and changing cadence. The second run was still active at cutoff. The stability run started before the final summary typography and diagnostic wording adjustments. Both 82-check runs used the final layout.

[Stability log](soak.log)

## Wiring and ownership

- Main owns aiming, primary edges and reload. Assembly binds `survival.setup(population)` then `population.bind_combat(bat, survival)` once. On active ticks use `population.advance_production(delta)`, environment and population advance, then Bat advance. The post-population guard prevents a lethal exit from also advancing the swing. Held ticks use `bat.advance_hold(delta)`. Both paths feed `effects.sync_beat(delta, bat.snapshot(), survival.overdrive)` and cue presentation. Forecast uses `survival.forecast(bat.snapshot(), population.snapshot(), &"smash", false, bat.combat)`.
- `contact_feedback` and `upgrade_feedback` present initial and incremental hits. Systems owns all awards and settlement. `survival.candy_stolen(event)` calls `effects.present_theft_event` with world position, kind and actual score and quota losses. `effects.theft_view` points to `review.flow.show_theft`.
- After each camera fit, call `picker.set_belt_rect(environment.projected_belt_rect())`. Pass the current choices, Smash and the two stat callables to `picker.show_offer`. `selected(id)` goes to `survival.choose(id)` once after release. Read `survival.waiting_for_choice()` before pausing. The picker consumes pointer events through the queue.
- Live F1 reads `survival.belt_stats()`. End-of-run display reads `survival.summary().belt_stats`. Both use first fifth, central three fifths and final fifth, excluding parcels. The means use actual kill positions. Time phases use active simulation seconds.

Systems reported 45 M03.1 checks, 30 retained checks and a seeded comparison. Art reported isolated headless and Compatibility presentation checks. These upstream suites were outside the Lead rerun. Historical M03 evidence remains under [m03](../m03/README.md). The variant-specific `scripts/integration/check_m03.gd` and `tests/qa/m03/{integrated,pace,soak}.gd` reference retired controls. Historical Sweep and spoilage expectations in `tests/combat/check_m03.gd` also belong to the old milestone. Use the M03.1 commands above for the current scene.
