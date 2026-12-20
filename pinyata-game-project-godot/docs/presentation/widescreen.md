# Widescreen conveyor · developer verification

Open `D:\GitDesktop_Repository\PinyataGameProject\pinyata-game-project-godot\project.godot` in Godot 4.8 Stable and press **F5**. The entry point is `res://scenes/main/Main.tscn`. A separate window starts at 1280×720. The editor may instead give the game a 992×620 embedded canvas. Measurements use the game canvas, excluding the editor chrome.

## Measured on Main

Each box is **x, y / width × height** in native viewport pixels, with the origin at top left. The deck uses the four corners at world Y = 0. The rails include the end rollers, their bands, long cream rails and red trim. The frame adds the navy base. Feet are counted separately. Decorative vats, floor, shadows, effects and HUD are excluded. Mesh bounds are conservative projections of the eight local bounding-box corners. Both samples use the normal HUD with Review and F1 closed, no shake.

| Canvas | Version | Deck | Rails and rollers | Frame including base |
|---|---|---|---|---|
| 992×620 | Before | 284.50, 101.14 / 549.00 × 394.80 | 274.09, 87.38 / 569.82 × 430.66 | 274.09, 87.38 / 569.82 × 442.39 |
| 992×620 | Updated | 88.20, 103.99 / 815.59 × 405.40 | 72.74, 87.82 / 846.52 × 454.36 | 72.74, 87.82 / 846.52 × 462.43 |
| 1280×720 | Before | 335.02, 89.20 / 735.97 × 529.25 | 321.06, 70.76 / 763.88 × 577.33 | 321.06, 70.76 / 763.88 × 593.05 |
| 1280×720 | Updated | 120.97, 123.03 / 1038.05 × 475.23 | 101.29, 103.50 / 1077.42 × 536.04 | 101.29, 103.50 / 1077.42 × 546.98 |

The projected footprints including feet changed from 569.82 × 463.13 to 846.52 × 494.51 at 992×620 and from 763.88 × 620.85 to 1077.42 × 588.90 at 1280×720. The original measurements were taken before editing production files in this shared checkout. The earlier uncommitted state is not represented by Git HEAD.

| Canvas | Deck width share | Deck aspect | Deck centre in pixels |
|---|---|---|---|
| 992×620 | 55.34% → 82.22% | 1.39 → 2.01 | (559, 298.54) → (496, 306.69) |
| 1280×720 | 57.50% → 81.10% | 1.39 → 2.18 | (703, 353.83) → (640, 360.64) |
| 1920×1080 | 82.22% updated | 2.18 | (960, 548.43) |

## Cause and correction

The prior desktop layout reserved 254 px on the left, 128 on the right and 54 below. That shifted the centre 63 px right. The factory's 54° height fit and Assembly's second fit both constrained zoom. The old design viewport was 1280×800 and the initial window 1152×720.

Review now reserves a 68 px footer, stacked into 164 px below 560 px width. Opening F1 or Review temporarily reserves space for the drawer. Closing it restores the same view. Factory fits the available rectangle once using identical orthographic render and aiming cameras. Pitch is 34° at 16:10 and 31° at 16:9, returning to 54° on portrait phones. The shallower plinth and shorter legs sit on a raised factory floor. Assembly supplies the projected deck to the one-tap perk tiles.

The belt still runs along +Z from −6.75 to +6.75 m with 12 m across X. Nominal crossing time is 13.5 / 3 = 4.5 active seconds. M03.2 tuning ID was `86084ccebde94f15`. Characters, bat and impact meshes use the same 3D projection. A world-space circle looks foreshortened on the angled surface. Shake offsets only the render camera. The full playable surface is visible. Beyond the rails, an effect centred at the edge can extend outside the window or behind the footer. The camera stays fixed while striking to preserve pointer mapping.

## Reproduce locally

From a PowerShell session in the active project, use the console sibling of the configured editor. The process-local data paths keep test records out of player history. Use a fresh shell for a normal playtest.

```powershell
Set-Location 'D:\GitDesktop_Repository\PinyataGameProject\pinyata-game-project-godot'
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) '.godot\framing-check'
$env:LOCALAPPDATA = $env:APPDATA
& $g --version
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 420
& $g --headless --path . --fixed-fps 60 --script res://tests/presentation/framing.gd
& $g --audio-driver Dummy --disable-vsync --path . --fixed-fps 60 --script res://tests/presentation/framing.gd
& $g --headless --path . --fixed-fps 60 --script res://tests/qa/m032/events.gd
```

Godot `4.8.stable.official.6b1d9928d` launched with OpenGL compatibility on an RTX 5080 and returned 0. Both geometry runs reported **896 checks, 0 failures**. The windowed run opened at 1280×720. Headless Godot initially reports a 64×64 dummy window. The test sets and confirms every measured size after startup.

The probe loads the configured Main, waits for the bat to initialise, then suspends Assembly ticks during deterministic measurements. It resizes one live scene through 992×620, 1280×720, 1920×1080, 844×390, 390×844, 320×568, 568×320, 640×360, 1152×648 and back to 992×620. It checks camera agreement, corners and midpoints through Main to the bat, base and boosted circumference samples, shake isolation, projected animal meshes at opposite corners, HUD and button bounds, late-run labels, perk bounds, tile hit tests and the two drawers. The normal gameplay events fixture returned `fixture_errors=0` across 12 checks including late grouped hits, theft, XP, Overdrive and restart.

The historical M02 fixture `scripts/effects/check_smash.gd` still fails two legacy assertions for sequential pops at ticks 4, 8 and 12. The current grouped hold resolves on tick 7 for that fixture. Neither the effects implementation nor that test was changed. Windows also printed its existing root certificate store warning. No network access was used.

For independent review, try the entry and exit corners with **H** on, toggle **F1** and **Review**, and resize while choosing a perk. Check readability, bat lift near the far edge and overlapping animals in live motion. Physical touch, subjective presentation and extreme off-deck effect extents still need human review.
