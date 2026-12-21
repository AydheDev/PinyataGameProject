# Run browser

Instance `res://tools/balance/history/RunBrowser.tscn` as a child of the host tab. The root fills its parent and inherits its theme. The tab needs room for at least 520 × 490 logical pixels. No main scene, balance model or editor shell changes are required.

The browser scans `user://playtests/v1/manual`, `scripted` and nested scripted batches, and `exports`. Set the scene's optional **Archives** property to add preserved JSONL ZIPs, such as `res://docs/diagnostics/baseline/runs.zip`. **Refresh** reads the files again. **File issues** lists incomplete, unreadable, unsupported or inconsistent inputs. Complete journals are reconciled with the same reducer used by the CLI. The browser prefers those journals when an export contains the same run ID.

The initial view shows manual runs. For comparisons, choose **All filtered runs**, or select table rows and switch to **Selected runs**. Click a column title to sort. Source, schema, engine, build, tuning, preset, protocol, policy, perk policy, limit, adjustments and bucket width keep comparison groups separate. The date range is inclusive and comes from the UTC date in the journal ID. Result, build, tuning and seed use exact matching.

- **Summary** reports arithmetic means over contributing runs. Duration is observed active time. Cutoffs can contribute observations. Quits and restarts are listed and can be inspected individually, but default to exclusion from group means.
- **Timeline** plots the selected metric and lists the value and number of runs contributing to each active-time bucket. Buckets use the same boundaries as CLI exports. A run that ends before a bucket contributes no observation.
- **Cards** shows appearances divided by known offers, and picks divided by settled appearances of that card. Abandoned offers can count as appearances. Choices that cannot be matched to a recorded offer still appear in the raw pick count.
- **Progression** shows one run's recorded events and end state. **Animals**, **Synergies** and **Recorded settings** expose kind totals, recorded active links and source tuning snapshots. Chain damage and combo candy are run totals. Journals do not attribute them to individual links.
- An em dash indicates insufficient records for a metric. Older aggregate exports may omit per-contact timing, exact kill position and synergy evidence. They cannot recover those details. Source ZIPs and exports are read locally.

**Export results** creates a new JSON report in `exports` using the current selection scope. It contains the source summaries, compatibility groups, means, cards, animals and available tuning snapshots. The button reports the output path. Original histories are read-only.

## Verification

From the Godot project directory, run the local Godot 4.8 executable with these arguments.

```
--headless --path . --script tools/balance/history/tests/check_run_browser.gd --quit-after 1800 -- --actual
```

The optional `--actual` reads the local histories and the preserved baseline archive. Fixtures use their own `user://run-browser-fixtures-…` directory. The graphical run uses the same script without `--headless` and without the optional real-data check.
