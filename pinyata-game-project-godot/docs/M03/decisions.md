# M03 shared decisions and Systems contract

## Decision record

The local project records and assigned Studio handoff contained no full question list.
Studio lists the earlier Director task 9a46a2d7-6d62-461a-ab89-21c96e769273
by truncated title. The current manager title exposes Q01 yes, Q02 candy points and
the start of Q03. The Systems assignment supplies the following requirements and answers.
Omissions accept a documented recommendation. The remaining recommendation text is
unavailable, so owners should use these shared limits and avoid inferring additional approvals.

| Question | Available answer and implementation boundary |
| --- | --- |
| 01–07 | Implement the assigned production, overflow, Overdrive, spoilage and score/XP rules as a group. Exact individual question wording beyond the excerpt is unavailable. |
| 08 | Three test versions. Provisional switchable control trials are Smash, Sweep and switchable Smash/Sweep. Gameplay and Lead own bindings and switching. These labels are test fixtures pending the original wording. |
| 09 | Yes. Subject unavailable. |
| 10–19 | Omitted. Original recommendations unavailable. |
| 20 | Perk resources configure stack limits, including one-off perks. |
| 21 | Rare earnable belt bonus. For testing, breaking a positive parcel can queue an extra perk choice. Probability is configurable, including zero. The reward type and trial rate are provisional. |
| 22 | No. Subject unavailable. |
| 23 | Reset run state at game over. Retain a detached terminal summary. |
| 24–25 | Yes. Subjects unavailable. |
| 26 | Omitted. Original recommendation unavailable. |
| 27–28 | No. Subjects unavailable. |
| 29 | Omitted. Original recommendation unavailable. |
| 30 | No. Subject unavailable. |
| 31 | Yes, strong unique perks. |

## Integration

Use the nested project and the existing assembly-owned Survival instance.
Call `survival.setup(population, tuning, paced, seed_value)` after Population.setup.
The last three arguments are optional. Use a nonzero seed for reproducible cards and
belt rolls. Production subscribes to Population.swing_resolved and target_escaped.
Advance once per active simulation tick before Population and Bat. Freeze all three
when `survival.waiting_for_choice()` or `survival.game_over` is true. Check again
after advance and after each strike. Keep card selection and restart input available.
Restart by reloading Main. Stop the clock during hit-stop, manual pause and selection.

* Gameplay passes mode as lowercase StringName `smash` or `sweep`. The effective
  swing interval is already written to the run-local settings. Use a single call to
  `survival.strike_profile(mode, base_profile)` before Population.resolve_impact.
  Supply the raw radius in metres and damage_multiplier including move and timing bonuses.
  Preserve mode, effect_scale and overdrive in the swing result. Include kills with
  id, kind and position, obstacles with useful damage and overall useful_damage.
  Optionally supply animal_hit as a boolean. One or more animal hits advance the
  successful-contact counter once. A miss or obstacle-only contact preserves readiness.
* Systems marks nearby surviving animals when a negative parcel breaks. Listen to
  `spoiled(id)` for visual updates. `is_spoiled(id)` tests the flag. Gameplay may also
  mark kill/snapshot rows with spoiled=true. Spoiled animals give zero points.
  The hit resolves atomically before spoilage, so kills on that same hit still pay.
* Effects use the pre-contact profile's effect_scale and overdrive. Artist and Lead
  should use `hud()` for reserve, capacity (100%), fraction (0–2), drain_per_s,
  overdrive, score, xp, level, level_floor, next_level_xp, pending, choices,
  elapsed_s and game_over. Signals `changed` and `ended` have no arguments.
  Read `hud()` each frame for continuous meter animation. Terminal HUD and
  `summary()` show final results after run state resets.
* Each offer contains three dictionaries with id, title, description, scope,
  rank and limit. Call `choose(id)` once per selection, then read the next offer.
  `preview(id, mode)` returns effective stats after a hypothetical legal pick.
  `effective_stats(mode)` returns current stats. Both are pure.
* Call `survival.forecast(bat.snapshot(), population.snapshot(), mode, trace, bat.combat)`.
  Provide raw snapshot radius including a committed tap, excluding perk and Overdrive
  scaling. The forecast uses the current move for subsequent swings. It assumes no
  additional taps or choices. Optional/hazard and spoiled HP stay outside required HP.
  Supply move_radius (metres) and move_damage_multiplier for move-specific baseline
  values. For an armed strike, radius already includes the timed area boost.
  The forecast carries local hit counters, applies Nth-hit triggers and lets the
  current Overdrive expire without projecting future refills. It uses the existing
  circular hit model and bat motion. A different Sweep footprint requires matching
  geometry from Gameplay. Motion still approximates future collisions and knockback.

The current M02 Review adapter receives constant legacy meter keys until the
Artist and Lead replace that display. The old assembly does not present cards.
The Lead must lock input and stop population/beat advance during offers, route
the chosen move profile before impact, and consume the terminal snapshot.
For example, in a strike handler that replaces the direct bat-to-population connection

```gdscript
var resolved := survival.strike_profile(mode, raw_profile)
population.resolve_impact(swing_id, center, resolved)
```

Carry resolved.mode through Population's result. Missing mode defaults to Smash.
Use interval_s from effective_stats for display only. Supply base timing once
through run settings. The common bat speed applies to both actions. The live
bat currently keeps elapsed seconds through a cadence change. The old HUD's
mistake fields have no gameplay effect.

## Tuning and assumptions

These are adjustable implementation defaults for playtesting. Edit
`resources/configuration/survival.tres` and its referenced `progression.tres`.
Time t is active simulation time in seconds.

