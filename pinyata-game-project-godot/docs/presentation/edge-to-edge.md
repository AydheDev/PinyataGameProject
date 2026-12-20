# Edge-to-edge conveyor

Open the active `pinyata-game-project-godot/project.godot` in Godot 4.8 Stable and press **F5**. Main starts at 1280×720 in a separate window and uses the actual canvas when embedded or resized.

| Canvas | Previous active deck width × depth | Current active deck width × depth | Current rail span X |
|---|---:|---:|---:|
| 992×620 | 815.59 × 405.40 | 992.00 × 346.99 | −18.37 to 1010.37 |
| 1278×719 | Owner image shows roughly 762 px of outer belt | 1278.00 × 386.88 | −23.67 to 1301.67 |
| 1280×720 | 1038.05 × 475.23 | 1280.00 × 387.47 | −23.70 to 1303.70 |
| 1920×1080 | 1578.56 × 722.68 | 1920.00 × 615.20 | −35.56 to 1955.56 |

These are native game pixels. The active deck is measured at Y = 0, and the rail span uses conservative projected mesh bounds. The earlier developer measurements are preserved in [Widescreen conveyor](widescreen.md). The 1278×719 reference is the supplied image and uses a different measurement.

- `scripts/environment/factory.gd` sets one orthographic scale from the 13.5 m path length and viewport width. Camera pitch fits all 12 m of playable depth between the upper clearance and footer. It is 19.91° at 1280×720. Render shake remains separate from the aiming camera. The deck, rails and plinth overscan by 0.25 m at each end to cover shake.
- `scripts/core/review.gd` retains the HUD footer and overlays F1 and Review without shifting the scene. F1 text passes aiming input through. The scrollbar and open Review controls remain interactive.
- `scripts/integration/assembly.gd` refits on resize and anchors the perk cards to the stable deck with their six-pixel viewport inset.

At 3 m/s, travel from Z = −6.75 m to +6.75 m takes 4.5 active seconds. Godot reported tuning ID `86084ccebde94f15`. Animals straddling the entry or exit, edge swings and impact effects can extend off-screen. Short landscape windows produce a shallower projected strip. Physical touch and subjective readability still need playtesting.

## Reproduce

Run in the active Godot project directory. The data path isolates test history.

```powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) '.godot\full-width-check'
$env:LOCALAPPDATA = $env:APPDATA
& $godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 420
& $godot --headless --path . --fixed-fps 60 --script res://tests/presentation/framing.gd
& $godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --script res://tests/presentation/framing.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/qa/m032/events.gd
```

Godot 4.8 Stable `6b1d9928d` exited 0 on direct graphical launch and both framing runs. Each run passed 1,502 checks covering desktop and phone sizes, full-width geometry and shake, edge mouse and simulated touch, F1, perk and HUD bounds, animal depth and a real spawn-to-exit cycle. All 12 gameplay checks passed. Windows printed the existing root certificate store diagnostic.

The prior independent QA fixture and report use the previous width target. The current developer fixture exercises the edge-to-edge target. For the new QA pass, check moving animals and the bat at both edges, aiming through F1 and a held perk offer while resizing.
