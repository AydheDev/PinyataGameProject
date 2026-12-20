# Editable Candy Factory scenery

Open any of these scenes directly in the Godot FileSystem dock. Drag its scene
into a map and move or rotate the root to place it. Enable **Editable Children**
on a placed instance to change a particular mesh or its Material Override.
Meshes and material resources are local to each scene instance. The mixer
shares its navy, cream and enamel palettes within a single vat, so assign a
unique Material Override to change only one piece. The floor uses the existing
tile shader. Edit shader parameters on the local material to vary a floor.

| Scene | Pivot and editable geometry |
| --- | --- |
| `FactoryFloor.tscn` | Centre of the walking surface. The 500 x 0.3 x 500 slab extends down from the root. |
| `MixerVat.tscn` | Centre of the foot at its bottom. Foot, lower body, cream band, upper body, lid, hub and agitator are individually editable. The agitator rotates about its own centre. |
| `ConveyorSupport.tscn` | Centre of the leg at floor contact. The 0.4 x 0.82 x 0.44 leg extends up from the root. |

`FactoryScenery.tscn` instances the three scene types at the saved factory
placements. Use it as a staging scene or copy its placed instances into
the level. The transforms below are relative to CandyFactory. All instances
use identity rotation and unit scale.

| Original node(s) | Instance(s) | Instance position (X, Y, Z) | Per-instance overrides |
| --- | --- | --- | --- |
| Floor | Floor | (0, -1.2, 0) | Default tile material. Slab centre remains at Y = -1.35. |
| NorthVatFoot, NorthVatBase, NorthVatBand, NorthVatBody, NorthLid, NorthHub, NorthMixer | NorthVat | (-8.4, -1.73, -4.95) | Default phase 0. |
| SouthVatFoot, SouthVatBase, SouthVatBand, SouthVatBody, SouthLid, SouthHub, SouthMixer | SouthVat | (8.4, -1.73, -4.95) | Phase offset PI radians. |
| NorthLeg1-4 | NorthSupport1-4 | X = -6.18, Y = -1.2, Z = -6.75, -2.25, 2.25, 6.75 in order | No authored overrides. Leg centres remain at Y = -0.79. |
| SouthLeg1-4 | SouthSupport1-4 | X = 6.18, Y = -1.2, Z = -6.75, -2.25, 2.25, 6.75 in order | No authored overrides. Leg centres remain at Y = -0.79. |

For each vat the original part centres, from foot to agitator, are at
Y = -1.50, -1.06, -0.62, -0.18, 0.12, 0.30 and 0.46. Their X and Z match
the vat root. The foot retains its original overlap with the floor.
The active level's Decorations node is empty. The deck, base, rails and
trim are conveyor pieces, and the key light, world environment and cameras
belong to the Lead. The live composition contains no other scenery.

## Lead integration

Replace the old scenery nodes when mounting the matching instances. The
staging scene itself contains no camera, lights or gameplay. The active
factory still owns all conveyors, camera framing, timing, lighting and
runtime support offsets.

- Replace the direct Floor material lookup with a call to
  `floor.present_overdrive(glow)`, or reference `Floor/TiledSlab` for the
  ShaderMaterial. This uses the shared tile shader with instance-local
  parameters.
- Call `vat.present_overdrive(beat_phase, drive_mix, glow)` for each vat.
  The inputs match the factory's normalized beat phase, existing drive mix
  and combined glow. Pass zero mix and glow to reset. The vat script
  captures the authored agitator yaw and each authored enamel colour on
  ready. It reproduces the original 0.8 radian swing and enamel tint while
  keeping the two vats independent. Keep the belt trim tint on the Lead's
  existing material path.
- Apply the existing resize offsets to the support roots in place of the
  old legs. North and south use the existing signed half-width adjustment
  and each of the four positions uses the existing length-relative offset.
  Preserve any authored local placement edits by applying offsets relative
  to the placed transforms. Floor and vat positions are independent of
  those offsets.

Run from the active Godot project with
`--headless --path . --script scenes/environment/components/scenery/check_scenery.gd`.
Append `-- --compare-original` before integration to also compare the staged
components with the original factory's named meshes before runtime resizing.
