extends RefCounted
## Numeric fields accept full precision and unfinished input. Invalid text stays
## attached to its key across navigation and blocks persistence.
const UI = preload("res://tools/balance/design.gd")
var host
var editors := {}

func _init(owner: Control) -> void:
	host = owner

func fill(parent: Control, keys: Array) -> void:
	UI.clear(parent)
	editors.clear()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for key in keys:
		var row: Dictionary = host.rows[key]
		var label := UI.label(grid, row.label, UI.INK, 14, true)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		var unit: String = "%" if row.unit == "fraction" else row.unit
		var tip := "%s\n%s" % [key, row.source]
		if row.editable and row.type in ["float","int"]:
			tip += "\n%s to %s" % [UI.format_value(row, row.min), UI.format_value(row, row.max)]
		if row.help:
			tip = row.help + "\n" + tip
		if row.unit == "base":
			tip = "Added per rank. Enter 0.25 for +25% of the base value.\n" + tip
		if key.contains(".multiply."):
			tip = "Applied per rank after additions. Use 1 for no multiplier.\n" + tip
		label.tooltip_text = tip
		var editor: Control
		if not row.editable:
			editor = UI.label(grid, UI.format_value(row, row.draft), UI.MUTED)
			editor.mouse_filter = Control.MOUSE_FILTER_PASS
			unit += "  ·  fixed"
		elif key.ends_with(".description"):
			var description := TextEdit.new()
			description.text = host.invalid_text.get(key, row.draft)
			description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			description.custom_minimum_size.y = 62
			description.text_changed.connect(func(): _change(row, description.text))
			description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			description.size_flags_stretch_ratio = 1.6
			editor = description
			grid.add_child(editor)
		elif row.type == "enum":
			var option := OptionButton.new()
			for name in row.options:
				option.add_item(name if name else "None")
			option.select(row.options.find(row.draft))
			option.item_selected.connect(func(index): _change(row, row.options[index]))
			editor = option
			grid.add_child(editor)
		elif row.type == "bool":
			var toggle := CheckButton.new()
			toggle.button_pressed = row.draft
			toggle.toggled.connect(func(value): _change(row, value))
			editor = toggle
			grid.add_child(editor)
		else:
			var entry := LineEdit.new()
			var display: String = UI.format_value(row, row.draft).trim_suffix("%") if row.unit == "fraction" else UI.format_value(row, row.draft)
			entry.text = host.invalid_text.get(key, display)
			entry.select_all_on_focus = true
			entry.text_changed.connect(func(value): _change(row, value))
			entry.text_submitted.connect(func(_value): entry.release_focus())
			if row.type in ["float","int"]:
				entry.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			if row.type == "string" or row.type == "tags":
				entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				entry.size_flags_stretch_ratio = 1.6
			editor = entry
			grid.add_child(editor)
		editor.accessibility_name = row.group + " " + row.label
		editor.custom_minimum_size.x = 112
		editor.tooltip_text = tip
		UI.label(grid, unit, UI.MUTED, 13)
		editors[key] = editor
		_tint(key)

func _change(row: Dictionary, value: Variant) -> void:
	var raw := str(value)
	if row.type in ["float","int"]:
		var number := raw.strip_edges()
		if number.is_valid_float():
			value = number.to_float()
			if row.unit == "fraction":
				value /= 100.0
	host.edit_field(row.key, value, raw)
	_tint(row.key)

func _tint(key: String) -> void:
	var control: Control = editors[key]
	var row: Dictionary = host.rows[key]
	var tint := UI.MUTED if not row.editable else UI.INK
	if host.invalid_text.has(key):
		tint = UI.RED
	elif row.current != row.draft:
		tint = UI.GOLD
	control.add_theme_color_override("font_color", tint)
