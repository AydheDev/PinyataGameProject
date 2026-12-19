# M1-06 capacity and playable assembly

The shared project at `D:\Personal\Git\PinyataGameProject\project.godot` starts
`res://scenes/main/Main.tscn`. Main loads `scripts/integration/assembly.gd` directly.
No separate assembly scene or changes to the foundation are required.

## Run the review project

Use PowerShell. The two environment variables keep Godot runtime caches inside this checkout for this shell.

```powershell
Set-Location 'D:\Personal\Git\PinyataGameProject'
$godot = 'C:\Users\pdziubek\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
$env:APPDATA = "$PWD\build\M01\runtime"
$env:LOCALAPPDATA = $env:APPDATA
& $godot --path . --log-file build/M01/review.log
```

Move the pointer or drag on the belt to aim. Swinging is automatic. Use F1 for metrics,
H for radius, Space to pause or resume and R to reset. Up/down adjust travel speed,
right/left increase/decrease density and +/- change power. The Review controls drawer
also exposes these actions. Current damage is the powered centre hit. HP shows current
and maximum for the sampled animals. Escape percentage uses current HP as its denominator.

**Windows x64 export blocked.** Before redirecting caches, the installed template folder
`C:\Users\pdziubek\AppData\Roaming\Godot\export_templates\4.8.stable\`
had neither `windows_release_x86_64.exe` nor `windows_debug_x86_64.exe`.
No bundled template was found in the project or alongside the executable.
There is no standalone build. `build/M01` contains local logs and runtime data.
The Godot project above is the review artifact. A future release export needs the
matching template and a Windows Desktop x86_64 preset. No installation was attempted.

## Runtime and forecast contract

Assembly calls Environment, Population and Bat in that order each unpaused physics tick.
Main projects aim through the stable camera. Population resolves each contact synchronously.
Effects listens for contacts and destruction. Excess damage also drives camera shake.
Main counts births and both terminal outcomes. The existing Review panel reads
`main.assembly.metrics()`. Assembly adds damage and a warning when the forecast hits a limit.
Sampling runs every 0.25 simulation seconds, on pause and on tuning changes. Counters can
lead cached HP by one sample period. Restart replaces the whole scene.

`scripts/systems/capacity.gd` exposes `forecast(settings, bat_snapshot, population_snapshot, trace)`.
Trace defaults to false. Enable it for predicted contacts and final HP by ID. For a
consistent comparison use the same ordered snapshots and settings.

1. Copy each target's values. Use the bat's actual next contact delay and interval.
   Drop broken targets and targets past individual exit times before each swing.
   Equality is playable with the same 1 ns clock tolerance as the live bat.
2. Project belt travel with snapshot velocity. Integrate side velocity with exponential
   drag of 3.5 per second. Assume unchanged speed and power. Ignore new births,
   subsequent impulses, wall bounces, collision corrections and subframe differences
   between population movement and contact timing.
3. Try the current aim and up to 12 evenly spaced targets in population order,
   plus adjacent sample midpoints. Above 24 targets try six sampled targets and
   above 100 try three, skipping midpoints in both cases. For each aim, call
   Bat.predict with the same starting position, speed, response, bounds and time
   to contact. The live bat uses damped tracking without a separate speed cap.
4. Choose one reachable centre with greatest immediate useful damage. Equal scores
   prefer the centre closest to a target, then candidate order. Carry the winning
   position and velocity forward even on misses. Apply the shared radial hit curve
   once per target. Every valid weak hit removes all remaining HP. Otherwise cap
   damage at remaining HP. Keep expired HP in the final sum.
5. Report useful damage as starting HP minus leftover HP. Zero escape is Manageable.
   Positive escape up to and including `settings.at_risk_fraction` (default 0.10) is
   At risk. Larger fractions are Overloaded. An empty belt has zero escape.

This is a greedy estimate of one attainable sequence under those assumptions. It can
miss better routes and actual player outcomes will differ. Copying and summing cost
linear time and space in the population size. The search stops before a swing would
exceed 32,000 candidate and application checks or 128 swings. When capped, all unresolved
HP counts toward escape, which can overstate pressure on slow, crowded belts. Forecast
results never control spawning or gameplay.

## Reproduce local checks

Use the same PowerShell setup. The bounded window run tests direct launch.
For each script check the final summary as well as the exit code.

```powershell
& $godot --path . --log-file build/M01/launch.log --headless --fixed-fps 60 --quit-after 480
& $godot --path . --log-file build/M01/window.log --quit-after 300
& $godot --path . --log-file build/M01/capacity.log --headless --script tests/capacity/check_capacity.gd
& $godot --path . --log-file build/M01/assembly.log --headless --fixed-fps 60 --quit-after 1000 --script tests/capacity/check_assembly.gd
& $godot --path . --log-file build/M01/assembly-window.log --fixed-fps 60 --quit-after 1000 --script tests/capacity/check_assembly.gd
```

Godot 4.8.stable.official.6b1d9928d ran 191 capacity checks with zero failures.
The fixed contact at (-4, 0) returned 10.5 HP, 3.5 useful and 7 escaping.
Final HP was 3 for the turtle, 0 for the grazing bird and 4 for the donkey.

Each row below measures 40 warmed headless forecast calls on synthetic snapshots.
Timings include copying and planning, excluding scene snapshot creation, rendering,
physics and UI. They describe this machine only.

| Targets | Speed (m/s) | Median (ms) | p95 (ms) | Worst (ms) | Swings | Capped |
| ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 12 | 2.45 | 0.333 | 0.360 | 0.445 | 10 | No |
| 100 | 2.45 | 1.240 | 1.630 | 1.659 | 11 | No |
| 400 | 2.45 | 3.104 | 3.480 | 3.782 | 11 | No |
| 400 | 0.25 | 6.972 | 7.245 | 7.348 | 19 | Yes |

The integrated fixture passed 22 checks headless and windowed. It dispatches review
actions and a projected aim through game interfaces. It checks camera selection, overlay,
live snapshot and RNG isolation, exit, impact marker, group damage, duplicate rejection,
feedback creation and cleanup, pause, power tuning, resume, restart and automatic play.
The Windows root certificate store diagnostic persisted across runs. No blocking script
or resource error appeared. Independent QA, device input, subjective visuals and play
feel remain for review. These checks do not grant milestone acceptance.
