extends TextureProgressBar

@export var leak_threshold: float = 0.72     # Vanaf 72% charge begint de balk te stomen
@export var max_shake: float = 1.6           # Subtiele trilling bij hoge druk (> 85%)
@export var enable_steam: bool = true        # Opstijgende stoompluim aan de top

var _charge_ratio: float = 0.0
var _base_position: Vector2
var _base_scale: Vector2 = Vector2.ONE
var _was_full: bool = false
var _pop_scale: float = 0.0
var _flash_amount: float = 0.0
var _puffs: Array[Dictionary] = []
var _steam_timer: float = 0.0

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
		if enable_steam:
			_spawn_steam_burst(4)
	elif charge_ratio < 0.95:
		_was_full = false

	if charge_ratio <= 0.0:
		_was_full = false
		_pop_scale = 0.0
		_flash_amount = 0.0
		_puffs.clear()
		scale = _base_scale
		modulate = Color.WHITE
		position = _base_position
		queue_redraw()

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

	# 4. Opstijgende rook/stoom updaten
	if enable_steam:
		if _charge_ratio > leak_threshold:
			_steam_timer -= delta
			if _steam_timer <= 0.0:
				var t: float = (_charge_ratio - leak_threshold) / (1.0 - leak_threshold)
				_steam_timer = lerpf(0.14, 0.05, clampf(t, 0.0, 1.0))
				_spawn_steam_burst(1)
		_update_puffs(delta)

	queue_redraw()

func _draw() -> void:
	for p in _puffs:
		var progress: float = 1.0 - clampf(p.life / p.max_life, 0.0, 1.0)
		var alpha: float = sin(progress * PI) * 0.78 if progress < 0.2 else (1.0 - progress) * 0.85
		draw_circle(p.pos, p.radius, Color(1.0, 1.0, 1.0, alpha))

func _spawn_steam_burst(count: int) -> void:
	var top_center := Vector2(size.x * 0.5, size.y * 0.02)
	for i in range(count):
		var max_life: float = randf_range(0.65, 0.95)
		_puffs.append({
			"pos": top_center + Vector2(randf_range(-size.x * 0.12, size.x * 0.12), 0.0),
			"vel": Vector2(
				randf_range(-size.x * 0.22, size.x * 0.22),
				-size.y * randf_range(0.65, 1.05)
			),
			"radius": size.x * randf_range(0.11, 0.16),
			"grow_speed": size.x * randf_range(0.22, 0.34),
			"age": 0.0,
			"phase": randf() * TAU,
			"swirl_freq": randf_range(7.0, 11.0),
			"swirl_amp": size.x * randf_range(0.28, 0.48),
			"life": max_life,
			"max_life": max_life
		})

func _update_puffs(delta: float) -> void:
	for i in range(_puffs.size() - 1, -1, -1):
		var p: Dictionary = _puffs[i]
		p.life -= delta
		p.age += delta
		p.vel.y -= size.y * 0.35 * delta
		p.vel.x = move_toward(p.vel.x, 0.0, size.x * 0.3 * delta)
		var curl_x: float = cos(p.age * p.swirl_freq + p.phase) * p.swirl_amp
		p.pos += (p.vel + Vector2(curl_x, 0.0)) * delta
		p.radius += p.grow_speed * delta
		if p.life <= 0.0:
			_puffs.remove_at(i)