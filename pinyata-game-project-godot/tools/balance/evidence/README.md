# Balance Studio integration verification

Godot 4.8 Stable `6b1d9928d`, graphical OpenGL Compatibility on NVIDIA GeForce RTX 5080, dummy audio. The Windows launcher opened the balance scene and logged all 281 fields. The same scene was used by the graphical fixture. The integration checks exercise Godot controls and signals in the running scene, including keyboard events and actual dialog buttons. No manual editor keypress or physical device session was observed.

| Phase | Passed | Observed |
| --- | ---: | --- |
| Preview | 49 | All eight cards, all 281 field controls, three column views, keyboard shortcuts, simulated builds, a smaller offer, invalid ranks and five tabs at 960×660, 1280×720 and 1550×900. |
| Edit | 25 | A fresh inherited level with private copies of ten resources. Rejected malformed numbers, invalid encounter totals and duplicate pair members. Changed five valid values, saved and reloaded a preset, cancelled a review and applied through the dialog. |
| Restore in a fresh process | 13 | The actual level, progression and spawned donkey consumed the edits. Loaded the automatic backup, reviewed and applied the restore. |
| Verify in a fresh process | 9 | Gameplay again used the original five values. Each phase checked live source hashes. |
| Game regression | 109 | Headless M04 suite including menu, Play, perks and restart. |

The isolated example changed Heavy Hitter weight 1 → 1.75, additive damage 0.25 → 0.4, first XP cost 160 → 214, parcel chance 4% → 12% and donkey reward 20 → 57. The simulation used the normalized draw weight. The run tab read 24 preserved scripted histories from the baseline archive and displayed an individual run and a group of four compatible runs. The owner view defaults to local manual history. The archive is supplied by the test.

Initial checks found an empty-search filter defect, a run-browser layout overlap and a confirmation dialog extending below the screen. The fixes passed the final checks. The harness also corrected an assertion about normalized weights and the timeline node path. The images are rendered Godot viewports.

[Cards](cards.png) · [Rank preview](ranks.png) · [Build](build.png) · [XP](experience.png) · [History](history.png) · [Apply review](review.png)

## Repeat from the directory containing project.godot

Use one fresh PowerShell process. A unique fixture ID prevents overwriting a prior test. Each phase starts a new Godot process. Capture output goes to the isolated Godot user directory under `.godot/balance-workflow`.

```powershell
$editor=((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot=$editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA=Join-Path (Get-Location) '.godot/balance-workflow'
$env:LOCALAPPDATA=$env:APPDATA
[void](New-Item -ItemType Directory -Force -Path $env:APPDATA)
$fixture = 'run_' + [guid]::NewGuid().ToString('N')
& '.\tools\balance\Balance Studio.cmd' --smoke
foreach ($phase in 'preview','edit','restore','verify') {
    & $godot --path . --audio-driver Dummy --disable-vsync --quit-after 1800 --script res://tools/balance/tests/check_editor.gd -- $phase $fixture --capture
    if ($LASTEXITCODE) { throw "Phase failed $phase" }
}
& $godot --path . --headless --fixed-fps 60 --quit-after 450 --script res://tests/m04/check_synergies.gd
```
