# Edit a playable map in Godot 4.8

Open **`res://scenes/main/Main.tscn`** in the **Local** scene tree. This is the map launched by Play. Select **GameplayCamera** and enable **Preview** to see its authored shot. Save and press **F6** to play this map directly. **F5** opens `res://scenes/main/MainMenu.tscn`. **R** reloads the current map and **Esc** or **Review → End run / Menu** returns to the menu.

## Try a layout

1. Use **Scene → Save Scene As** to save a copy under `res://scenes/levels/`. Select **Main → World → CandyFactory → NorthVat**. Move it, rotate around Y, resize it, duplicate it with Ctrl+D or delete it. Each mixer has Inspector controls for phase, motion and Overdrive colour.
2. Drag `res://scenes/environment/components/scenery/MixerVat.tscn` onto **Decorations** to add another machine. You can also place your own scene there. Save and run with F6. Newly placed mixer and floor instances participate in Overdrive.
3. To use the copy from **Play**, open **MainMenu.tscn**, select **MainMenu**, drag the copied scene onto **Gameplay Level** and save. The same field switches back to Main.

## Where to edit

| Node in Main.tscn, relative to Main | What it controls |
| --- | --- |
| `World/CandyFactory/Conveyor` | Moving deck, its placement, rotation and scale. The base, both rails and eight support instances move with it. |
| `World/CandyFactory/Conveyor/NorthRail/Trim` | One rail's coloured strip. The opposite rail is SouthRail. The visible width depends on the camera you save. |
| `World/CandyFactory/Conveyor/NorthSupport1/Leg` | A single leg. Each support pivots at floor contact. |
| `World/CandyFactory/Floor/TiledSlab` | Floor geometry and tile shader. The floor and the two vats are independent of the belt. |
| `World/CandyFactory/KeyLight` and `WorldEnvironment` | Authored light and sky. Overdrive blends from these settings. Additional lights are independent. |
| `GameplayCamera` | Transform, Projection, Keep Aspect, Size or FOV, H Offset and V Offset. |
| `World/Simulation` | Keep Population, Bat and Effects as direct children. The catalogue can replace the placed Bat and Effects at launch. |
| `Review` | Flow Scene and Picker Scene supply the HUD and perk controls. |

Edit the instance root to change one placement. **Editable Children** exposes parts inside a placed scene. For one colour, select the part, open **Geometry → Material Override** and use **Make Unique** before editing. A vat shares paint between several parts. Editing the source scene changes instances that inherit those values. Use **Revert** on an overridden property to inherit it again. Keep the deck shader for motion and use **Shader Parameters → Surface Tint** to recolour it.

## Belt and camera

Move or rotate **Conveyor** as a unit. Use positive **Transform → Scale** along X for playable depth and Z for travel. For example, Z scale 1.25 gives a 17 m path at the default end margins. Scaling the assembly keeps its rails and supports attached. Editing the individual BoxMesh size affects only that piece, so align the other pieces manually if you use that method. Avoid mirrored or sheared deck transforms.

Gameplay uses the top of the deck, in metres. Local +Z runs from entry to exit. The full-width CandyFactory template uses a 14 m slab with 0.25 m margins. Main inherits the template with its own saved scale. **World → CandyFactory → End Margin** sets this inset. Keep enough clearance for shake. The simulation reads the saved geometry at launch. Save and restart after layout changes. Animals, impacts and aim use this same frame. Larger paths affect travel time and spawn density.

Select **GameplayCamera** in Main.tscn. Edit Transform, Projection, Size or FOV and enable Preview. The level owns the shot. No script fits the shot to the belt or HUD. Godot's Keep Aspect setting chooses which dimension stays fixed when the window changes. Orthographic zoom uses Size, so moving along the viewing axis will not zoom. Check the edges and footer with F6.

Shake adds temporary lens offsets. A non-current child projection follows the camera without those offsets for accurate aiming. Resize and restart preserve the saved shot.

## Change one level's assets

First save a copy of the map. On **Main → Scene Bindings → Catalogue** use **Make Unique**, then save that resource under a new name. The default is `res://resources/catalogue/default.tres`. Its external actor rows and scenes are still shared. Make each edited row unique and save copies of scenes and materials you intend to change. Save the map after reassigning resources.

