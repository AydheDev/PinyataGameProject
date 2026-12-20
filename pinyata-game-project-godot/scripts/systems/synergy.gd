extends Resource
## Owning both cards unlocks a single effect regardless of their ranks.
@export var id: StringName
@export var title: String
@export var first: StringName
@export var second: StringName
## Require either constituent's Nth-hit trigger on this contact.
@export var on_trigger := false
@export_group("Timed chain")
@export_range(0, 4) var jumps := 0
@export_range(0.1, 8.0, 0.1, "suffix:m") var reach_m := 4.0
@export_range(0.1, 10.0, 0.1) var damage := 2.0
@export_group("Group candy")
@export_range(0, 10) var candy_per_extra := 0

func active(ranks: Dictionary) -> bool:
	return first != second and ranks.get(first, 0) > 0 and ranks.get(second, 0) > 0

func partner(card: StringName) -> StringName:
	return second if card == first else (first if card == second else &"")

func benefit() -> String:
	var parts := PackedStringArray()
	if jumps > 0:
		parts.append("Timed kills arc ×%d" % jumps)
	if candy_per_extra > 0:
		parts.append("+%d per extra kill" % candy_per_extra)
	return ", ".join(parts) + (" on trigger" if on_trigger else "")
