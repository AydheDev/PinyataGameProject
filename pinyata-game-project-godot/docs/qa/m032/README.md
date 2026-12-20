# M03.2 independent QA

Tested the integrated candidate in the nested Godot project, starting at `res://scenes/main/Main.tscn`. The comparison runner confirmed build `M03.2-95ee282033e8359c`, tuning `86084ccebde94f15` and protocol `main-60-v1`. Godot 4.8.stable.official.6b1d9928d ran from the console executable adjacent to the configured editor. Graphical rendering used Compatibility OpenGL on an RTX 5080.

QA changes are under `tests/qa/m032` and `docs/qa/m032`. Launches redirected APPDATA and LOCALAPPDATA inside the QA evidence folder, leaving owner histories outside this test. The four archived baseline files were fingerprinted before testing and checked again at the end. Component coverage comes from the Lead's integrated handoff and the existing diagnostics, Systems and encounter fixtures.

## Saved history

- Two independent unmodified graphical launches exited 0. A later process read and exported both as distinct manual quit runs. These were unattended launch checks. No human input is claimed. A synthetic partial was counted separately. [Manual export](manual-export.json)
- A scripted Main run recorded an empty strike, a normal group of two upgraded to three by one late tap, then a separately timed group of two. The log and live state agreed on five animal kills. At restart the recorder included the next open, empty contact exactly once as `open_at_exit`. Recorded swing count was five, with two empty, three timed and one late. [Observed gameplay](events.log) ? [Raw fixture](fixture.jsonl) ? [Export](fixture-export.json)
- Three escapes stole 30 score and reserve without reducing XP. The boosted parcel fixture then raised XP to 320, score to 290 and reserve to 300. A picker offer and accepted choice shared an active timestamp and differed in wall time. Pausing mid-hit-stop and waiting in the picker froze active time. After resuming, 0.467 active seconds of Overdrive burned 19.658 candy. The export reconciled to 280.342 reserve at restart. The accelerated fixture measures event handling. Its wall delays do not estimate human choice or input latency.
- Forced interruption terminated just the test-owned headless child after its journal flushed. A new reader process found zero completed runs, one incomplete run and zero rejections. The partial remained intact. [Restart and interruption](interrupted.log)

## Owner playtest

Open the nested project in Godot 4.8 and press F5. F1 shows run statistics and the recording status. Move to aim and tap near contact. R saves a restart and starts a fresh attempt. Close the game normally to save a quit. Use **Project > Open User Data Folder** and open `playtests/v1/manual` for personal logs. The local history tool can filter by seed and tuning ID and export to a fresh name. [Recording guide](../../diagnostics/README.md)

For future tuning, compare the same seed, policy and perk-selection rule with a fixed active-time horizon, saving each batch separately. Keep manual and scripted runs separate. Give special attention to the first 90 seconds on ordinary and irregularly timed swings, then test whether card opportunities remain meaningful near five minutes.

## Matched balance comparison

Both archives contain all 24 pair keys from seeds 723, 2026, 5014 and 119 with three aim/tap policies and two perk paths. The same first-card and damage-priority selection rules were used. Specific offers and chosen cards can diverge as part of the tuning changes. Every final matrix run ended in a recorded loss inside the 600-active-second horizon. There were no cutoffs or lost final records. An export taken while the last run was still writing correctly showed 23 complete and one incomplete. The final export showed 24 matched, zero incomplete and zero rejected.

| Policy and perk path | Reference median seconds | Candidate median seconds | Candidate through 300 s | Candidate escapes | Candidate Overdrive uptime |
| --- | ---: | ---: | ---: | ---: | ---: |
| Casual / first | 240.69 | 74.84 | 1/4 | 50 | 16.0% |
| Casual / power | 150.29 | 418.26 | 4/4 | 10 | 18.9% |
| Competent / first | 239.35 | 509.03 | 4/4 | 0 | 31.1% |
| Competent / power | 155.77 | 406.16 | 4/4 | 0 | 20.3% |
| Expert / first | 244.95 | 531.51 | 4/4 | 0 | 31.9% |
| Expert / power | 158.83 | 415.16 | 4/4 | 0 | 20.5% |

The candidate reached 300 active seconds in **21/24**, compared with **0/24** in the reference. Neither reached 600. Candidate times ranged from 50.68 to 573.52 seconds. Twenty-three candidate deaths were depletion. Casual/first seed 2026 ended in theft at 64.62 s. All reference deaths were depletion. The casual policy already includes deliberate targeting errors and mistiming. All 60 candidate escapes occurred in that policy, so the conditional extra imperfect-aim batch was unnecessary. [Per-run results](comparison.csv) ? [Raw candidate streams](candidate-streams.zip)

**Progression and builds.** Median first upgrade moved from 13.00 to 14.65 s in casual, 11.88 to 13.43 s in competent and 11.60 to 13.13 s in expert. Positive active-time intervals between accepted choices rose from roughly 14.5 s to 20.6, 21.2 and 21.6 s respectively. Late XP thresholds stretch earned-level intervals further. Early deaths shorten exposure and rare parcel choices contribute independent picks. The peak configured centre damage fell from 178.2 HP to 74.25 HP, both on casual seed 723. The candidate peak was a timed Power swing with Anvil, Earthquake, Drum Roll and two Heavy Hitter ranks. It removed 16.57 useful HP across its group. The reference peak removed 0.50 HP. Peak damage alone is a poor proxy for clear rate. Power improved casual survival but ended earlier than First in every competent and expert seed.

