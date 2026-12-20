extends Control

signal selected(id: StringName)

const Look = preload("res://scripts/ui/m03/flow_hud.gd")

const DRAG_LIMIT := 15.0
var title := Label.new()
var cards := BoxContainer.new()
var offer: Array = []
var rare_pending := 0
var belt_rect := Rect2()
var deck_size := Vector2.ZERO
var touch_index := -1
var touch_tile := -1
var touch_origin := Vector2.ZERO
var touch_consumed := false
var mouse_tile := -1
var submitted := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("#17152c9c")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	add_child(cards)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.add_theme_constant_override("separation", 6)
	add_child(title)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cards.minimum_size_changed.connect(_fit_cards, CONNECT_DEFERRED)
	resized.connect(_layout)
	hide()

# Viewport coordinates, typically the stable camera's projected belt deck.
func set_belt_rect(projected: Rect2) -> void:
	belt_rect = projected
	if is_node_ready():
		_layout()

func _fit_cards() -> void:
	if cards.size != deck_size:
		cards.size = deck_size

func _layout() -> void:
	var frame := Rect2(Vector2(6, 6), (size - Vector2(12, 12)).max(Vector2.ZERO))
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var deck := Rect2(inverse * belt_rect.position, Vector2.ZERO).expand(inverse * belt_rect.end)
	if belt_rect.has_area():
		deck = deck.intersection(frame)
	if not deck.has_area():
		var fallback := Vector2(minf(frame.size.x, 810), minf(frame.size.y * 0.48, 260))
		deck = Rect2((size - fallback) * 0.5, fallback)
	# Keep the three one-tap targets side by side even on narrow phones.
	var narrow := deck.size.x < 320
	cards.position = deck.position
	deck_size = deck.size
	_fit_cards()
	title.position = Vector2(0, maxf(0, deck.position.y - 30))
	title.size.x = size.x
	var width := deck.size.x / maxi(1, cards.get_child_count())
	for tile in cards.get_children():
		var background: StyleBoxFlat = tile.get_theme_stylebox("panel")
		background.content_margin_left = 3 if narrow else 6
		background.content_margin_right = 3 if narrow else 6
		var stack := tile.get_child(0)
		var font := clampi(int(minf(width / 8.5, deck.size.y / 14)), 12 if narrow else 13, 22)
		stack.add_theme_constant_override("separation", 1 if narrow else 4)
		for label in stack.get_children():
			label.add_theme_constant_override("line_spacing", 0 if narrow else 3)
		stack.get_child(0).add_theme_font_size_override("font_size", font + 2)
		stack.get_child(1).add_theme_font_size_override("font_size", font)
		stack.get_child(2).add_theme_font_size_override("font_size", font)
		if stack.get_child_count() > 3:
			var hint := stack.get_child(3) as Label
			hint.add_theme_font_size_override("font_size", maxi(12, font - 2))
			hint.visible = deck.size.y >= 190 or width >= 210
			# On compact decks keep the unlocking effect visible in the rank row.
			var rank: Label = stack.get_child(1)
			rank.text = rank.get_meta("rank") if hint.visible else rank.get_meta("compact")

func notify_belt_reward(_swing_id: int, count: int) -> void:
	rare_pending += maxi(0, count)
	if visible:
		title.text = "Rare belt bonus"

func show_offer(choices: Array) -> void:
	if choices.is_empty():
		offer.clear()
		hide()
		return
	if choices == offer:
		return
	offer = choices.duplicate(true)
	submitted = false
	mouse_tile = -1
	touch_index = -1
	title.text = "Rare belt bonus" if rare_pending > 0 else "Choose a perk"
	for old in cards.get_children():
		cards.remove_child(old)
		old.queue_free()
	for card: Dictionary in offer:
		var tile := PanelContainer.new()
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.size_flags_horizontal = SIZE_EXPAND_FILL
		tile.size_flags_vertical = SIZE_EXPAND_FILL
		var paint := Look.style(Color("#67438c") if card.limit == 1 else Color("#29495b"), 6)
		if card.get("unlocks", false):
			paint.border_color = Look.MINT
			paint.set_border_width_all(3)
		tile.add_theme_stylebox_override("panel", paint)
		var stack := VBoxContainer.new()
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(stack)
		var rank := "Unique" if card.limit == 1 else "Rank %d/%d" % [card.rank, card.limit]
		var lines := [card.title, rank, card.description]
		if card.has("hint"):
			lines.append(("%s  ·  " % card.link if card.unlocks else "") + card.hint)
		for line in lines:
			var label := Label.new()
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.text = line
			if line == rank:
				label.add_theme_color_override("font_color", Look.GOLD)
				label.set_meta("rank", rank)
				label.set_meta("compact", rank + (" + " + card.link if card.get("unlocks", false) else ""))
			elif stack.get_child_count() == 3:
				label.add_theme_color_override("font_color", Look.MINT)
			stack.add_child(label)
		cards.add_child(tile)
	show()
	_layout()
	# A queued offer can receive a new press before the next deferred sort.
	cards.notification(Container.NOTIFICATION_SORT_CHILDREN)

func _tile_at(point: Vector2) -> int:
	for i in cards.get_child_count():
		var tile: Control = cards.get_child(i)
		if Rect2(Vector2.ZERO, tile.size).has_point(tile.get_global_transform_with_canvas().affine_inverse() * point):
			return i
	return -1

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	get_viewport().set_input_as_handled()
	if submitted or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		touch_edge(event.index, event.pressed, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		if event.index == touch_index and event.position.distance_to(touch_origin) > DRAG_LIMIT:
			touch_consumed = true
	elif touch_index == -1 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _tile_at(event.position)
		if event.pressed:
			mouse_tile = index
		elif index >= 0 and index == mouse_tile:
			_choose(index)
		else:
			mouse_tile = -1

func touch_edge(index: int, pressed: bool, point: Vector2, canceled := false) -> void:
	if not visible or submitted:
		return
	if pressed and touch_index == -1:
		touch_index = index
		touch_origin = point
		touch_tile = _tile_at(point)
		touch_consumed = false
	elif not pressed and touch_index == index:
		touch_index = -1
		if not canceled and not touch_consumed and touch_tile >= 0 and _tile_at(point) == touch_tile:
			if point.distance_to(touch_origin) <= DRAG_LIMIT:
				_choose(touch_tile)

func _choose(index: int) -> void:
	submitted = true
	var id: StringName = offer[index].id
	rare_pending = maxi(0, rare_pending - 1)
	offer = []
	selected.emit.call_deferred(id)
