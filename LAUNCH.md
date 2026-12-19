# Play M02 Survival

Open [project.godot](pinyata-game-project-godot/project.godot) in Godot 4.8 and press F5. The main scene is `res://scenes/main/Main.tscn`.

To launch directly from PowerShell, run the following commands.

```powershell
Set-Location 'D:\Personal\Git\PinyataGameProject\pinyata-game-project-godot'
$godot = 'C:\Users\pdziubek\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
& $godot --path .
```

Aim ahead of the animals on the left-to-right conveyor. The bat keeps its automatic beat. The contracting ring turns gold in the last 120 ms before contact. Click or tap once during gold. Cyan confirms the next strike is boosted. At starting power its centre deals up to 4.95 damage and its radius is 2.90 m. Release before trying to boost again.

Birds, donkeys and turtles award 10, 20 and 30 points. Smash the ribbon parcel marked **+** for 50 bonus points. Let the spiked drum marked **×** pass. Each escaping animal fills one mistake slot. Breaking a drum fills three. Escaping props cost nothing. At 12 mistakes the run ends. Choose **Play again** or press **R**.

| Control | Action |
| --- | --- |
| Review controls | Open labeled buttons for every review action. Tab moves focus and Enter activates a button. |
| Space | Pause or resume simulation. Review controls stay available. |
| R | Restart with Inspector defaults, fresh counters and a closed review panel. |
| Up / Down | Increase / decrease belt speed by 0.25 m/s. |
| Right / Left | Increase / decrease density by multiplying the mean spawn interval by 0.8 / 1.25. |
| + / − | Increase / decrease power by 0.25. Equals and keypad plus/minus also work. |
| F1 | Toggle health, expected damage, escape forecast and rolling load. |
| H | Toggle impact radius. |
| Move mouse / touch and drag | Aim on the belt. Swings are automatic. |
| Left click / fresh touch | Boost the next strike during gold. Holding or dragging does not repeat the boost. |

## Tune the run

Open the following resources under `res://resources/configuration/` in the Inspector.

| Resource | Settings |
| --- | --- |
| `defaults.tres` | Belt dimensions and speed, base spawn spacing (0.72 s), swing interval (0.65/1.15 s), tracking, damage, radius, shake and species weights. |
| `combat.tres` | Timing window, boosted damage (1.65×), radius (1.35×), obstacle HP, direct-hit radius and graze fraction. |
| `survival.tres` | Points, mistake costs and limit, opening spacing multiplier, ramp duration and obstacle shares. Survival drives the obstacle chances in the assembled game. |

Opening spacing averages 1.26 s, with at least 1.5 s to the first spawn. After 18 s it eases toward 0.72 s, reached at 90 s of simulation. Parcels begin entering the mix after 12 s and drums after 30 s. Manual density changes scale the ongoing schedule.

The Effects scene exposes the hold per kill (65 ms) and maximum group hold (260 ms). Poses pop sequentially while belt, bat, spawn and survival clocks wait. Every contact gives camera feedback, including misses. The projection camera stays steady. Manual pause also freezes presentation. Restart reloads the entire run.

## Reading the balance overlay

Load divides active animal HP by the useful damage forecast before those animals escape. A 1.00x reading means the forecast can cover all current animal HP. At 1.25x, it expects to cover 80%. Empty belts show 0.00x. F1 shows parcel and hazard HP separately. Prediction includes the current armed boost and assumes ordinary subsequent swings. It omits future spawns and may miss better aim choices.

The rolling view shows average active HP and the ratio of summed HP to summed forecast damage over the last 30 seconds of play. Restart to clear history. The forecast caps damage at remaining HP, so a 1.00x reading cannot show how much spare time you have.

## Reproduce the launch checks

```powershell
& $godot --version
& $godot --headless --path . --quit-after 90
& $godot --headless --path . --fixed-fps 60 --script scripts/integration/check_m02.gd
& $godot --path . --fixed-fps 60 --script tests/qa/aspects.gd
& $godot --headless --path . --fixed-fps 60 --script tests/combat/check_timed_strikes.gd
& $godot --headless --path . --fixed-fps 60 --script tests/balance/check_rules.gd
& $godot --headless --path . --fixed-fps 60 --script tests/capacity/check_capacity.gd
& $godot --headless --path . --fixed-fps 60 --script scripts/effects/check_smash.gd
```

The M02 integration fixture passed 32 checks in both headless and windowed Godot 4.8. The controlled group scored 30, with pops on ticks 4, 8 and 12 at 60 Hz. A later mixed swing ended at 80 points and 12 mistakes. The phone-size Play again button restarted the run. An unattended run reached game over through natural escapes, with the bat and survival clocks within one physics tick. Restart during paused hit-stop cleared the hold, pointer and effects. The fixture injects Godot input events.

The window test exercised the review drawer and aiming at 1152×720, 390×844 and 844×390. The closed Review button measured 131×44 pixels in each. The component checks passed 25 timed-strike cases, 17 survival/forecast cases, 194 capacity cases and the smash presentation fixture. Physical touchscreen usability and subjective timing still need playtesting.

The local export templates directory was empty. For Windows review use the project launch above. The engine logged a Windows root certificate store read error on startup and continued to run offline.

[QA report](pinyata-game-project-godot/docs/qa/M1-07.md) · [Specialist contracts](pinyata-game-project-godot/docs/foundation/contracts.md) · [Initial checkout and verification](pinyata-game-project-godot/docs/foundation/baseline.md)
