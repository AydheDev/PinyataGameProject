# Candy Works

Open `pinyata-game-project-godot/project.godot` in Godot 4.8, press F5 and select Play. The menu opens `scenes/main/Main.tscn`, which inherits `scenes/levels/CandyFactory.tscn`. The saved camera and scaled deck in Main are the ones used for both previews.

- [Play.png](Play.png) shows a staged cast on the live belt. One turtle starts with exposed cardboard. The actual bat destroys the centre bird. Candy, hit feedback, shake and HUD come from the game.
- [Live.png](Live.png) uses normal spawns, seed 4722 and no input for 315 physics frames. The fixed simulation seed does not lock cosmetic randomisation.
- Neither preview is used as a game asset. The captures show the HUD available when the 3D work was checked. Regenerate both after HUD integration. At the back rail, tall ears and wings can extend into the top 18% of the frame. Leave clear or transparent space along the bottom of the HUD there.

## Edit the models

Open [CandyWorks.blend](CandyWorks.blend) in Blender 5.1.1 and switch scenes in the top bar. Use Material Preview for the dyed paper. Parts sharing a finish are grouped as a mesh. In Edit Mode, select a linked island to work on a single sweet, flap or collar. Each scene has its own origin and exports to the same name under `pinyata-game-project-godot/assets/candy_works`.

| Blender scenes | Godot use |
| --- | --- |
| Macaw, Burro, Terrapin | Bird, donkey and turtle in `scenes/entities`. Keep the Tissue_* names, Dye vertex colours and first UV layer. UV.x is the tear threshold and UV.y encodes the direction of release. The wrapper creates a separate paper material for each animal. |
| Bonbon | Positive parcel in `scenes/entities/FestivalParcel.tscn`. Leave the lid named `Form sea` for damage feedback. |
| Slugger | `scenes/effects/HoneyBat.tscn`. Grip origin is zero. The marker stays at local Y 2.15 m in Godot. Thickness is adjusted on the mesh child only. |
| MintRail, RollerBank | Sleeve on `ConveyorRail.tscn` and two roller banks under the deck. The scaled deck carries all three components. |
| Globe, CandyPipe, Elbow, PeppermintBin, CandyPress | Individual scenes in `scenes/environment/components/scenery`. Move their instances in `SweetWorks.tscn` under Decorations. Keep glass node names for the material overrides. |

Export the edited active scene as glTF Binary with +Y up, modifiers applied, materials and vertex colours enabled, animations off and no lights or cameras. Retain the filename and verify the Godot importer has preserved child names. Reopen the Godot project to reimport. To give a placed prop a different finish, enable Editable Children and set a material override on the mesh. Make it unique before editing shared resources.

[build.py](build.py) recreates all twelve original models from geometry and material definitions. Running it replaces the generated .blend and all twelve GLBs. Preserve any hand edits separately before a full regeneration. These commands assume the repository root in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" --background --factory-startup --disable-autoexec --python-exit-code 1 --python art/candy_works/build.py
$godot = "$env:USERPROFILE/Downloads/Godot_v4.8-stable_win64.exe(1)/Godot_v4.8-stable_win64_console.exe"
$project = "pinyata-game-project-godot"
& $godot --path $project --headless --import
```

## Preview and check

The first two commands save the viewport at 1920 × 1080 in this folder. They need a renderer. The third checks the playable bounds during shake, glass material isolation, anchor and effect disposal.

```powershell
$sample = "scripts/effects/candy_works_preview.gd"
& $godot --path $project --resolution 1920x1080 --fixed-fps 60 --script $sample
& $godot --path $project --resolution 1920x1080 --fixed-fps 60 --script $sample -- --live
& $godot --path $project --headless --fixed-fps 60 --script $sample -- --verify
& $godot --path $project --headless --fixed-fps 60 --script scripts/integration/check_level_assets.gd
& $godot --path $project --headless --fixed-fps 60 --script tests/m04/check_synergies.gd
```

The older `scripts/effects/check_art.gd` fixture instantiates `scenes/environment/Environment.tscn` and probes fixed Z ±9 m with its own camera and 14 m slab. It reported 22 framing and clamping failures. The inherited Play scene has 22.07575 m of usable length. Its nine-point check uses the live usable bounds and stable camera. The older test and camera are unchanged.

