extends TextureProgressBar

# Alle vormen gaan in een lijst driehoeken: 1 draw call (zie Scripts/gebakken_vormen.gd).
const GebakkenVormenScript = preload("res://Scripts/gebakken_vormen.gd")
var _d := GebakkenVormenScript.Driehoeken.new()

@export var leak_threshold: float = 0.72     # Vanaf 72% charge begint de balk te stomen en lekken
@export var edge_inset: float = 4.0          # Verhoog dit als je PNG transparante randruimte heeft
@export var max_shake: float = 1.6           # Subtiele trilling bij hoge druk (> 85%)
@export var enable_steam: bool = true        # Opstijgende stoompluim aan de top
@export var enable_leak: bool = true         # Druppels die strak langs de rand omlaag lekken

var _charge_ratio: float = 0.0
var _base_position: Vector2
var _base_scale: Vector2 = Vector2.ONE
var _was_full: bool = false
var _pop_scale: float = 0.0
var _flash_amount: float = 0.0
var _puffs: Array[Dictionary] = []
var _drips: Array[Dictionary] = []
var _steam_timer: float = 0.0
var _drip_timer: float = 0.0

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
		if enable_leak:
			_spawn_drip(-1.0)
			_spawn_drip(1.0)
	elif charge_ratio < 0.95:
		_was_full = false

	if charge_ratio <= 0.0:
		_was_full = false
		_pop_scale = 0.0
		_flash_amount = 0.0
		_puffs.clear()
		_drips.clear()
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

	# 5. Druppels langs de rand updaten
	if enable_leak:
		if _charge_ratio > leak_threshold:
			_drip_timer -= delta
			if _drip_timer <= 0.0:
				var t: float = (_charge_ratio - leak_threshold) / (1.0 - leak_threshold)
				_drip_timer = lerpf(0.28, 0.10, clampf(t, 0.0, 1.0))
				_spawn_drip()
		_update_drips(delta)

	queue_redraw()

func _draw() -> void:
	# 1. Opstijgende rookpluim boven de balk
	for p in _puffs:
		var progress: float = 1.0 - clampf(p.life / p.max_life, 0.0, 1.0)
		var alpha: float = sin(progress * PI) * 0.78 if progress < 0.2 else (1.0 - progress) * 0.85
		_d.cirkel(p.pos, p.radius, Color(1.0, 1.0, 1.0, alpha))

	# 2. Druppels die strak langs de buitenrand omlaag glijden
	for d in _drips:
		var col: Color = d.color
		var r: float = d.radius

		if not d.detached:
			_d.cirkel(d.anchor, r * 0.6, col)
			_d.lijn(d.anchor, d.pos, col, r * 1.3, true)
			_d.cirkel(d.pos, r * 1.15, col)
		else:
			var speed: float = d.vel.length()
			var tail_dir: Vector2 = -d.vel.normalized() if speed > 1.0 else Vector2.UP
			var tail_len: float = clampf(speed * 0.035, r * 0.8, r * 2.4)

			_d.cirkel(d.pos + tail_dir * tail_len, r * 0.38, col)
			_d.cirkel(d.pos + tail_dir * (tail_len * 0.45), r * 0.75, col)
			_d.cirkel(d.pos, r * 1.0, col)
	_d.teken(get_canvas_item())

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

func _spawn_drip(forced_dir: float = 0.0) -> void:
	var dir_x: float = forced_dir if forced_dir != 0.0 else (-1.0 if randf() < 0.5 else 1.0)
	var on_left: bool = dir_x < 0.0
	var edge_x: float = edge_inset if on_left else (size.x - edge_inset)

	var usable_h: float = maxf(size.y - edge_inset * 2.0, 1.0)
	var fill_top_y: float = (size.y - edge_inset) - (usable_h * _charge_ratio)
	var spawn_y: float = clampf(
		fill_top_y + size.y * randf_range(0.02, 0.06),
		edge_inset + size.y * 0.05,
		size.y - edge_inset - size.y * 0.1
	)

	var col: Color = Color(1.0, 0.28, 0.08, 1.0) if _charge_ratio > 0.9 else Color(1.0, 0.72, 0.12, 1.0)
	var anchor := Vector2(edge_x, spawn_y)

	_drips.append({
		"anchor": anchor,
		"pos": anchor,
		"dir_x": dir_x,
		"slide": 0.0,
		"max_slide": size.y * randf_range(0.08, 0.14),
		"slide_speed": size.y * randf_range(0.18, 0.28),
		"radius": size.x * randf_range(0.08, 0.11),
		"detached": false,
		"vel": Vector2.ZERO,
		"color": col
	})

func _update_drips(delta: float) -> void:
	for i in range(_drips.size() - 1, -1, -1):
		var d: Dictionary = _drips[i]
		if not d.detached:
			d.slide += d.slide_speed * delta
			var progress: float = clampf(d.slide / d.max_slide, 0.0, 1.0)
			var bulge_x: float = d.dir_x * (size.x * (0.02 + progress * 0.03))
			d.pos = d.anchor + Vector2(bulge_x, d.slide)
			if d.slide >= d.max_slide:
				d.detached = true
				d.vel = Vector2(d.dir_x * size.x * randf_range(0.04, 0.14), size.y * 0.15)
		else:
			d.vel.y += size.y * 1.9 * delta
			d.vel.x = move_toward(d.vel.x, 0.0, size.x * 0.25 * delta)
			d.pos += d.vel * delta
			d.radius -= size.x * 0.18 * delta

		if d.radius <= size.x * 0.015:
			_drips.remove_at(i)