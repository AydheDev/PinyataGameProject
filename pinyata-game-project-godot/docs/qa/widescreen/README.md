# Widescreen verification

The corrected Main scene passed **332 independent checks** in the graphical Godot 4.8 Stable build. The deck spans 81-82% of the desktop game canvas and stays clear of the normal HUD. Entry and exit rollers and the complete playable surface are visible.

## Before and after

These are native game-canvas pixels. The owner image shows a 992x620 game embedded inside the editor. Surrounding editor UI and blank space are outside that canvas. The independent run used standalone game windows. The Windows window size and Godot viewport agreed at each row, with a viewport transform scale of 1.

| Actual viewport | Deck width x height, before to after | Outer rails width x height, before to after | Deck width coverage, before to after | Final left/right margin, deck / rails |
| --- | --- | --- | --- | --- |
| 992x620 | 549.0 x 394.8 to **815.6 x 405.4** | 569.8 x 430.7 to **846.5 x 454.4** | 55.34% to **82.22%** | 88.2 / 72.7 px per side |
| 1280x720, default and resized | 736.0 x 529.3 to **1038.1 x 475.2** | 763.9 x 577.3 to **1077.4 x 536.0** | 57.50% to **81.10%** | 121.0 / 101.3 px per side |
| 1920x1080 | **1578.6 x 722.7** | **1638.4 x 815.2** | **82.22%** | 170.7 / 140.8 px per side |

The Lead measured the historical rows before editing. No 1920x1080 historical deck or rail dimensions were supplied. The final deck occupies 53.76%, 53.53% and 55.02% of canvas area, respectively. The independent fixture projects the real deck mesh's top corners and the mesh bounds of long rails, trim and end rollers. The rail bounds are conservative projected boxes. They exclude the plinth, legs, decorative vats, shadows and effects. [Lead measurements](../../presentation/widescreen.md) ? [Independent runtime log](check.log)

## Runtime findings

- **Framing and targeting passed.** Direct launch exited 0. Default 1280x720 measurements matched the later live resize to the same size. Inputs reached exact deck corners and centre using viewport mouse motion, simulated touch and simulated touch drag, including with render-camera shake. Worst aim error was 0.000008 m. Maximum sampled render shift was 17.54 pixels at 1920x1080. The rail bounds stayed on screen. Releasing touch over the HUD cleared the aiming finger and strike latch.
- **Alignment and controls passed.** A live bat at 1920x1080 reached the requested aim and three detected strike centres matched the animated contact marker. H displayed the 2.15 m guide. F1 and the Review drawer refitted the view with clear rails, then restored the closed-drawer fit. A live open perk offer followed the resized deck and accepted exactly one simulated touch selection. R freed the old scene and preserved the resized canvas.
- **Tuning and portrait regression passed.** The live tuning fingerprint remained `86084ccebde94f15` after reload. The 13.5 m belt at 3 m/s carried an untouched bird from entry to exit in 4.50 active seconds with zero clipped mesh samples at 1920x1080. At 390x844 the deck measured 320.6 x 230.6, with the rails visible and the normal footer clear. Corner and centre targeting passed there too.
- **Visual evidence.** The staged bird, donkey and turtle remain distinct, with no apparent nonuniform stretch. The desktop frames show the full playable span. Decorative vats are cropped at the top or bottom, and the footer can cover lower supports. These parts sit outside the aiming surface. The staged lineup verifies presentation at a controlled moment. Physical touch, editor embedding behaviour, subjective readability in busy play and rare effect combinations remain unverified.

[992x620 game only](game-992x620.png) | [1280x720 game only](game-1280x720.png) | [1920x1080 game only](game-1920x1080.png)

## Remaining visual limit

At the far-right aim limit, the projected guide centreline extends about 42, 44 and 81 pixels beyond the right edge at the three desktop sizes. The boosted radius projects about 87, 102 and 169 pixels outside. The measurements use the underlying world-space guide radius. This truncates part of an edge impact guide while leaving the belt and targeting available. At 1920x1080, aiming at the top-right exit corner also cropped the raised bat model. Its projected bounds crossed the screen edge in 40 of 40 sampled ticks in that pose sequence. The opposite corner had zero out-of-bounds samples. The exit-corner render shows the bat cropped at the top-right with the target area still visible. Verify bat visibility during owner playtest or adjust the presentation if the swing needs to remain visible at the edge. [Exit-corner game render](game-exit-corner.png)

## Reproduce

Run from `pinyata-game-project-godot` using the Godot console executable adjacent to the editor recorded in `.godot/editor/project_metadata.cfg`. The QA data directory isolates generated playtest history from owner records.

~~~powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) 'docs/qa/widescreen/runtime'
$env:LOCALAPPDATA = $env:APPDATA
& $g --path . --audio-driver Dummy --disable-vsync --quit-after 180 --log-file docs/qa/widescreen/direct.log
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 950 --log-file docs/qa/widescreen/check.log --script tests/qa/widescreen/check.gd
~~~

Godot reported 4.8.stable.official.6b1d9928d, Compatibility OpenGL on RTX 5080. The existing Windows root certificate-store diagnostic appeared on startup. Changes are confined to the widescreen fixture and evidence directories.