- **Animal** — Expand **Catalogue → Actors** and locate the row by **Id**. Make that row unique. For example, change the donkey's **Base Hp**, **Collision Radius**, **Reward** or **Theft**. **Weak** guarantees one-hit destruction. Assign a saved Node3D to **Visual Scene** to change the live and frozen model together. Leave **Actor Scene** on the gameplay controller. The scheduler expects bird, donkey and turtle. The positive row is the parcel. Keep those four IDs and their classification.
- **Grip** — Open `res://scenes/player/Bat.tscn`, save a copy, adjust **Grip → Transform** and assign the copy to **Catalogue → Bat Scene**. For new art copy `res://scenes/effects/BatVisual.tscn` and set **Bat Visual**. Keep **ImpactAnchor** as a direct Marker3D child of the model. It sets the real strike point. Grip/Contact mirrors it for compatibility.
- **Effect** — Copy `res://scenes/effects/CandyBurst.tscn`, change **Palette**, **Paper Count**, **Candy Mesh** or **Paper Mesh**, save and assign **Burst Scene**. The mesh slots use procedural shapes when empty. For hit-stop or audio gain, copy `res://scenes/effects/Effects.tscn`, edit **Single Hold**, **Max Hold** or **Audio → Music Gain / Effect Gain** and assign **Effects Scene**. Retain the controllers and their exported bindings. A replacement burst must implement `start(counts, times, power)`.

Matching controller scenes retain placed edits. When a catalogue chooses another scene, the saved level still shows its original preview in the editor and the selected controller takes effect at Play. Edit the selected copy for that variant. The sound cues and impact rings remain procedural. The catalogue supplies actors and bursts. Optional model damage animation uses `set_damage(normalized, animate)`.

## Balance and collaboration

Expand **Main → Level Balance**. Defaults supplies speed, damage, health scaling, seed and feedback. Combat supplies timing. Encounters controls the species mix. Survival Rules supplies candy drain, parcel frequency, Overdrive and **Level Rewards → Progression** for XP and perks. These resources live in `res://resources/configuration/`. Actor HP and payouts come from **Catalogue → Actors**, including parcel HP. Legacy fixture fields such as Combat's Positive HP do not override those rows. Animal rewards receive the player multiplier. Theft removes score and candy while earned XP stays intact.

Make separate copies of nested perks you edit. F1 shows live metrics. Review adjustments last for one run. The tuning ID now includes catalogue paths and actor values, so it differs from older playtests. Edits within a scene at the same path may share an ID. Old sessions remain readable.

Leave **Dimensions From Balance** off to play the saved belt geometry. Enable it explicitly for a test that needs the length and width from Defaults. The base scene `res://scenes/levels/CandyFactory.tscn` is a separate full-width template. Editing its camera will not replace the overridden camera in Main.tscn.

Keep the Inspector references on Main, World and CandyFactory assigned, especially **Deck** and **Render**. When replacing the deck, use a BoxMesh and reassign its reference. Missing required bindings stop the simulation and identify the problem in Output. Static props can be removed. Gameplay creates live actors, effects, HUD and the shake-free aim projection at runtime.

Save open scenes before a handoff. Give each map, reusable component or resource one editor at a time. Reload external changes before saving. Use a map copy for experiments and coordinate changes to shared component sources separately.

## Verify a saved copy

Use **F6**, test a hit near each edge and press **R**. Then launch the original through **F5 → Play** to check isolation. For automated checks run Godot 4.8 from the nested project directory. Both scripts use disposable copies in `user://` and label their runs scripted.

```powershell
& $godot --headless --path . --fixed-fps 60 --script res://scripts/integration/check_level.gd
& $godot --headless --path . --fixed-fps 60 --script res://scripts/integration/check_level_assets.gd
```

The first checks menu, layout, placement and restart. The second saves and reopens a private catalogue, swaps the bat and effects, verifies health, score, theft and forecasts, and checks projection under resize and shake. Set `$godot` to your Godot 4.8 console executable.
