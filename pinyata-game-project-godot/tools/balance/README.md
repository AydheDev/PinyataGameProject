# Balance Studio

**Windows** · Double-click [Balance Studio.cmd](<Balance Studio.cmd>) in `tools/balance`. It uses the Godot executable recorded by the editor for this project. You can also set `GODOT4` to your Godot 4.8 executable or use Godot on PATH.

**Godot 4.8** · Open [BalanceStudio.tscn](BalanceStudio.tscn) and press **F6**. **F5 → Play** starts the game. The studio reads the saved `res://scenes/main/Main.tscn` used by the menu. To inspect another compatible map, edit **BalanceStudio → Level Path** in the Inspector.

## Try an edit

1. Save outstanding Inspector changes. In **Cards**, search for Heavy Hitter. Set **Add Damage** to `0.4` for +40% per rank. Update the card description to match. **By rank** shows what each legal rank does with other owned cards held fixed. Hover a triggered rank to see the next qualifying hit. [Cards](evidence/cards.png) · [Ranks](evidence/ranks.png)
2. Select **Add to build** or set ranks in **Build simulator**. Try Earthquake and Drum Roll with 2 completed hits, then toggle Overdrive. Compare the next hit, actor HP, rewards and active pairs. The offer-size control simulates the first one or two draws. The game offers up to three eligible cards. [Build preview](evidence/build.png)
3. **Game settings** groups encounters, arrivals, conveyor, hit timing, feedback, actor catalogue, economy, Overdrive, XP, offer weights, inheritance and synergies. Search by label, field key or unit. Percentage inputs use 12 for 12%. Encounter bands each need 100%. Hover a field for its source and limits. [XP chart](evidence/experience.png)
4. **Presets & backups → Save preset** keeps a named local draft. **Review changes** shows the saved and proposed values and paths. **Cancel** returns to the draft. **Discard** clears it. Only **Apply to project** writes shared gameplay resources. Reopen a running level to use the new values. [Review example on a disposable copy](evidence/review.png)
5. To undo an apply, select the corresponding automatic backup and **Prepare restore → Review changes → Apply to project**. Restore prepares the original values of the fields in that transaction. Presets replace the whole draft. Save a preset before reloading external edits. **Recover interrupted apply** checks an abandoned write and prepares available recovery values for review.

## Understand the numbers

**Cards** has three column views. Click a header to sort. **Base** is the authored weight. **Effective** includes group normalization, rank discounts and eligibility. **Offer %** is the calculated probability of appearing anywhere in one level offer, including drawing without replacement. **Parcel %** includes the parcel's extra-choice roll. Hover an excluded card for its reason. Changing the hypothetical build updates these numbers.

**Run history** shows recorded results. Filter by source or date. Select one row and choose **Selected runs** for a single run. Ctrl/Shift-select more rows or choose **All filtered runs**. Choose a compatible comparison group. In **Cards**, offer rate counts appearances per known offer. Pick rate counts picks per settled appearance of that card. Quits and restarts are excluded from averages by default. **Export results** writes a new local JSON. [Recorded timeline](evidence/history.png) · [Run browser guide](history/README.md)

**Shortcuts** · Ctrl+1 through Ctrl+5 switch tabs. Ctrl+F focuses search, Ctrl+S opens preset naming, Ctrl+Enter opens review. Use Tab, Shift+Tab and arrow keys to navigate. Enter on a simulator row adds an eligible rank. Drag pane dividers or scroll tables to reach more columns.

**Storage and scope** · Godot → Project → Open User Data Folder. The preset tab shows the project and level folder below `user://balance/`. Run history reads `user://playtests/v1/`. The current level exposes 266 editable fields and 15 fixed values. Authored geometry, scene-specific feedback, the active game preset and offer cap are fixed here. Add cards, actors, tags and asset bindings in Godot. Shared resources can affect several scenes or decks. Apply detects on-disk conflicts. Unsaved Inspector edits are invisible to the tool. [Model contract](model/README.md) · [Verification](evidence/README.md)
