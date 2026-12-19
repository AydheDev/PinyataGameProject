# M03.1 presentation wiring

Use the existing FlowHUD and PerkPicker scenes. Poll FlowHUD.show_state with
survival.hud() and bat.snapshot(). Score and earned XP read separate fields.

After Assembly finishes fitting the camera, call
picker.set_belt_rect(environment.projected_belt_rect()). Repeat after resize.
The rectangle is in viewport coordinates and uses the stable camera. Keep
show_offer(choices, mode, before, after) and the selected(id: StringName)
connection. Previews call the stats functions for Smash. The full-rect picker
consumes pointer events while visible and ignores DEVICE_ID_EMULATION.
Retain the modal in Main's input ownership checks. The picker emits selection
once, deferred from release. A 360 ms hold opens persistent preview. The next
tap closes it and a subsequent tap can choose. Keep notify_belt_reward for the
rare-offer label.

After Effects setup and bind_environment, use

```gdscript
effects.theft_view = flow.show_theft
survival.candy_stolen.connect(effects.present_theft_event)
```

The adapter calls present_theft(exit_position: Vector2, kind: StringName,
score_loss: int, reserve_loss: float). Position is world X/Z. Pass actual
score_loss and quota_loss from Systems. FlowHUD animates up to five theft
trails from the reserve bar toward the projected exit. Terminal overlays
may cover final theft. For in-place restart call flow.reset_theft() and
effects.reset_feedback(). Scene reload releases both automatically.

Retain contact_feedback -> present_swing and upgrade_feedback -> present_upgrade.
Remove the old spoil_radius assignment during Lead integration. The field
still accepts the current Assembly assignment. Feed Effects.sync_beat(delta,
bat.snapshot(), survival.overdrive) once after the live bat update, including
the hit-stop branch. It reads interval_s, phase and swing_id. Pass tick delta
for the lighting transition while the bat clock holds. Continue update_cue
on both branches for the early/late windows. True pause stops voices and
theft tweens. Factory lighting holds through review pause and perk selection.
Reset stops the beat and restores the base palette.

Effects.audio.music_gain and effect_gain accept linear values from 0 to 1.
Defaults are 0.32 and 0.58. Original PCM drums, bass and SFX use eight
monophonic lanes with capped gains. The offbeat hat is dropped below 240 ms
per swing and beat samples shorten at high cadence. Headless Dummy audio
builds the same PCM bank and skips device playback. Hold duration, palette,
and mix are reversible playtest defaults.

From the nested project run Godot 4.8 with
--headless --path . --fixed-fps 60 --script scripts/ui/m03/check_presentation.gd.
Omit --headless for Compatibility renderer and audio-device checks. The
fixture drives input events and snapshots in an isolated viewport.
