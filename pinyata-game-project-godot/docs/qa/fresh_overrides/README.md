# Fresh-process component override QA

**42 independent checks passed** on the integrated Godot 4.8 candidate. The save process wrote a disposable map, independent catalogue, and five component scenes. A different graphical process reopened and played them. Two direct graphical launches also exited 0. The owner level, menu, default catalogue, bird resource, and original bat and effect scenes matched their starting SHA-256 hashes.

| Test | Observed |
| --- | --- |
| Save and cold reopen | Seven authoring checks passed. The copy retained a shifted and rotated manual perspective camera, FOV 11.7 degrees, size 10.15 and both offsets. Resize to 992x620 and 1280x720 and shake recovery preserved the authored shot. |
| Bat, model and effects | Saved grip and visual anchor edits both survived startup and restart. Local gameplay dispatched mouse and simulated touch. Live strike centres matched the actual animated marker at all three samples, including after restart. The actor scene marker and donkey visual loaded for the overridden bird. The replacement effects scene supplied 0.083 s single hold and its burst used a blue palette and five paper pieces. |
| Economy | The 7 HP non-weak bird survived the first timed strike and broke on the second. It paid 37 score and 37 XP. A second bird's escape reduced score to 26 while XP stayed 37. |
| Restart and isolation | The restart reloaded the saved copy with the same tuning ID, zero score and the new components. Reopening the original restored the weak 0.5 HP bird with original model, 10 reward and 5 theft. |
| Diagnostics | The prior run header retained the custom HP, reward and theft, and F1 displayed variant tuning ID 4044840f228a9860. The original reported 1eb1d1ab576ca775. |
| Default Main menu and play | Mouse Play loaded CandyFactory. Direct graphical launches of the canonical map and the saved copy exited 0. At 1280x720 and 1920x1080 the viewport and deck widths matched. The live bird crossed in 4.50 active seconds. A controlled default group awarded 80 score and XP. An ordinary-radius grazing weak bird was included. |
| Overdrive and invalid reference | Controlled parcel groups activated live Overdrive scenery and the audio state in Dummy mode. A separate run removed bat_visual in memory. Main reported Missing or empty bat_visual scene and left simulation inactive. |

At 1920x1080 the current deck depth measured 581.20 px versus 615.20 px in the prior edge-to-edge snapshot. Width still filled the viewport. The responsive camera currently carries the authored design shot through the resize. The manual perspective fixture frames a smaller belt as authored. [Runtime log](run.log) | [Default-override difference](variant.png) | [Overdrive render](overdrive.png) | [Expected missing binding](bad-binding.log)

The save, gameplay and invalid-reference checks returned 7, 34 and 1 passes respectively. The earlier Lead suites were used as upstream evidence. They were not rerun here. Timing, locations, gifts and perk choice in the fixture are scripted. Manual editor use, touchscreen hardware, subjective audio and long-running leak checks remain unverified. The authored schedule still uses the existing named species and positive parcel. Some rings and audio remain procedural. A visual-only edit at the same scene path can keep the same tuning ID. Windows logged the existing certificate-store diagnostic.

## Reproduce

Use the local editor's adjacent Godot console from the nested project. This fixture writes only into this QA folder and isolates user data from owner playtests.

~~~powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) 'docs/qa/fresh_overrides/runtime'
$env:LOCALAPPDATA = $env:APPDATA
& $g --headless --path . --script tests/qa/fresh_overrides/check.gd -- --author
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 1400 --script tests/qa/fresh_overrides/check.gd
& $g --headless --path . --quit-after 120 --script tests/qa/fresh_overrides/check.gd -- --bad
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 150 res://scenes/levels/CandyFactory.tscn
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 150 res://docs/qa/fresh_overrides/variant.tscn
~~~