* Start with 150 candy (100%). Refill to at most 300. Normal drain in candy/s
  is `9 + 0.09t + 0.0014t²`. The integral determines the exact final partial tick.
  Zero emits ended once. A missed animal costs only its earning opportunity.
  Negative destruction spoils surviving animals within 2.8 m, including the edge.
* Base animal awards are 10, 20 and 30 for bird, donkey and turtle. A positive
  parcel gives 50 flat candy and independently rolls the provisional 4% bonus choice.
  Meter fill and cumulative XP are separate. Every earned point raises score and
  XP together, including while the meter is capped. Round each animal separately.
  A whole swing uses its pre-contact state. An overflow-triggering hit benefits
  subsequent swings.
* At 200%, Overdrive starts automatically. Swing frequency scales by 1.4,
  radius by 1.35, effect scale by 1.6 and animal points by 1.5. Overflow burns
  at `42 + 0.17t` candy/s. Earnings replenish 22% of their value during Overdrive.
  At 100%, restore normal modifiers and drain any remaining fraction of that tick.
* Base mean spacing starts at 1.044 s, holds for 6 s and eases to 0.648 s
  by 54 s. Thereafter divide by `1 + (t - 54) / 180`, with a 0.1 s floor.
  Normal demand keeps rising after the spacing floor. Bonuses and hazards
  begin ramping at 8 and 18 s respectively to 10% and 8% over 48 s.
* Start at level 1. Each next level costs `65 + round(24 × (level - 1)^1.35)`.
  Cumulative thresholds carry all excess XP. Resolve every pending choice.
  Cards are sampled without replacement using a private seeded generator.
  Configure at least three distinct repeatable perks. A zero limit allows repeats,
  one is unique, and positive limits bound ranks. The default deck contains ten cards.
* Stats start at 1. At each scope in Player → Bat → chosen move, apply
  `(inherited + sum(add × rank)) × product(multiplier ^ rank)` in catalog order.
  Overdrive applies last. Stat keys damage, radius, speed, effect and points
  are factors. interval_s is absolute, triggers lists ready perk IDs, and overdrive
  records the active state. Speed belongs on passive Player/Bat modifiers.
  An invalid, capped or unrelated preview returns an empty dictionary. Preview
  a move-specific card in its own mode. An Nth effect appears when the counter
  is one short of the trigger. Every connected animal swing increments the
  common counters and its own move counter once, including multi-target contacts.
  The catalog includes triple candy on every fifth hit, area and damage on
  every third Smash and doubled reach and damage on every second Sweep.

## Local evidence

Godot 4.8.stable.official.6b1d9928d, headless at 60 fixed ticks/s. From the active
Godot project folder, reproduce with the local console executable.

```powershell
$engine = 'C:/Users/pdziubek/Downloads/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe'
& $engine --headless --path . --fixed-fps 60 --script tests/systems/check_m03.gd
& $engine --headless --path . --fixed-fps 60 --script tests/systems/compare_m03.gd
& $engine --headless --path . --fixed-fps 60 --quit-after 180
```

All 36 Systems checks passed. The comparison passed its early-level, survival,
arrival and refill checks. Direct Main startup exited 0. Godot logged the existing
Windows certificate-store diagnostic.

The fixture drives real Bat and Population scenes using the current radial
Smash profile. Seeds 723, 2026, 5014 and 119 run up to 300 simulation seconds
each. It retargets the oldest fresh animal every 0.4 s with 0.4 m lateral error,
uses zero taps, selects the first card immediately and omits presentation hit-stop.
The M02 arrivals control applies the old arrival and obstacle schedule to M03
production and perks. The no-refill control disables earnings into active overflow.
Each table row aggregates the same four seeds. Arrivals are cumulative across seeds.
Levels gained and seconds in Overdrive are cumulative means including stopped runs.
Mean HP uses 2 Hz samples during the preceding window while alive.

| Schedule | Time (s) | Arrivals | Mean animal HP | Levels gained | Overdrive (s) | Alive |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| M02 arrivals | 30 | 89 | 1.65 | 3.50 | 0.86 | 4 |
| M02 arrivals | 90 | 342 | 1.45 | 8.25 | 7.72 | 4 |
| M02 arrivals | 180 | 648 | 1.35 | 12.00 | 13.71 | 0 |
| M03 | 30 | 115 | 2.32 | 4.50 | 3.53 | 4 |
| M03 | 90 | 488 | 2.09 | 10.75 | 22.70 | 4 |
| M03 | 180 | 1294 | 1.60 | 19.00 | 58.84 | 4 |
| M03 | 300 | 2504 | 1.70 | 28.25 | 103.50 | 2 |
| M03 no refill | 30 | 115 | 2.35 | 4.50 | 3.08 | 4 |
| M03 no refill | 90 | 488 | 2.04 | 10.50 | 18.99 | 4 |
| M03 no refill | 180 | 1294 | 1.59 | 18.25 | 47.75 | 4 |
| M03 no refill | 300 | 2067 | 1.74 | 24.25 | 66.78 | 0 |

First levels arrived at 6.8–7.3 s with M03 pacing. Normal demand rose from
12.96 candy/s at 30 s to 70.56 at 180 s and 162 at 300 s. M03 runs ended
at 257.61 and 260.24 s or reached the 300 s cutoff. Without refill the four
ended at 204.63, 249.40, 259.66 and 274.51 s. Actual animal escapes were zero
and projected escaping HP rounded to 0.00% across all sampled windows.
This aiming policy kept up with the belt. Extra arrivals also supplied more
candy, so the slower M02 arrival control exhausted earlier. These runs measure
production pressure. Human difficulty, the three controls, integrated presentation
and the final Sweep geometry still require downstream evaluation.
