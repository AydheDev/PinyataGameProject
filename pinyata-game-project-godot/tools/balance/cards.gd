extends HSplitContainer
const UI = preload("res://tools/balance/design.gd")
const Fields = preload("res://tools/balance/fields.gd")
const STATS := ["damage","radius","speed","effect","points"]
var host
var form: Fields
var selected := ""
var ids := []
var sort_column := -1
var descending := false
var syncing := false

func setup(owner: Control) -> void:
	host = owner
	form = Fields.new(owner)
	for title in ["Offer odds", "Card stats", "Modifiers"]:
		%Columns.add_item(title)
	%InspectorTabs.set_tab_title(0, "Edit card")
	%InspectorTabs.set_tab_title(1, "By rank")
	%Search.text_changed.connect(func(_text): refresh())
	%Columns.item_selected.connect(func(_index):
		sort_column = -1
		refresh())
	%CardList.item_selected.connect(_select)
	%CardList.column_title_clicked.connect(func(column, button):
		if button == MOUSE_BUTTON_LEFT:
			descending = not descending if sort_column == column else column > 0
			sort_column = column
			refresh())
	%CardList.add_theme_constant_override("v_separation", 10)
	%Pick.pressed.connect(func(): %Build.add_pick(selected))
	%Pick.tooltip_text = "Simulate choosing this card. See the next offer and build stats in Build simulator."
	%ChanceNote.add_theme_color_override("font_color", UI.MUTED)
	%TriggerNote.add_theme_color_override("font_color", UI.LILAC)
	%RankNote.add_theme_color_override("font_color", UI.MUTED)

func bind_rows() -> void:
	ids.clear()
	for key in host.rows:
		if key.begins_with("perk.") and key.ends_with(".title"):
			ids.append(key.get_slice(".", 1))
	if selected not in ids:
		selected = ids[0] if ids else ""
	_show_fields()

func _show_fields() -> void:
	var prefix := "perk." + selected + "."
	form.fill(%CardFields, host.rows.keys().filter(func(key): return key.begins_with(prefix)))
	%Edit.scroll_vertical = 0

func _select() -> void:
	if syncing or %CardList.get_selected() == null:
		return
	selected = %CardList.get_selected().get_metadata(0)
	_show_fields()
	_detail()

func _get_value(id: String, suffix: String) -> Variant:
	return host.rows["perk." + id + "." + suffix].draft

func _modifiers(id: String, stat: String) -> String:
	var sum: float = _get_value(id, "add." + stat)
	var factor: float = _get_value(id, "multiply." + stat)
	var parts := PackedStringArray()
	if sum != 0:
		parts.append("+" + UI.pct(sum))
	if factor != 1:
		parts.append("×" + UI.num(factor))
	return " ".join(parts) if parts.size() else "—"

func _card(id: String) -> Dictionary:
	for card in host.calculation.cards:
		if card.id == id:
			return card
	return {}

func refresh() -> void:
	if host.calculation.is_empty():
		return
	syncing = true
	var mode: int = %Columns.selected
	var titles := [["Card", "Owned", "Max", "Base", "Effective", "Offer %", "Parcel %"],
		["Card", "Max", "Scope", "Tags", "Every", "Description"],
		["Card", "Damage", "Radius", "Speed", "Effects", "Candy"]][mode] as Array
	var widths := [[130,65,48,54,82,78,75],[135,50,80,130,65,415],[140,90,83,85,85,86]][mode] as Array
	if sort_column >= 0:
		titles[sort_column] += " ↓" if descending else " ↑"
	var root := UI.table(%CardList, titles, widths)
	var query: String = %Search.text.strip_edges().to_lower()
	var entries := []
	for id in ids:
		var name_text: String = _get_value(id, "title")
		var tags: String = _get_value(id, "tags")
		var desc: String = _get_value(id, "description")
		var scope: String = _get_value(id, "scope")
		var limit: int = _get_value(id, "limit")
		var every: int = _get_value(id, "every")
		var modifiers := [name_text]
		var terms := [name_text, tags, desc, scope, id]
		for stat in STATS:
			var change := _modifiers(id, stat)
			modifiers.append(change)
			if change != "—":
				terms.append(stat)
		if not query.is_empty() and not " ".join(terms).to_lower().contains(query):
			continue
		var card := _card(id)
		var cells := [name_text, host.ranks.get(id, 0), limit, UI.num(_get_value(id, "weight")), "—", "—", "—"]
		if not card.is_empty():
			cells[4] = UI.num(card.weight)
			cells[5] = UI.pct(card.chance)
			cells[6] = UI.pct(card.parcel_chance)
		if mode == 1:
			cells = [name_text, limit, scope, tags, str(every) if every else "Passive", desc]
		elif mode == 2:
			cells = modifiers
		var tip := "%s   ·   %s\n%s\n%s\n%s" % [name_text, id, desc, tags, card.get("reason","")]
		var value := str(cells[maxi(0, sort_column)]).trim_suffix("%").to_lower()
		entries.append({"id":id, "cells":cells, "tip":tip.strip_edges(), "value":value})
	if sort_column >= 0:
		entries.sort_custom(func(a,b):
			var comp: int = a.value.naturalnocasecmp_to(b.value)
			if a.value.is_valid_float() and b.value.is_valid_float():
				comp = signf(a.value.to_float() - b.value.to_float())
			return comp > 0 if descending else comp < 0)
	if not entries.is_empty() and not entries.any(func(e): return e.id == selected):
		selected = entries[0].id
		_show_fields()
	for entry in entries:
		var item := UI.line(root, entry.cells, entry.tip)
		item.set_metadata(0, entry.id)
		item.set_custom_color(0, UI.INK)
		if mode == 0:
			item.set_custom_color(5, UI.MINT)
			item.set_custom_color(6, UI.LILAC)
			item.set_tooltip_text(4, "Draw weight after tag weighting, repeat discount and caps.\n" + entry.tip)
			item.set_tooltip_text(5, "Calculated chance of appearing anywhere in one full level offer.\n" + entry.tip)
			item.set_tooltip_text(6, "Chance per broken parcel, including the bonus roll.\n" + entry.tip)
		if entry.id == selected:
			item.select(0)
	syncing = false
	%Inspector.visible = not entries.is_empty()
	if entries.is_empty():
		%ChanceNote.text = "No cards match this search."
		%Slots.hide()
		return
	_detail()