**Pressure and encounters.** Natural turtle share increased from 15.1% of candidate opening animal births to 26.9% during 30-90 s and 29.3% after 90 s. The reference remained near 12-14%. Time-weighted visible animal HP rose from 2.26 to 4.19 to 5.16 in the candidate, compared with 2.09, 2.04 and 1.90 in the reference. These late windows have different exposure lengths. The common first 30 seconds already show deeper kills. Casual candidate kills by zone were 41 entry, 117 middle and 21 exit, with seven escapes. The archive had 139, 82 and zero, with zero escapes. Competent and expert opening entry shares also fell. Their whole-run entry shares stayed at 91-96% while they recorded zero escapes. Future pressure tuning should target excessive early clearance at higher timing accuracy while protecting the casual opening. Only bird, donkey and turtle profiles were tested. Parcels are separate.

**Economy at five minutes.** Across 21 candidate runs still alive at 300 s, seconds 270-300 produced median actual refill 2,113 candy, normal drain 1,348 and Overdrive burn 758. No theft occurred in that window. Median reserve at 300 was 211 candy, with a range of 126-280. Medians were computed separately. This is a survivor-only window. The reference offers no comparable survivors at that point. Pooled Overdrive uptime by skill proxy moved from 20.1/19.0/18.9% to 18.2/26.2/26.9% in casual/competent/expert order. Higher useful damage per active second and improved survival coexist with almost complete scripted clearance on the stronger policies. [Aggregate analysis](comparison.log)

Prioritize a human A/B test around the casual first-card opening and the late First-versus-Power gap. In a future isolated trial, improve early access to a dependable damage choice without raising the ceiling of stacked procs. Keep late drain fixed during that test so changes to early survival can be attributed to the perk decision. Physical touch, subjective difficulty and device performance remain open.

## Reproduce

From the nested project directory, set `$godot` to the console executable adjacent to the editor path in `.godot/editor/project_metadata.cfg`. Set `APPDATA` and `LOCALAPPDATA` to a newly named QA-local folder before launching. Use fresh batch/export names or a fresh data root for repeat runs.

~~~powershell
& $godot --path . --quit-after 150
& $godot --path . --quit-after 180
& $godot --headless --path . --fixed-fps 60 --script res://tests/qa/m032/events.gd
& $godot --path . --script res://tests/qa/m032/soak.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/diagnostics/baseline.gd -- --preset=candidate --seconds=600 --batch=qa-matrix-01 --expect=86084ccebde94f15 --expect-build=M03.2-95ee282033e8359c
& $godot --headless --path . --script res://scripts/diagnostics/history.gd -- --source=scripted --batch=qa-matrix-01 --bucket=30 --export=qa-candidate-complete.json
& $godot --headless --path . --script res://scripts/diagnostics/history.gd -- --source=scripted --archive=res://docs/diagnostics/baseline/runs.zip --bucket=30 --export=qa-reference.json
python tests/qa/m032/interrupt.py $godot
python tests/qa/m032/audit.py --matrix
~~~

The audit reads the isolated exports and matrix directory and independently reconciles swing sequence, unique kill IDs, phase counts and mean location, escape and theft pairing, score, XP, active duration and reserve. Gameplay and raw history agreed. The scripted startup logs retained the known Windows certificate-store warning. No component suite was rerun.

Recorded pressure proxies are animal arrivals, sampled remaining HP and realized escapes. The exported record has no per-tick forecast pressure, raw pointer input or hardware timing measurements. The comparison uses observed HP and escapes. Candidate archives preserve raw events and resolved tuning so future exports can use a different bucket size.

## Windowed stability and open defect

The five-minute WASAPI/Compatibility soak ran 300.011 wall seconds and reached 60 FPS at every 30-second sample after startup. It reloaded twice. The first unattended run depleted at 15.430 active seconds and saved before automatic restart. The second run saved a restart at 119.100 active seconds. The final run saved a quit at 137.650 active seconds. The fixture confirmed prior scene release, zero starting score on reload and no stuck pause. Post-startup sampled scene nodes ranged from 149 to 202. The test uses one-second gameplay clocks and periodic renderer samples, with no frame-time percentile or device comparison. [Soak log](soak.log)

**M032-QA-01. Audio instances remain at process exit after the scripted reload sequence.** The 300-second soak returned exit 0 and Godot printed `WARNING: 4 ObjectDB instances were leaked at exit` to the console after log finalization. A 12-second verbose accelerated rerun with two reloads reproduced the warning and listed two `AudioStreamPlaybackWAV` and two `AudioStreamWAV` instances. The direct graphical terminal run without reload reported no such warning. The evidence establishes a repeatable teardown warning on the scripted path. It leaves the cause, manual reproduction and steady-state cost open. Ask Lead to investigate audio stop and disposal around reload/quit, then rerun both repro and direct launch. [Verbose run metadata](soak-repro.log)

~~~powershell
& $godot --path . --verbose --fixed-fps 60 --script res://tests/qa/m032/soak.gd -- --qa-seconds=12
~~~

Retain the console output because Godot emits the object list after closing its log file.
