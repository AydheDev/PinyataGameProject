extends VBoxContainer
const UI = preload("res://tools/balance/design.gd")
var host

func setup(owner: Control) -> void:
	host = owner
	UI.primary(%SavePreset)
	%SavePreset.pressed.connect(save)
	%PresetName.text_submitted.connect(func(_text):
		if not %SavePreset.disabled:
			save())
	%PresetsLoad.pressed.connect(func(): prepare(%PresetsList, false))
	%BackupsLoad.pressed.connect(func(): prepare(%BackupsList, true))
	%Recover.pressed.connect(func(): host.guard("Prepare recovery from an interrupted write?", recover))
	%PresetsList.item_selected.connect(func(_index): %PresetsLoad.disabled = false)
	%BackupsList.item_selected.connect(func(_index): %BackupsLoad.disabled = false)

func bind_rows() -> void:
	%Storage.text = "Local storage   ·   " + host.model.bindings().storage
	refresh()

func refresh() -> void:
	_populate(%PresetsList, host.model.snapshots(), %PresetsLoad)
	_populate(%BackupsList, host.model.backups(), %BackupsLoad)

func _populate(list: ItemList, names: PackedStringArray, button: Button) -> void:
	list.clear()
	names.reverse()
	for item in names:
		list.add_item(item)
	button.disabled = names.is_empty()
	if not names.is_empty():
		list.select(0)

func save() -> void:
	if not host.invalid_text.is_empty() or not host.model.save_snapshot(%PresetName.text):
		host.message("Could not save preset. " + host.model.last_error)
		return
	var saved: String = %PresetName.text
	%PresetName.clear()
	refresh()
	for i in %PresetsList.item_count:
		if %PresetsList.get_item_text(i) == saved:
			%PresetsList.select(i)
			%PresetsList.ensure_current_is_visible()
	host.status("Saved local preset   ·   " + saved, UI.MINT)

func prepare(list: ItemList, backup: bool) -> void:
	if list.get_selected_items().is_empty():
		return
	var chosen := list.get_item_text(list.get_selected_items()[0])
	host.guard("Replace pending edits with " + chosen + "?", load_values.bind(chosen, backup))

func load_values(chosen: String, backup: bool) -> void:
	var ok: bool = host.model.restore(chosen) if backup else host.model.load_snapshot(chosen)
	if ok:
		host.rebuild("Draft prepared from " + chosen + ". Review changes before applying.")
	else:
		host.message(host.model.last_error)

func recover() -> void:
	if host.model.recover_interrupted():
		host.rebuild("Recovery checked. Review any pending changes before applying.")
	else:
		host.message(host.model.last_error)
