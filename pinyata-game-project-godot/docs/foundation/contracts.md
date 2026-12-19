# M1 specialist contracts

All paths below start in the root Godot project at D:\Personal\Git\PinyataGameProject. Use exact path case. Each assignment owns the paths in its row. Read or adapt legacy algorithms in your own paths. The existing root prototype and nested project are preserved.

| Assignment | Exclusive contribution | Drop-in entry |
| --- | --- | --- |
| M1-01 Lead | project.godot, scenes/main, scripts/core, resources/configuration, launch guide and docs/foundation | Main.tscn, settings.gd, defaults.tres |
| M1-02 / M1-05 Technical Artist | scenes/environment, scripts/environment, scenes/effects, scripts/effects, assets, shaders | scenes/environment/Environment.tscn and scenes/effects/Effects.tscn |
| M1-03 / M1-04 Gameplay Engineer | scenes/player, scripts/player, scenes/entities, scripts/entities, resources/pinatas | scenes/player/Bat.tscn and scenes/entities/Population.tscn |
| M1-06 Gameplay Systems Engineer | scripts/systems and scripts/integration | scripts/integration/assembly.gd |
| M1-07 QA | new integrated tests under tests and docs/qa | headless SceneTree tests against the root main scene |
| M1-08 Director | coordination, acceptance and milestone report | review after independent QA |

## Composition and clock

Main instantiates assembly.gd as a Node3D under World and calls `setup(main: Node)` after attachment. In its absence Main mounts a disposable preview. An invalid assembly is a launch failure. Systems adds the four specialist scenes as children and calls `setup(main: Node)` on each. Constructors and _ready must tolerate setup arriving later. All components share main.settings. Use scene-owned nodes and signals so reload releases the entire run. Only Review processes while paused. Keep specialist scene paths out of project.godot and Main.

Assembly owns a single pausable physics tick, normally 60 Hz. In order, call Environment.advance(delta), Population.advance(delta), Bat.advance(delta); resolve emitted contacts synchronously, then sample forecast. These three nodes use explicit advance calls only. Seconds are simulation seconds. Use one swing clock in Bat and carry fractional remainder. Expire entities first when z exceeds the exit; equality is still hittable. Snapshot after the whole tick. Forecast may refresh less often (start at 4 Hz).

## Coordinates, cameras and targeting

One world unit is one metre. Belt top is Y=0, width is X, travel is +Z from screen top to bottom. Gameplay Vector2 stores (world X, world Z). Spawn at -length/2, exit at +length/2, width limits ±width/2. Baseline corners span X ±6, Z ±9. All simulation roots have identity transforms. Bounces, paper and bat animation live below simulation roots.

Environment exposes `stable_camera() -> Camera3D` with the same projection, viewport size and rest transform as its current render camera. Refit both together on resize. Keep the stable camera non-current, with zero offsets. Effects request shake via `Environment.shake(excess: float)`. Offset only the render camera, cap group accumulation and recover within configured duration. Feed the same stable camera to `main.project_to_belt(camera, pixel)`, which intersects Y=0, clamps to bounds and returns Vector2 or null. Assembly connects main.aim_requested(pixel) to projection then `Bat.set_target(point: Vector2)`. Main filters review-panel input, touch drags originating on UI and emulated mouse motion. Gameplay should consume this signal exclusively. Connect main.radius_changed to `Bat.set_radius_visible(enabled: bool)`.

## Gameplay and forecast boundary

* Bat emits main.impact(swing_id, center) once at the visible animated barrel's contact frame. IDs increase within a run. Assembly connects that signal once to `Population.resolve_impact(swing_id: int, center: Vector2)`. Pass the horizontal contact position in metres.
* Bat exposes `snapshot() -> Dictionary` with position, velocity, target (Vector2), next_impact_s (remaining seconds), interval_s, tracking_s (floats) and swing_id (last emitted int). Expose pure `predict(state: Dictionary, target: Vector2, seconds: float) -> Dictionary` returning a new state with reachable position and velocity after holding that target. Reuse the live motion law including clamps. Forecast chains the returned motion state between predicted swings.
* Population exposes `snapshot() -> Array[Dictionary]`. Each fresh row contains id (unique int), kind (&"bird", &"donkey" or &"turtle"), position and velocity (Vector2, metres and m/s), remaining_hp, max_hp, exit_s (nonnegative time remaining at current speed), weak (bool). Copy values only. No scene nodes, material references or live containers.
* Population applies main.settings.spawn_health(base_hp) at birth. Each valid target receives at most one hit per swing ID. Evaluate planar distance with settings.damage_at(distance). On a positive hit, weak targets lose all remaining HP even on the edge. Otherwise useful damage is min(before, applied). Excess is max(0, applied - before). Clamp remaining HP to zero. A miss emits no damage or feedback. Surviving impulse is presentation/gameplay motion and cannot increase useful damage.
* Population emits main.spawned(id) once on registration, main.damaged(id, normalized_damage) after each valid hit, then at most one terminal signal, main.destroyed(id, kind, center, excess) or main.escaped(id, remaining_hp). Remove terminal entities from the live registry immediately. Normalized damage is clamp(1 - remaining_hp / max_hp, 0, 1). Counters belong to Main. Active = spawned_count - destroyed_count - escaped_count.
* Art supplies `scenes/effects/AnimalVisual.tscn` with `configure(kind: StringName)` and `set_damage(value: float)`, and `scenes/effects/BatVisual.tscn` as a passive visual. Gameplay parents the visuals to its own pose nodes, drives normalized cracks independently per instance and owns the barrel contact marker. Bat model local origin is the grip, local +Y points along the barrel and barrel contact is at local (0, 2.15, 0). Until visual scenes exist Gameplay uses its own lightweight meshes. Effects.setup connects impact and destroyed for flashes and transient fragments. Assembly wires destroyed excess to Environment.shake. All fragments are presentation only, pausable, finite-lived and owned by Effects.
* Systems exposes `assembly.metrics() -> Dictionary` returning {} before a sample, then remaining_hp, max_hp, achievable, escaping, fraction (all floats), pressure (String). Review reads cached results. Systems computes achievable useful damage using one attainable impact centre per available swing, copied HP and individual departure deadlines. Never advance live nodes or RNG during prediction. Classify zero escaping as Manageable, (0, settings.at_risk_fraction] as At risk, larger fractions as Overloaded.

## QA entry

Load the project's configured main scene, confirm main.assembly uses the Systems script, and await a physics tick before sampling. Observe the lifecycle signals and copied snapshots. Restart by dispatching review_restart through Review and waiting for scene_changed. Test single-swing overlapping/grazing and unreachable targets, shake-independent projection, UI-owned touch, pause and scene cleanup. The old tests/Soak.gd explicitly loads Smashing.tscn. QA must exercise the assembled scene separately.
