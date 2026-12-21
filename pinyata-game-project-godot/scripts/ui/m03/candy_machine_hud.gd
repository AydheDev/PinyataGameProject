extends Control

## The main layout scales these authored modules as a group at landscape sizes.
## Narrow portrait windows wrap the production module beneath score and time.
@onready var header: Control = %Header
@onready var score_case: Control = $Header/Score
@onready var production_case: Control = $Header/Production
@onready var clock_case: Control = $Header/RunTimer
@onready var experience_case: Control = %Experience
@onready var score: Label = %ScoreValue
@onready var mode: Label = %ProductionMode
@onready var production_percent: Label = %ProductionPercent
@onready var drain: Label = %Drain
@onready var elapsed: Label = %ElapsedTime
@onready var level: Label = %LevelValue
@onready var experience: Label = %ExperienceValue
@onready var reserve: TextureProgressBar = %Reserve
@onready var overflow: TextureProgressBar = %Overflow
@onready var experience_tube: TextureProgressBar = %ExperienceTube
@onready var _cases: Array[Control] = [score_case, production_case, clock_case]
@onready var _authored_positions: Array[Vector2] = [score_case.position, production_case.position, clock_case.position]
@onready var _score_size := score.get_theme_font_size("font_size")
@onready var _elapsed_size := elapsed.get_theme_font_size("font_size")

func fit(screen: Vector2, footer: float, narrow: bool) -> void:
	var scale_factor := minf(screen.x / header.size.x, screen.y / 768.0)
	header.scale = Vector2.ONE * scale_factor
	header.position = Vector2((screen.x - header.size.x * scale_factor) * 0.5, 6)
	for i in _cases.size():
		_cases[i].position = _authored_positions[i]
	if narrow:
		var row_width := maxf(score_case.size.x + clock_case.size.x, production_case.size.x) + 16.0
		scale_factor = minf(screen.x / row_width, 0.85)
		header.scale = Vector2.ONE * scale_factor
		header.position.x = (screen.x - row_width * scale_factor) * 0.5
		score_case.position = Vector2(4, 0)
		clock_case.position = Vector2(row_width - clock_case.size.x - 4, 0)
		production_case.position = Vector2((row_width - production_case.size.x) * 0.5, score_case.size.y)
	var xp_scale := minf(screen.y / 720.0, (screen.x - 16) / experience_case.size.x)
	if not narrow:
		xp_scale = minf(xp_scale, screen.x / header.size.x)
	experience_case.scale = Vector2.ONE * xp_scale
	experience_case.position = Vector2(
		(screen.x - experience_case.size.x * xp_scale) * 0.5,
		screen.y - footer - (experience_case.size.y * xp_scale - footer) * 0.5)
	if narrow:
		experience_case.position.y = screen.y - 59 - experience_case.size.y * xp_scale

func header_bottom() -> float:
	return production_case.get_global_rect().end.y

func show_values(data: Dictionary) -> void:
	var fraction := clampf(data.fraction, 0, 2)
	var overdrive: bool = data.overdrive
	var needed := maxi(1, data.next_level_xp - data.level_floor)
	var earned := maxi(0, data.xp - data.level_floor)
	_fit_number(score, _group_digits(data.score), _score_size)
	mode.text = "OVERDRIVE" if overdrive else ("OVERFLOW" if fraction > 1.0 else "PRODUCTION")
	mode.modulate = Color("#ffe687") if overdrive else Color.WHITE
	production_percent.text = "%d%%" % roundi(100 * fraction)
	drain.text = "−%.1f/s" % data.drain_per_s
	reserve.value = minf(fraction, 1.0)
	overflow.value = maxf(0, fraction - 1.0)
	level.text = str(data.level)
	experience.text = "XP %s / %s" % [_group_digits(earned), _group_digits(needed)]
	experience_tube.value = float(earned) / needed
	# Keep the meter graphics decorative for assistive technology.
	score.accessibility_name = "Score " + score.text
	production_percent.accessibility_name = "%s %s, draining %.1f per second" % [mode.text, production_percent.text, data.drain_per_s]
	level.accessibility_name = "Level " + level.text
	experience.accessibility_description = "Progress toward the next level"

func show_time(seconds: float) -> void:
	var whole := floori(maxf(seconds, 0.0))
	var minutes := floori(whole / 60.0)
	var text := "%02d:%02d" % [minutes, whole % 60]
	if text != elapsed.text or elapsed.accessibility_name.is_empty():
		_fit_number(elapsed, text, _elapsed_size)
		elapsed.accessibility_name = "Elapsed time, %d minutes %d seconds" % [minutes, whole % 60]

func show_final() -> void:
	score_case.hide()
	production_case.hide()
	experience_case.hide()

func _fit_number(label: Label, text: String, font_size: int) -> void:
	if label.text == text:
		return
	var font := label.get_theme_font("font")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	label.add_theme_font_size_override("font_size", maxi(14, floori(font_size * minf(1, label.size.x / maxf(1, width + 3)))))
	label.text = text

static func _group_digits(value: int) -> String:
	var digits := str(absi(value))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return ("−" if value < 0 else "") + digits
