extends VBoxContainer
const UI = preload("res://tools/balance/design.gd")
var host
var controls := {}

func setup(owner: Control) -> void:
	host = owner
	%OfferSize.add_item("Actual offer")
	%OfferSize.tooltip_text = "Try a shorter offer by counting only its first draws. The game uses the actual size."
	%OfferSize.item_selected.connect(func(_i): refresh())
	%Hits.tooltip_text = "Number of successful animal contacts before the next strike."
	%Hits.value_changed.connect(func(value):
		host.hits = int(value)
		host.update_preview())
	%Drive.toggled.connect(func(active):
		host.drive = active
		host.update_preview())
	%ResetBuild.pressed.connect(reset_build)
	%BuildOdds.item_activated.connect(func():
		var item: TreeItem = %BuildOdds.get_selected()
		if item:
			add_pick(item.get_metadata(0)))
	%NextNote.add_theme_color_override("font_color", UI.MUTED)
	%Links.add_theme_color_override("font_color", UI.MINT)

func bind_rows() -> void:
	UI.clear(%RankControls)
	controls.clear()
	for key in host.rows:
		if not key.begins_with("perk.") or not key.ends_with(".title"):
			continue
		var id: String = key.get_slice(".",1)
		var line := HBoxContainer.new()
		%RankControls.add_child(line)
		var label := UI.label(line, host.rows[key].draft, UI.INK, 14, true)
		var rank := SpinBox.new()
		rank.custom_minimum_size.x = 76
		rank.accessibility_name = label.text + " owned rank"
		line.add_child(rank)
		rank.value_changed.connect(_rank.bind(id))
		controls[id] = {"label":label, "rank":rank}
	var previous: int = %OfferSize.selected
	%OfferSize.clear()
	%OfferSize.add_item("Actual offer")
	for i in range(1, host.rows["progression.offer_size"].draft):
		%OfferSize.add_item("Preview %d card%s" % [i,"s" if i > 1 else ""])
	%OfferSize.select(maxi(0,previous))

func _rank(value: float, id: String) -> void:
	if value > 0:
		host.ranks[id] = int(value)
	else:
		host.ranks.erase(id)
	host.update_preview()

func reset_build() -> void:
	host.ranks.clear()
	host.hits = 0
	host.drive = false
	%Hits.set_value_no_signal(0)
	%Drive.set_pressed_no_signal(false)
	%OfferSize.select(0)
	host.update_preview()

func add_pick(id: String) -> void:
	var next: Dictionary = host.model.after_pick(id, host.ranks, host.hits, host.drive)
	if next.ok:
		host.ranks = next.ranks
		host.update_preview()
	else:
		host.message("\n".join(next.errors))

func refresh() -> void:
	for id in controls:
		var rank: SpinBox = controls[id].rank
		var limit: int = host.rows["perk." + id + ".limit"].draft
		var owned: int = host.ranks.get(id,0)
		rank.max_value = maxi(limit, owned)
		rank.set_value_no_signal(owned)
		controls[id].label.text = host.rows["perk." + id + ".title"].draft + "  / " + str(limit)
	var preview: Dictionary = host.calculation
	if preview.is_empty():
		return
	%BuildOdds.clear()
	%ActorPreview.clear()
	if not preview.ok:
		%Output.text = "\n".join(preview.errors).get_slice("\n",0)
		%Links.text = ""
		%NextNote.text = "Check the draft and rank limits. Clear build resets only this simulation."
		return
	var stats: Dictionary = preview.stats
	%Output.text = "Hit %d    ·    %s HP / %s m    ·    Timed %s HP / %s m    ·    %s s per swing" % [
		host.hits+1, UI.num(stats.center_damage), UI.num(stats.radius_m), UI.num(stats.timed_damage), UI.num(stats.timed_radius_m), UI.num(stats.interval_s)]
	var links: Dictionary = stats.link_effect
	%Links.text = "Candy ×%s   ·   Effects ×%s   ·   %s" % [UI.num(stats.points), UI.num(stats.effect), ", ".join(stats.links) if stats.links.size() else "No active pairs"]
	if stats.links.size():
		%Links.text += "\n%d jumps   ·   %s m   ·   %s HP   ·   +%d per extra kill" % [links.jumps, UI.num(links.reach_m), UI.num(links.damage), links.candy]
	var count: int = preview.offer_size if %OfferSize.selected <= 0 else mini(preview.offer_size, %OfferSize.selected)
	var titles := ["Perk","Weight","Full offer","Preview","Per parcel"]
	var widths := [145,72,88,80,90]
	for i in host.rows["progression.offer_size"].draft:
		titles.append("Slot %d" % (i+1))
		widths.append(70)
	var root := UI.table(%BuildOdds,titles,widths)
	for card in preview.cards:
		var chance := 0.0
		for i in count:
			chance += card.slots[i]
		var cells := [card.title, UI.num(card.weight), UI.pct(card.chance), UI.pct(chance), UI.pct(card.parcel_chance)]
		for slot in card.slots:
			cells.append(UI.pct(slot))
		var item := UI.line(root, cells, card.reason if card.reason else "Double-click or press Enter to simulate a pick.")
		item.set_metadata(0,card.id)
		item.set_custom_color(3,UI.MINT)
	%NextNote.text = "Actual %d   ·   Preview %d   ·   Bonus offer %s per parcel. Double-click a card or press Enter to simulate a pick." % [preview.offer_size,count,UI.pct(preview.bonus_offer_chance)]
	var actors := UI.table(%ActorPreview,["Spawn","HP","One hit","Reward","Theft"], [120,72,80,90,85])
	for id in stats.actors:
		var row: Dictionary = stats.actors[id]
		UI.line(actors,[id.capitalize(),UI.num(row.hp),"Yes" if row.weak else "No",row.reward,row.theft])
