extends Area2D

# Fysieke ster in een level (geplaatst door level_generator.gd). Raakt de speler hem, dan
# verdwijnt hij hier en vliegt hij in de HUD naar het eerste lege sterren-vakje (stars_ui.gd).
# Na een death komt hij terug (reset()).

const StarsUI = preload("res://Scripts/stars_ui.gd")

const GROOTTE := 84.0          # breedte/hoogte van de ster in het level (px, 1 tile = 70)
const RADIUS := 48.0           # ruimer raakvlak (was 34.0)
const MAGNET_RADIUS := 165.0   # afstand waarop de ster naar de speler toe begint te vliegen
const MAGNET_MIN_SPEED := 340.0
const MAGNET_MAX_SPEED := 980.0

signal collected(pickup: Area2D)

var _start_pos := Vector2.ZERO
var _t := 0.0
var _player: Node2D = null
var _is_attracted := false
var _attract_speed := MAGNET_MIN_SPEED


func _ready() -> void:
	_start_pos = position
	_t = randf() * TAU
	z_index = 2
	monitorable = false

	var vorm := CollisionShape2D.new()
	var cirkel := CircleShape2D.new()
	cirkel.radius = RADIUS
	vorm.shape = cirkel
	add_child(vorm)

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _find_player() -> Node2D:
	if is_instance_valid(_player):
		return _player
	if get_tree() and get_tree().current_scene:
		_player = get_tree().current_scene.find_child("Player", true, false)
	return _player


func _process(delta: float) -> void:
	if not visible:
		return

	_t += delta
	rotation = sin(_t * 2.0) * 0.15

	var player := _find_player()
	if player and not player.is_dead and not player.level_finished and player.has_started:
		# Richt op het visuele midden van de speler (boven de voet van de pogostick)
		var target_global := player.global_position + Vector2(0.0, -65.0)
		var dist := global_position.distance_to(target_global)

		if dist <= MAGNET_RADIUS:
			_is_attracted = true

		if _is_attracted:
			_attract_speed = move_toward(_attract_speed, MAGNET_MAX_SPEED, 1600.0 * delta)
			var parent_2d := get_parent() as Node2D
			var target_local: Vector2 = parent_2d.to_local(target_global) if parent_2d else target_global
			position = position.move_toward(target_local, _attract_speed * delta)
			var pulse := 1.0 + sin(_t * 18.0) * 0.08
			scale = Vector2(pulse, pulse)

			if dist <= RADIUS * 0.85:
				_collect()
			return

	# Normaal rustig op en neer zweven zolang de speler nog niet dichtbij is
	position.x = _start_pos.x
	position.y = _start_pos.y + sin(_t * 3.0) * 6.0
	scale = Vector2.ONE


func _draw() -> void:
	StarsUI.draw_star(self, Vector2.ZERO, GROOTTE)


func _on_body_entered(body: Node2D) -> void:
	if not visible or not (body is CharacterBody2D) or body.is_dead:
		return
	_collect()


func _on_area_entered(area: Area2D) -> void:
	if not visible or area.name != "BodyHitbox":
		return
	var body := area.get_parent()
	if body is CharacterBody2D and not body.is_dead:
		_collect()


func _collect() -> void:
	if not visible:
		return
	hide()
	set_deferred("monitoring", false)
	AudioManager.play_star()
	collected.emit(self)


func reset() -> void:
	_is_attracted = false
	_attract_speed = MAGNET_MIN_SPEED
	position = _start_pos
	scale = Vector2.ONE
	show()
	set_deferred("monitoring", true)