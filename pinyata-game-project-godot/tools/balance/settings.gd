extends HSplitContainer
const UI = preload("res://tools/balance/design.gd")
const Fields = preload("res://tools/balance/fields.gd")
var host
var form: Fields
var groups := {}
var active := ""
var visible_groups := []
const HELP := {
	"Encounter mix":"Each band must total 100%. Opening hold, middle and late times must increase.",
	"Overdrive":"Rates and multipliers apply while the overflow reserve is active.",
	"Experience":"Chart shows incremental XP cost. The table includes cumulative XP. Growth factors apply when Legacy Curve is off.",
	"Offers":"The first tag sets draw weight. All tags consume their rank budgets. Repeat factor reduces weight per owned rank.",
	"Card inheritance":"Each parent supplies modifiers and shares hit counts. None starts a new chain.",
	"Candy quota":"Normal drain = initial + growth × seconds + acceleration × seconds².",
	"Conveyor":"Scene dimensions come from the saved deck. Belt speed and spawn interval set the base pace.",
	"Timed strikes":"Buffer is the window before contact. Post is the window after contact.",
	"Smash":"Power scales base damage and new animals’ health. Edge fraction sets damage at the radius.",
	"Arrivals":"The arrival ramp multiplies the base spawn interval. Bonus share controls the parcel mix.",
	"Feedback":"Scene-specific shake and hit-stop bindings are marked fixed."
}

func setup(owner: Control) -> void:
	host = owner
	form = Fields.new(owner)
	%Groups.item_selected.connect(select_group)
	%FindSetting.text_changed.connect(func(_text): filter_groups())
	%SectionHelp.add_theme_color_override("font_color", UI.MUTED)

func bind_rows() -> void:
	groups.clear()
	for row in host.rows.values():
		if row.key.begins_with("perk."):
			continue
		if not groups.has(row.group):
			groups[row.group] = []
		groups[row.group].append(row.key)
	filter_groups()

func filter_groups() -> void:
	%Groups.clear()
	visible_groups.clear()
	var query: String = %FindSetting.text.to_lower().strip_edges()
	for group in groups:
		for key in groups[group]:
			var row: Dictionary = host.rows[key]
			var terms := " ".join([group, key, row.label, row.help, row.unit, row.source.get_file()])
			if group.begins_with("Actors"):
				terms += " catalogue"
			if query.is_empty() or terms.to_lower().contains(query):
				visible_groups.append(group)
				%Groups.add_item(group)
				break
	if visible_groups.is_empty():
		%SectionName.text = "No matching settings"
		%SectionHelp.text = "Search perk modifiers in Cards."
		%SettingsScroll.hide()
		return
	%SettingsScroll.show()
	var index := maxi(0, visible_groups.find(active))
	%Groups.select(index)
	select_group(index)

func select_group(index: int) -> void:
	active = visible_groups[index]
	%SectionName.text = active
	%SectionHelp.text = HELP.get(active, "A pair activates once both cards are owned. Use On Trigger for Nth-hit effects." if active.begins_with("Synergies") else "Health is scaled at spawn. Weak actors break on every valid hit. Rewards and theft use candy units.")
	form.fill(%SettingFields, groups[active])
	%SettingsScroll.scroll_vertical = 0
	refresh()

func refresh() -> void:
	%SettingsChart.visible = active in ["Experience","Encounter mix","Candy quota"]
	%XpTable.visible = active == "Experience"
	if active == "Experience":
		var root := UI.table(%XpTable,["Level","Cost (XP)","Cumulative XP"],[90,130,155])
		var labels := []
		var values := []
		for point in host.model.xp_curve(12):
			UI.line(root,[point.level,point.cost,point.threshold])
			labels.append(point.level)
			values.append(point.cost)
		%SettingsChart.show_data("XP needed by level", labels, values)
	elif active == "Encounter mix":
		var labels := []
		var values := []
		var totals := {}
		for key in groups[active]:
			if host.rows[key].unit == "%":
				var band: String = key.get_slice(".",1)
				var value: float = host.rows[key].draft
				totals[band] = totals.get(band, 0.0) + value
				labels.append(key.get_slice(".",2).capitalize())
				values.append(value)
		var headings := []
		for band in totals:
			headings.append(band.capitalize() + " " + UI.num(totals[band]) + "%")
		%SettingsChart.show_data("     /     ".join(headings), labels, values, 100.0)
	elif active == "Candy quota":
		var labels := []
		var values := []
		for t in range(0, 361, 30):
			labels.append(t)
			values.append(host.rows["survival.initial_drain"].draft + host.rows["survival.drain_growth"].draft * t + host.rows["survival.drain_acceleration"].draft * t * t)
		%SettingsChart.show_data("Base demand (candy/s) by active second", labels, values)
