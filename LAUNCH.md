# M03.2 | Smash and keep the factory running

Open [project.godot](pinyata-game-project-godot/project.godot) in Godot 4.8 Stable and press **F5**. Choose **Play** in the main menu. **Esc** leaves the run and returns to the menu. To skip the menu, open `res://scenes/main/Main.tscn` and press **F6**. See the [level and balance editing guide](pinyata-game-project-godot/docs/EDITING.md). For direct launch on the tested Windows machine, use PowerShell.

```powershell
Set-Location 'D:\GitDesktop_Repository\PinyataGameProject\pinyata-game-project-godot'
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot = $editor -replace 'win64.exe$', 'win64_console.exe'
if (!(Test-Path -LiteralPath $godot)) { $godot = $editor }
& $godot --path .
```

Open the project in the editor once to populate the local metadata used above. **F1** shows whether this run is recording. Normal play saves automatically to the game's local user data folder. To list playtests after closing the game, run the following command with the same PowerShell setup.

```powershell
& $godot --headless --path . --script res://scripts/diagnostics/history.gd
```

[History, filters, export and scripted baseline](pinyata-game-project-godot/docs/diagnostics/README.md) · [24-run reference](pinyata-game-project-godot/docs/diagnostics/baseline/README.md)

**Active playtest candidate** · F1 should show `Recording manual` and tuning `86084ccebde94f15`. Use **Project → Open User Data Folder** in Godot and open `playtests/v1/manual`. A run saves when it ends, you close the game or you press R. Scripted checks go in `scripted`. The recorder keeps incomplete sessions separate.

To compare completed manual runs with the starting seed and save a report, choose a fresh filename. Open the resulting file in `playtests/v1/exports`.

```powershell
& $godot --headless --path . --script res://scripts/diagnostics/history.gd -- --tuning_id=86084ccebde94f15 --seed=723 --bucket=30 --export=my-runs-01.json
```

Try the first offered card on one run and prioritize damage on another. Compare time to the first level, escape losses, the share broken past Entry, and how much of the reserve remains near five minutes. A quit or restart before then leaves survival at that point unknown.

## Play

Move the mouse or touch and drag to aim the automatically swinging bat. **Left-click or tap on gold** for a stronger Smash. Mint confirms an armed swing. Violet marks a late opportunity. The window opens 120 ms before contact and closes 100 ms after contact. Release between attempts. A late tap can improve the same swing once, including during a short freeze on a kill.

| Target | Candy earned on destruction | Candy stolen on escape |
| --- | ---: | ---: |
| Bird | 10 | 5 |
| Donkey | 20 | 10 |
| Turtle | 30 | 15 |
| Ribbon parcel | 50 | 0 |

Earnings add to score and XP and replenish the reserve. Escape losses reduce score and reserve independently down to zero. Earned XP and perks stay with you for the run. The loss label shows the amounts actually taken. At zero reserve the final summary appears. **Play again** or **R** starts fresh.

A full starting meter holds 150 candy. Build to 300 (200%) to activate **Overdrive**. The beat accelerates, the factory lights pulse and music follows the bat. Animal points increase by 50%, attack frequency by 40% and radius by 35%. An extra stream adds 15% to the animal arrival rate. Earnings refill 22% of their value during Overdrive. The longer the burn continues, the faster it drains. Normal play resumes at 100%.

## Choose a perk

Each card shows its effect and rank. Click or tap once to choose. A group smash freezes once for 60 ms times the square root of kills, capped at 150 ms, then the group bursts together.

The first upgrade costs 160 XP. Subsequent costs grow by 1.80× for three steps, 1.55× for four and 1.32× thereafter, capped at 12,000 XP per level. Parcels retain their 4% bonus pick chance. Play and drain wait until all picks are made. Offers contain up to three distinct perks. Once all limits are reached XP continues without further interruptions.

Each rank multiplies a perk's draw weight by 0.55. The first tag sets the draw group. All tags count against shared limits of 3 area, 5 damage, 2 speed and 3 candy ranks. Earthquake uses one area and one damage slot. Individual limits also apply.

- **Queued choices** - Each new offer takes a fresh press. The heading shows remaining picks when several are pending.

## Review a run

| Control | Action |
| --- | --- |
| Space or Pause / Resume | Freeze or resume play and sound. The picker controls its own pause. |
| R | Restart, including from pause or a perk offer. |
| Review | Show or hide review controls. |
| F1 or Run stats | Show or hide belt diagnostics, forecast, timing and live tuning. Scroll to see the full panel on smaller screens. |
| H | Show or hide the impact radius. |
| Up / Down | Increase / decrease belt speed. |
| Right / Left | Increase / decrease spawn density. |
| + / - | Increase / decrease power. |

**Read the location report from left to right.** Entry counts kills in the first 20% of the belt, Middle the next 60%, and Exit the last 20%. Mean is the average distance travelled at destruction, with 0% at spawn and 100% at escape. A dash means there were no animal kills. Parcels are excluded. The report shows the whole run, the first 30 s, 30 to 90 s and 90 s onward. These are active simulation seconds. Pauses, card choices and kill freezes do not advance them.

Compare the opening mean and escape count across runs with the same seed. A low mean and few escapes show that animals are being removed near entry. A rising mean and more escapes show pressure building. The middle zone spans three times as much belt as either end. The forecast estimates useful damage against current animals and omits future spawns, refills, taps and choices.

## Tuning

Open these Inspector resources under `res://resources/configuration/`. Review controls affect the current run.

| Resource | Parameters |
| --- | --- |
| defaults.tres | Run seed (723), dimensions, speed, spacing, weights, beat, tracking, radius, power and shake. |
| encounter_schedule.tres | Bird, donkey and turtle shares move from 40/47/13 through 32/48/20 at 30 active seconds to 25/45/30 at 90 seconds. |
| combat.tres | Early and late windows, timed damage and radius, parcel durability. |
| survival.tres | Fixed theft per animal, reserve, drain, rewards, arrival schedule, Overdrive burn escalation and bonus animal rate, parcel share and extra-pick probability. |
| progression.tres | XP curve and cap, eight perks, tag weights and limits, individual weights and limits, repeat factor and inheritance from player to bat to Smash. |

The audio node in `scripts/audio/factory_audio.gd` uses linear music and effect gains of 0.32 and 0.58. The local export-template directory was empty. Use the Godot launch above for review.

[M03.2 calibration and QA commands](pinyata-game-project-godot/docs/diagnostics/candidate/README.md) · [Earlier M03.1 evidence](pinyata-game-project-godot/docs/qa/m031/README.md)
