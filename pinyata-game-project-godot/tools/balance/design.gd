extends RefCounted

const INK := Color("edf3fc")
const MUTED := Color("a5b6d1")
const MINT := Color("60e3c0")
const GOLD := Color("ffca78")
const RED := Color("ff9389")
const LILAC := Color("b2adff")
const NIGHT := Color("0d1422")
const PANEL := Color("172234")
const LINE := Color("32445c")
const ACTIVE := Color("244557")

static func box(fill: Color, pad := 8, radius := 6, stroke := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(pad)
	if stroke.a:
		style.border_color = stroke
		style.set_border_width_all(1)
	return style

static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	for kind in ["Label", "Button", "OptionButton", "CheckBox", "LineEdit", "Tree", "ItemList", "TextEdit", "TabContainer", "PopupMenu"]:
		theme.set_color("font_color", kind, INK)
		theme.set_color("font_hover_color", kind, Color.WHITE)
		theme.set_color("font_selected_color", kind, Color.WHITE)
		theme.set_color("font_disabled_color", kind, Color("7c8ea8"))
		theme.set_color("font_focus_color", kind, MINT)
		theme.set_stylebox("focus", kind, box(Color.TRANSPARENT, 0, 5, MINT))
	for kind in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", kind, box(Color("25344a"), 8))
		theme.set_stylebox("hover", kind, box(LINE, 8))
		theme.set_stylebox("pressed", kind, box(ACTIVE, 8))
		theme.set_stylebox("disabled", kind, box(Color("1b283b"), 8))
	for kind in ["Tree", "ItemList"]:
		theme.set_stylebox("panel", kind, box(PANEL, 4))
		for state in ["selected", "selected_focus", "selected_mirrored", "selected_focus_mirrored"]:
			theme.set_stylebox(state, kind, box(ACTIVE, 0, 3))
		theme.set_stylebox("hovered", kind, box(Color("203149"), 0, 3))
		theme.set_constant("v_separation", kind, 10)
		theme.set_constant("h_separation", kind, 6)
	for state in ["title_button_normal","title_button_hover","title_button_pressed"]:
		theme.set_stylebox(state, "Tree", box(Color("202f45"), 6, 2))
	theme.set_color("title_button_color", "Tree", MUTED)
	theme.set_constant("draw_guides", "Tree", 0)
	theme.set_stylebox("panel", "TabContainer", box(PANEL, 8, 6))
	theme.set_stylebox("tab_selected", "TabContainer", box(ACTIVE, 10, 5))
	theme.set_stylebox("tab_unselected", "TabContainer", box(NIGHT, 10, 5))
	theme.set_stylebox("tab_hovered", "TabContainer", box(LINE, 10, 5))
	theme.set_color("font_selected_color", "TabContainer", MINT)
	theme.set_color("font_unselected_color", "TabContainer", MUTED)
	for kind in ["LineEdit","TextEdit"]:
		theme.set_stylebox("normal", kind, box(NIGHT, 7, 5, LINE))
		theme.set_stylebox("read_only", kind, box(PANEL, 7))
		theme.set_color("font_placeholder_color", kind, MUTED)
		theme.set_color("caret_color", kind, MINT)
	for kind in ["VBoxContainer", "HBoxContainer"]:
		theme.set_constant("separation", kind, 8)
	return theme

static func primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", box(MINT, 9))
	button.add_theme_stylebox_override("hover", box(MINT.lightened(0.18), 9))
	button.add_theme_stylebox_override("pressed", box(MINT.darkened(0.15), 9))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, NIGHT)

static func label(parent: Node, value: String, tint := INK, font_size := 14, wrap := false) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_color_override("font_color", tint)
	node.add_theme_font_size_override("font_size", font_size)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(node)
	return node

static func clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func table(tree: Tree, titles: Array, widths: Array) -> TreeItem:
	tree.clear()
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.columns = titles.size()
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_expand(i, i == 0)
		tree.set_column_custom_minimum_width(i, widths[i])
	return tree.create_item()

static func line(parent: TreeItem, cells: Array, tip := "") -> TreeItem:
	var item := parent.create_child()
	for i in cells.size():
		item.set_text(i, str(cells[i]))
		item.set_tooltip_text(i, tip if not tip.is_empty() else str(cells[i]))
		if i > 0:
			item.set_text_alignment(i, HORIZONTAL_ALIGNMENT_CENTER)
	return item

static func num(value: Variant, digits := 4) -> String:
	return String.num(float(value), digits).trim_suffix(".0")

static func pct(value: float) -> String:
	return num(value * 100, 2) + "%"

static func format_value(row: Dictionary, value: Variant) -> String:
	if row.unit == "fraction":
		return num(float(value) * 100, 8) + "%"
	if value is float:
		return num(value, 8)
	return str(value)
