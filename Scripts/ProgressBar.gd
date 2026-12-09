extends TextureProgressBar

@export var max_shake: float = 1.6           # Subtiele trilling bij hoge druk (> 85%)

var _charge_ratio: float = 0.0
var _base_position: Vector2
var _base_scale: Vector2 = Vector2.ONE
var _was_full: bool = false
var _pop_scale: float = 0.0
var _flash_amount: float = 0.0

func _ready() -> void:
	_base_position = position
	_base_scale = scale
	pivot_offset = Vector2(size.x * 0.5, size.y)
	var player = get_parent()
	player.charge_changed.connect(_on_charge_changed)
	visible = false

func _on_charge_changed(charge_ratio: float) -> void:
	_charge_ratio = charge_ratio
	value = charge_ratio * 100.0
	visible = charge_ratio > 0.0

	if charge_ratio >= 0.99 and not _was_full:
		_was_full = true
		_pop_scale = 0.24
		_flash_amount = 1.0
	elif charge_ratio < 0.95:
		_was_full = false

	if charge_ratio <= 0.0:
		_was_full = false
		_pop_scale = 0.0
		_flash_amount = 0.0
		scale = _base_scale
		modulate = Color.WHITE
		position = _base_position

func _process(delta: float) -> void:
	if not visible:
		return

	# 1. Veer-compressie + pop-animatie terugveren naar normaal
	_pop_scale = move_toward(_pop_scale, 0.0, delta * 1.4)
	var compress_x: float = 1.0 + (_charge_ratio * 0.12) + _pop_scale
	var compress_y: float = 1.0 - (_charge_ratio * 0.04) + (_pop_scale * 0.6)
	scale = _base_scale * Vector2(compress_x, compress_y)

	# 2. Witte flits laten uitfaden
	_flash_amount = move_toward(_flash_amount, 0.0, delta * 3.5)
	var boost: float = 1.0 + (_flash_amount * 0.75)
	modulate = Color(boost, boost, boost, 1.0)

	# 3. Lichte overdruk-trilling vlak voor de top
	if _charge_ratio > 0.85:
		var intensity: float = ((_charge_ratio - 0.85) / 0.15) * max_shake
		position = _base_position + Vector2(
			randf_range(-intensity, intensity),
			randf_range(-intensity * 0.5, intensity * 0.5)
		)
	else:
		position = _base_position