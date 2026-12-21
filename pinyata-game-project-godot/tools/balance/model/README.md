# Balance model for Godot 4.8

Open the saved gameplay scene off the tree. The default is the level selected by the current main menu, `res://scenes/main/Main.tscn`. If the menu changes, pass its new gameplay scene path to `open`. Inherited scenes, scene overrides, external catalogues and script defaults are resolved by Godot. Opening or calculating an offer never starts a run.

```gdscript
const Balance = preload("res://tools/balance/model/balance_model.gd")
var model := Balance.new()

func inspect_balance() -> void:
    if not model.open():
        push_error(model.last_error)
        return
    var build := {"reach": 1, "rhythm": 1}
    var result := model.odds(build, 2, false)
    if result.ok:
        for card in result.cards:
            print(card.title, "  ", snappedf(100 * card.chance, 0.01), "%")
    if model.set_value("survival.belt_reward_chance", 0.06):
        print(model.changes())
    model.revert()
```

## Editor contract

All mutating commands except `revert()` return a boolean. On failure show `last_error`. A successful `open(path)` replaces the previous draft. Use one instance per editing session.

| Method | Result |
| --- | --- |
| `bindings()` | Level, resolved resource paths keyed by component, current catalogue fingerprint including visual and actor scenes, and the project/level-specific storage directory. |
| `fields()` | Detached array in display order. Each row has `key, group, label, type, min, max, step, unit, options, current, draft, editable, source, help`. Keep the stable key across title changes. |
| `set_value(key, value)` | Edits the draft. Numbers are finite and in range, integers are whole. Boolean values use bool. String, enum and tags use text. Tags are comma-separated. Options describe enums. Numeric min/max/step are meaningful for numeric editors. |
| `validate()` | PackedStringArray of cross-field errors. An intermediate edit can temporarily break an encounter total. Validate after the row edits and disable Apply until empty. |
| `changes()`, `revert()` | Changed rows with current and proposed values, or discard the complete draft. |
| `xp_curve(count = 12)` | Up to 1,000 rows of target level, incremental cost and cumulative threshold from the live cost method. |
| `save_snapshot(name)`, `snapshots()`, `load_snapshot(name)` | Save a validated named draft, list names, or replace the draft from a compatible snapshot. Names are unique filenames without extensions. Unknown bindings, malformed values and mismatched levels fail without a partial load. |
| `apply()`, `last_backup` | Only the explicit Apply action writes gameplay resources. On success, the draft reloads from disk and last_backup holds the new backup name. |
| `backups()`, `restore(name)` | List backup names or prepare the original values of just the fields edited by that transaction. Restore replaces the draft. Review changes and call Apply separately. |
| `recover_interrupted()` | After reopening the affected level, check an abandoned writer, stage its backup as a draft and release its lock. Refuses a running writer or conflicting hashes. An interruption before the backup leaves the source files untouched. |

The GUI should preserve edits before replacing a draft, show the affected paths, and require a deliberate Apply click after review. Display fractional units as a percentage only after multiplying by 100. Encounter band weights already use percentage points. Edit the first and last components of a range using keys ending in `.min` and `.max`.

## Field ownership

- `defaults.*` controls seed, belt speed, arrivals, bat response, damage, power, HP scaling, feedback and pressure. The scene owns actual conveyor dimensions unless its balance-size override is enabled. The level's shake and hit-stop bindings are reported read-only.
- `actor.<id>.*` edits the active catalogue row's HP, weak rule, collision radius, candy reward and animal theft. Stable IDs, parcel classification and scene paths are preserved. `combat.*` controls the active timing windows and timed multipliers.
- `encounters.<band>.<id>` and the three transition times use the resolved schedule. `survival.*` controls arrivals including the parcel ramp, quota, Overdrive, refill and parcel reward roll. Historical fallback values shadowed by the active catalogue or pacing code are excluded.
- `progression.*` covers XP, parent scopes, tag weights, tag rank budgets and repeat discount. The active reference preset, when selected by the owner in Godot, uses its own resolved deck and fixed reference acceleration. The candidate uses the exponential curve by default. Cost growth and exponent apply only to the legacy curve.
- `perk.<id>.*` covers text, scope, rank cap, draw weight, ordered tags, hit interval, and `add` or `multiply` for damage, radius, speed, effect and points. Neutral entries use zero or one. The first tag sets weight and all tags consume their rank budgets. Keep authored descriptions aligned with new values. `synergy.<id>.*` covers both members, trigger gating, jump count, distance, damage and candy per extra kill.
- The editor supports the existing catalogue and deck structure. New IDs, tag definitions, scene components and asset swaps belong in Godot. Cards shared by the active and archival catalogues share their backing subresource. The preview lists its exact file and subresource. Embedded scene overrides are shown read-only. External text resources are editable.