func _detail() -> void:
	if not selected:
		return
	var card := _card(selected)
	%Selected.text = _get_value(selected, "title")
	%Pick.disabled = not card.get("eligible", false)
	%Slots.visible = not card.is_empty()
	%RankTable.clear()
	%RankChart.visible = not card.is_empty()
	%TriggerNote.text = ""
	if card.is_empty():
		%RankNote.text = "Fix the validation issue to calculate rank previews."
		%ChanceNote.text = %RankNote.text
		return
	var result: Dictionary = host.calculation
	%ChanceNote.text = "Calculated   ·   %d cards per offer   ·   %s bonus roll per parcel" % [result.offer_size, UI.pct(result.bonus_chance)]
	if card.reason:
		%ChanceNote.text += "\n" + card.reason
	var labels := []
	var values := []
	for i in card.slots.size():
		labels.append("Slot %d   %s" % [i+1, UI.pct(card.slots[i])])
		values.append(card.slots[i] * 100)
	%Slots.show_data(card.title + "   /   calculated probability by slot", labels, values)
	%RankNote.text = "Next contact, holding other ranks fixed. Damage in HP, radii in metres, interval in seconds."
	var parent := UI.table(%RankTable, ["Rank","Hit","Timed","Radius","Timed m","Beat","Candy","FX","Trigger","At hit"],[50,55,60,64,74,58,60,52,68,65])
	var y := []
	var x := []
	var metric := "center_damage"
	for stat in ["damage", "radius", "speed", "points", "effect"]:
		if _modifiers(selected, stat) != "—":
			metric = {"damage":"center_damage", "radius":"radius_m", "speed":"interval_s", "points":"points", "effect":"effect"}[stat]
			break
	var metric_label: String = {"center_damage":"Damage (HP)", "radius_m":"Radius (m)", "interval_s":"Interval (s)", "points":"Candy (×)", "effect":"Effects (×)"}[metric]
	var rows: Array = host.model.rank_previews(selected, host.ranks, host.hits, host.drive)
	for row in rows:
		if not row.ok:
			var invalid := UI.line(parent, [row.rank,"Limit"], "\n".join(row.errors))
			invalid.set_custom_color(1, UI.RED)
			continue
		var stats: Dictionary = row.stats
		var effect := "—"
		var trigger := "—"
		if row.next_trigger_hit:
			trigger = str(row.next_trigger_hit)
			effect = UI.num(row.trigger_stats.center_damage)
		var tip := "Passive or unowned"
		if row.next_trigger_hit:
			var proc: Dictionary = row.trigger_stats
			tip = "Hit %d   ·   %s HP / %s m\nTimed   %s HP / %s m\nCandy ×%s   ·   Effects ×%s\nInterval %s s" % [
				row.next_trigger_hit, UI.num(proc.center_damage), UI.num(proc.radius_m), UI.num(proc.timed_damage),
				UI.num(proc.timed_radius_m), UI.num(proc.points), UI.num(proc.effect), UI.num(proc.interval_s)]
		var line := UI.line(parent, [row.rank, UI.num(stats.center_damage), UI.num(stats.timed_damage),
			UI.num(stats.radius_m), UI.num(stats.timed_radius_m), UI.num(stats.interval_s), UI.num(stats.points)+"×", UI.num(stats.effect)+"×", trigger,effect], tip)
		if card.rank == row.rank:
			line.set_custom_color(0, UI.MINT)
		x.append(str(row.rank))
		y.append(row.trigger_stats.get(metric, stats[metric]))
	%RankChart.show_data(metric_label + " by rank" + (" on trigger" if card.every else ""), x, y)
	%TriggerNote.text = "Every %d hits. Hover a rank for the triggered profile." % card.every if card.every else "Passive   ·   changes apply with every rank."
