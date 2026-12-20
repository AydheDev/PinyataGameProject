# Saved map edit verification

The playable map passed the save, reopen and run check. The owner map, menu and shared scenery source checksums were identical before and after. QA created one disposable level under this evidence directory and used isolated Godot user data.

## What passed

| Check | Observation |
| --- | --- |
| Authored map before play | The instantiated scene contained owned, visible deck, trims, supports, floor and mixer meshes before it entered the scene tree. The map and saved camera references resolved. The default menu's Play button opened this same map. |
| Edits saved and reopened | A fresh process reopened the saved scene. The belt translation and 13.18-degree yaw persisted. Floor placement and the private slab dimensions persisted. Only the edited north trim turned blue. The opposite rail and original source retained their colour. |
| Individual props | The duplicated mixer kept its separate position and 41-degree yaw. The newly instanced mixer under Decorations remained separate. The renamed support and its mesh survived. The removed support and mixer stayed absent. All 35 authored map/decor mesh paths matched at startup, after gameplay and after restart. |
| Manual camera | With Responsive Framing off, the authored transform, orthographic size and horizontal offset survived reopening, changing the window from 1920x1080 to 1280x720, and restarting. The edited shot shows the finite deck ends. The default responsive map filled the width at both 16:9 sizes. |
| Runtime on the edited belt | Real viewport mouse and simulated touch reached two different points on the rotated deck. Each killed exactly one controlled target. Strike centres and the animated bat marker agreed within 0.001 m on that plane. The default and edited paths each took 4.50 active seconds, with the spawn and escape positions on their respective world-space planes. Tuning remained 86084ccebde94f15 at launch. |
| Overdrive and restart | An actual parcel hit with a run-local test payout entered Overdrive. One simulated touch chose the pending perk. The saved floor, deck, lamp and all three mixers reflected Overdrive. R reloaded the saved copy and reset play state and presentation. Escape returned to the menu. |

[Save log](save.log) | [Runtime log](run.log) | [Disposable edited scene](edited-copy.tscn) | [Protected source hashes](source.sha256)

The visible deck on the default map measured 1280.00 x 387.47 px at 1280x720 and 1920.00 x 615.20 px at 1920x1080. Direct graphical launch of the canonical level and the edited copy exited 0. The fixture added 8 save checks and 74 graphical checks with zero failures. The Lead's focused headless level test independently ran here with 63 checks and zero failures. [Upstream fixture run](upstream-level.log)

[Default game render](default.png) | [Edited game render](edited.png) | [Edited Overdrive render](edited-overdrive.png)

## Reproduce

Run in the nested Godot project. The fixture uses native Godot scene serialization and reopens the file in a separate process. The save command replaces the disposable copy in this evidence directory.

~~~powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$g = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) 'docs/qa/saved_map/runtime'
$env:LOCALAPPDATA = $env:APPDATA
& $g --headless --path . --script tests/qa/saved_map/check.gd -- --save
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 1400 --script tests/qa/saved_map/check.gd
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 150 res://scenes/levels/CandyFactory.tscn
& $g --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 150 res://docs/qa/saved_map/edited-copy.tscn
& $g --headless --path . --fixed-fps 60 --script res://scripts/integration/check_level.gd
~~~

Godot 4.8.stable.official.6b1d9928d used Compatibility OpenGL on an RTX 5080. The known Windows root certificate-store diagnostic appeared. These are automated scene-API and game-viewport checks. Manual editor selection, Inspector gestures, physical touch and audio were outside this verification. For the editor workflow, use Save Scene As on CandyFactory, edit the copy, save, reopen and press F6. [Editing guide](../../EDITING.md)