## Odds and hypothetical builds

`odds(ranks = {}, hits = 0, overdrive = false)` takes an editable dictionary of card ID to owned rank. Omitted cards have rank zero. Hits counts successful animal contacts already completed. Preview uses the next successful contact and the game's actual scope inheritance and Overdrive rules. Invalid ranks, unknown IDs or shared budget violations yield `ok = false`, `errors` and an empty card list.

On success the result contains `cards, offer_size, bonus_chance, bonus_offer_chance, stats, links, method`. Each card includes `id, title, description, tags, every, rank, limit, eligible, reason, weight, first_chance, slots, chance, extra_chance, parcel_chance, preview, hint`. All probabilities are fractions.

- `weight` is the actual float32 value used by the draw pool, after group normalization and the owned-rank discount. `first_chance` is the first-slot probability. `slots` lists the marginal probability at each position. `chance` sums those positions. It is computed by enumerating all legal orderings and renormalizing after each draw. The sum across cards equals the actual number offered, up to three. This is an analytical calculation with floating-point rounding.
- An extra choice is a separate offer. At identical ranks `extra_chance` equals `chance`. For a destroyed parcel, `parcel_chance` includes the extra-choice roll. It excludes any simultaneous XP-level offer. `bonus_chance` is the configured roll and `bonus_offer_chance` also accounts for an empty pool. Level and parcel awards use the same gameplay draw code.
- `after_pick(id, ranks = {}, hits = 0, overdrive = false)` models choosing an eligible card. It returns the new ranks and recomputed odds for the next queued choice without changing the input. Use the GUI's edited rank dictionary to lower ranks or start a new build. Future picks depend on player choices.
- `rank_previews(id, ranks = {}, hits = 0, overdrive = false)` returns rank zero through the card limit with all other ranks held fixed. Each row has `rank, ok, errors, stats, next_trigger_hit, trigger_stats`. Illegal combinations report their budget errors. A passive or inactive rank has no trigger preview.
- `stats` and an eligible card's next-rank `preview` include multipliers, bat swing interval in seconds, normal and timed centre damage and radius, triggers, active links and the resolved chain/group profile. The `actors` dictionary gives each ID's scaled spawn HP, weak flag, individual reward and theft. Realized chain hits require a timed kill and reachable targets. Group candy depends on additional kills.

## Storage and verification

Drafts stay in memory. Snapshots and backups are JSON under `bindings().storage` in Godot user data. Apply checks source and dependency hashes, serializes writers per project, patches only changed properties, reloads each staged text resource through Godot, and records original bytes plus effective values before replacing files. It checks hashes during replacement and rolls back completed writes on failure while refusing to overwrite a concurrent edit. Multiple file replacements cannot be atomic across a process or power failure. A stale process lock and the backup allow explicit recovery. The original bytes in the backup are retained for inspection. Normal restores use validated field values and can preserve different text formatting.

Use a source checkout with writable resources. Save open Inspector edits first. On-disk hash checks cannot see unsaved Inspector changes. Restart gameplay or reload resources to pick up edits in another already-running process.

Run these checks from the nested Godot project with the local Godot 4.8 console. The model suite opens the real level read-only, then uses fresh isolated fixture files under `user://fixtures` for all writes.

```powershell
$editor = ((Select-String -LiteralPath .godot/editor/project_metadata.cfg -Pattern '^executable_path=').Line -split '"')[1]
$godot = $editor -replace 'win64.exe$', 'win64_console.exe'
$env:APPDATA = Join-Path (Get-Location) '.godot/balance-model-checks'
$env:LOCALAPPDATA = $env:APPDATA
& $godot --headless --path . --fixed-fps 60 --script res://tools/balance/model/tests/check_model.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m04/check_synergies.gd
```

The first suite checks mixed-rank odds against 8,000 level draws and 8,000 extra draws, including separate one- and two-card and exhausted-pool cases. It also exercises runtime scene overrides, a live parcel kill, Nth hits, rank and tag limits, snapshot reload, stale writers, failure after one replacement, original-byte backups and interrupted transaction recovery.
