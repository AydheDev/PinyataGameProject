extends MarginContainer

const Model = preload("res://tools/balance/model/balance_model.gd")
const UI = preload("res://tools/balance/design.gd")
@export_file("*.tscn") var level_path := Model.MAIN
var model := Model.new()
var rows := {}
var invalid_text := {}
var invalid_messages := {}
var ranks := {}
var hits := 0
var drive := false
var calculation := {}
var problems := PackedStringArray()
var action := Callable()
var loaded := false
var pages: Array
var _scheduled := false
var _status_text := ""

func _ready() -> void:
	theme = UI.make_theme()
	# Leave room for both the filter rows and timeline at laptop resolutions.
	var history_theme := UI.make_theme()
	for kind in ["HBoxContainer", "VBoxContainer"]:
		history_theme.set_constant("separation", kind, 4)
	for kind in ["Button", "OptionButton", "LineEdit", "TabContainer"]:
		for state in history_theme.get_stylebox_list(kind):
			if state == "focus":
				continue
			var style := history_theme.get_stylebox(state, kind)
			style.content_margin_top = 4
			style.content_margin_bottom = 4
	history_theme.set_constant("v_separation", "Tree", 5)
	%History.theme = history_theme
	# The browser uses a full-rect Control. Its anchored contents can require
	# extra room when status messages wrap or an export path appears.
	for child in %History.get_children():
		if child is Control:
			child.minimum_size_changed.connect(_fit_browser.bind(child))
			_fit_browser(child)
	get_window().title = "Balance Studio  ·  PinyataGame"
	get_window().min_size = Vector2i(960, 660)
	get_tree().auto_accept_quit = false
	pages = [%Cards, %Build, %Settings, %History, %Presets]
	for i in pages.size():
		%Pages.set_tab_title(i, ["Cards", "Build simulator", "Game settings", "Run history", "Presets & backups"][i])
	%Level.text = "  /  " + level_path.get_file()
	%Level.tooltip_text = level_path
	UI.primary(%Review)
	%Review.pressed.connect(review)
	%Discard.pressed.connect(func(): guard("Discard all pending edits?", discard))
	%Reload.pressed.connect(func(): guard("Replace the draft with the latest saved resources?", reload_disk))
	%Confirmation.confirmed.connect(func(): action.call())
	%ApplyDialog.confirmed.connect(apply_draft)
	%Details.pressed.connect(func(): message(_status_text))
	%Review.tooltip_text = "Review differences and file paths before applying   Ctrl+Enter"
	%Discard.tooltip_text = "Reset all draft values to the loaded version"
	%Reload.tooltip_text = "Read the selected level and its saved resources again"
	%Pages.tab_changed.connect(_tab)
	for page in [%Cards, %Build, %Settings, %Presets]:
		page.setup(self)
	reload_disk()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.NIGHT)

func _fit_browser(content: Control) -> void:
	%History.custom_minimum_size = content.get_combined_minimum_size().max(Vector2(520, 490))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		guard("Close and discard pending edits?", get_tree().quit)

func _exit_tree() -> void:
	if get_tree():
		get_tree().auto_accept_quit = true

func _shortcut_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_F:
			if %Pages.current_tab == 2:
				%FindSetting.grab_focus()
				%FindSetting.select_all()
			else:
				%Pages.current_tab = 0
				%Search.grab_focus()
				%Search.select_all()
		KEY_S:
			%Pages.current_tab = 4
			%PresetName.grab_focus()
		KEY_ENTER, KEY_KP_ENTER:
			review()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			%Pages.current_tab = event.keycode - KEY_1
		_:
			return
	get_viewport().set_input_as_handled()

func message(text: String) -> void:
	%Message.title = "Balance Studio"
	%Message.dialog_text = text
	%Message.popup_centered_clamped(Vector2i(560, 150))

