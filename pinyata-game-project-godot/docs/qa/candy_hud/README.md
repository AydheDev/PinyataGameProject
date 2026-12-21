# Candy machine HUD

The gameplay render shows the art checkout running at 1280 × 720. The test aimed the live bat at targets as they crossed the middle of the belt. Animals, candy, score and XP came from the active simulation.

[Gameplay render](gameplay.png)

Open CandyMachineHUD.tscn to edit the module positions, icons, fonts and colors. FlowHUD.tscn places it above the live game alongside the timing feedback. The SVG housings and liquid fills are in assets/ui/candy_machine.

| Godot 4.8 check | Local result |
| --- | --- |
| HUD and timer, headless | 64 passed |
| HUD and timer, graphical | 66 passed, including earned score and XP in the captured run |
| M04 synergies, headless | 109 passed |
| Presentation, headless at fixed 60 FPS | Passed |
| Legacy framing suite | 58 failures across 1,216 checks on this art candidate |

The HUD suite covers 992 × 620, 1280 × 720 and 1920 × 1080. It checks menu launch, live gauge and level values, mouse and touch aiming through the HUD, Review, F1, pause, perk selection, timer rollover, the final diagnostics timestamp and Play again. It also saves and reopens an edited label to verify that it survives in the editable scene.

The legacy framing failures involve the camera, world geometry, conveyor dimensions and edge targeting. Its HUD overlap and label checks passed. Physical touch hardware was outside this run. The Godot console reported a Windows certificate-store error and the focused checks completed.

From the Godot project directory, run the HUD suite with the local Godot executable and these arguments.

```
--headless --path . --fixed-fps 60 --script tests/presentation/check_run_timer.gd
```

For the gameplay render, run without `--headless` and append `-- --render-hud`. This writes gameplay.png beside this note. Use a dedicated local Godot user-data directory to keep test run history separate.
