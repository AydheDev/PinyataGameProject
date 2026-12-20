# Edge-to-edge conveyor QA

**Pass for belt coverage and targeting.** Godot Main passed 243 checks on the integrated candidate. The deck and both rails reached the first and last game pixels across the sampled depths and shake poses. No end caps were visible. The near-exit bat and timing cue can still crop, including while a strike remains available.

## Before and after

Dimensions are native game-window pixels. Before values are from the Lead's handoff and the prior widescreen QA. The roughly 762 px figure at 1278x719 is the outer span in the owner's embedded reference image. The other historical figures measure the active deck, so the image value has a different basis.

| Actual canvas | Before | Active deck after, width x depth | Uncovered left/right pixels |
| --- | --- | --- | --- |
| 1278x719 live | about 762 px outer span, owner image | **1278.00 x 386.88** | 0 / 0 |
| 1280x720 default and resized | 1038.05 x 475.23 | **1280.00 x 387.47** | 0 / 0 |
| 1920x1080 live | 1578.56 x 722.68 | **1920.00 x 615.20** | 0 / 0 |
| 992x620 live | 815.59 x 405.40 | **992.00 x 346.99** | 0 / 0 |

The window and viewport matched exactly with a 1:1 canvas transform. The 1278x719 check used a standalone game window at the owner's exact canvas size. Editor embedding and the surround were outside this check. The full 12 m playable depth remained inside the canvas and clear of the normal HUD. Pitch was 19.91 degrees at both near-16:9 720p sizes, 21.13 degrees at 1920x1080 and 23.17 degrees at 992x620. [Lead handoff measurements](../../presentation/edge-to-edge.md)

The fixture renders the actual deck and rail meshes with temporary flat identification colours, then restores the original materials. It reads the first and last matching pixels on five deck rows and at the top of both rails. There were **105 row observations** across default launch, the four resizes and three shake conditions. Each had zero uncovered pixels on either side. The two imposed shake poses shifted the rendered geometry in opposite horizontal directions, up to about 0.15 m, while aim stayed tied to the stable camera. Separate unmodified game-only frames show the standard materials. [Raw rows and checks](check.log)

## Gameplay verification

- The next naturally scheduled bird spawned at world Z -6.75 m and projected to canvas X 0. A controlled bird crossed the whole visible path in **4.50 active seconds**, emitted one escape and was freed. Pause stopped position and the population clock. The frames show the moving bird straddling the left and right edges as expected. [Entry](travel-entry.png) | [Exit](travel-exit.png)
- Mouse and simulated touch reached the centre and all near-corners during shake at every resized size. The live Main scene also resolved six controlled bird hits, one with each input type near both ends and at centre. Worst live strike-centre error was below 0.00006 m. These hits used normal combat with controlled spawn positions and timing.
- F1 left the camera transform and playable rectangle identical, and both input types targeted through the diagnostics text. The interactive scrollbar still owns its own area. The actual picker stayed open during resize to 992x620, followed the deck with a 6 px inset, and accepted one simulated touch selection. The tuning fingerprint remained **86084ccebde94f15** after restart.

## Visual limitation

At 1280x720, aim near the right edge before a swing. The viewport capture shows the timing cue clipped and the raised bat outside the visible canvas at that phase. The subsequent hit still resolved at the intended point. Verify that the remaining feedback is sufficient during a manual playtest, especially on the exit side. The four documented desktop sizes were measured. Physical touch, embedded-editor behaviour and subjective readability remain unverified. [Exit-side aim](aim-exit.png)

[1278x719 game only](belt-1278x719.png) | [1280x720 game only](belt-1280x720.png) | [1920x1080 game only](belt-1920x1080.png) | [992x620 game only](belt-992x620.png)

## Reproduce

From the nested Godot project, use the console sibling of the configured editor. The QA data folder isolates test histories.

~~~powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) 'docs/qa/edge_to_edge/runtime'
$env:LOCALAPPDATA = $env:APPDATA
& $g --path . --audio-driver Dummy --disable-vsync --quit-after 180 --log-file docs/qa/edge_to_edge/direct.log
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 1500 --log-file docs/qa/edge_to_edge/check.log --script tests/qa/edge_to_edge/check.gd
~~~

Both processes exited 0 under Godot 4.8.stable.official.6b1d9928d with Compatibility/OpenGL on RTX 5080. The known Windows root certificate-store diagnostic was present. QA changes are limited to this evidence directory and the companion fixture in `tests/qa/edge_to_edge`.
