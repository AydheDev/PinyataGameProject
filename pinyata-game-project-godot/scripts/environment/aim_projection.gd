extends Camera3D
## A non-current child inherits the level camera's pose. Camera offsets are
## optical properties, so shake on the parent never moves the aiming ray.

var source: Camera3D
var last_offset: Vector2

func bind(camera: Camera3D) -> void:
	source = camera
	name = "AimProjection"
	source.make_current()
	source.add_child(self)
	sync_lens()
	h_offset = source.h_offset
	v_offset = source.v_offset
	last_offset = Vector2(h_offset, v_offset)

func sync_lens() -> void:
	for property in [&"projection", &"keep_aspect", &"fov", &"near", &"far", &"frustum_offset", &"size"]:
		if get(property) != source.get(property):
			set(property, source.get(property))

func apply_shake(delta_offset: Vector2) -> void:
	# Preserve runtime edits too. Only our own previous displacement is temporary.
	if source.h_offset != last_offset.x:
		h_offset = source.h_offset
	if source.v_offset != last_offset.y:
		v_offset = source.v_offset
	var next := Vector2(h_offset, v_offset) + delta_offset
	if source.h_offset != next.x:
		source.h_offset = next.x
	if source.v_offset != next.y:
		source.v_offset = next.y
	last_offset = next