func guard(prompt: String, callback: Callable) -> void:
	if loaded and (not model.changes().is_empty() or not invalid_text.is_empty()):
		action = callback
		%Confirmation.dialog_text = prompt + "\nSave a preset first to keep these edits."
		%Confirmation.ok_button_text = "Discard draft and continue"
		%Confirmation.popup_centered()
	else:
		callback.call()

func reload_disk() -> void:
	if not model.open(level_path):
		if not loaded:
			for i in [0, 1, 2, 4]:
				%Pages.set_tab_disabled(i, true)
			%Pages.current_tab = 3
			%Review.disabled = true
			%Discard.disabled = true
		status(model.last_error, UI.RED)
		message(model.last_error)
		return
	loaded = true
	for i in [0, 1, 2, 4]:
		%Pages.set_tab_disabled(i, false)
	rebuild()
	print("Balance Studio loaded %s with %d fields" % [level_path, rows.size()])

func discard() -> void:
	model.revert()
	rebuild("Draft discarded.")

func rebuild(note := "") -> void:
	invalid_text.clear()
	invalid_messages.clear()
	rows.clear()
	for row in model.fields():
		rows[row.key] = row
	%Cards.bind_rows()
	%Build.bind_rows()
	%Settings.bind_rows()
	%Presets.bind_rows()
	update_preview()
	if note and problems.is_empty():
		status(note, UI.MINT)

func edit_field(key: String, value: Variant, raw: String) -> void:
	if model.set_value(key, value):
		invalid_messages.erase(key)
		invalid_text.erase(key)
		for row in model.fields():
			if row.key == key:
				rows[key] = row
				break
	else:
		invalid_text[key] = raw
		invalid_messages[key] = model.last_error
	%Review.disabled = true
	if not _scheduled:
		_scheduled = true
		update_preview.call_deferred()

func _tab(index: int) -> void:
	if loaded and index != 3:
		pages[index].refresh()

func update_preview() -> void:
	_scheduled = false
	problems = PackedStringArray(invalid_messages.values())
	problems.append_array(model.validate())
	calculation = model.odds(ranks, hits, drive) if problems.is_empty() else {"ok":false, "errors":problems, "cards":[]}
	var count := model.changes().size()
	%Review.text = "Review changes (%d)" % count
	%Review.disabled = count == 0 or not problems.is_empty()
	%Discard.disabled = count == 0 and invalid_text.is_empty()
	%SavePreset.disabled = not problems.is_empty()
	if not problems.is_empty():
		status("\n".join(problems), UI.RED)
	elif not calculation.ok:
		status("Preview build   ·   " + "\n".join(calculation.errors) + "  Clear or adjust ranks in Build simulator.", UI.GOLD)
	elif count:
		status("Draft   ·   %d pending changes. Review before applying to shared resources." % count, UI.GOLD)
	else:
		status("Saved values   ·   %d settings   ·   Ctrl+1–5 switch tabs    Ctrl+S save preset" % rows.size(), UI.MUTED)
	_tab(%Pages.current_tab)

func status(text: String, color: Color) -> void:
	_status_text = text
	%Status.text = text.get_slice("\n", 0)
	%Status.tooltip_text = text
	%Status.add_theme_color_override("font_color", color)

func review() -> void:
	if not loaded:
		return
	update_preview()
	if %Review.disabled:
		return
	var root := UI.table(%Changes, ["Field", "Saved", "Draft", "Resource"], [195, 98, 98, 275])
	for row in model.changes():
		var item := UI.line(root, [row.key, UI.format_value(row, row.current), UI.format_value(row, row.draft), row.source.trim_prefix("res://resources/")])
		item.set_custom_color(2, UI.GOLD)
		item.set_tooltip_text(3, row.source)
	%ApplyDialog.popup_centered_clamped(Vector2i(920, 460))

func apply_draft() -> void:
	if not invalid_text.is_empty() or not model.apply():
		message("Apply failed. " + model.last_error)
		return
	rebuild("Applied   ·   Backup " + model.last_backup + "   ·   Restart Play to load saved values.")
