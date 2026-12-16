extends Area2D

# Fysieke ster in een level (geplaatst door level_generator.gd). Raakt de speler hem, dan
# verdwijnt hij hier en vliegt hij in de HUD naar het eerste lege sterren-vakje (stars_ui.gd).
# Na een death komt hij terug (reset()).

const StarsUI = preload("res://Scripts/stars_ui.gd")

const GROOTTE := 84.0          # breedte/hoogte van de ster in het level (px, 1 tile = 70)
const GROOTTE_GEHEIM := 96.0   # de geheime blauwe ster is iets groter: hij hangt hoog, dus goed te zien
const RADIUS := 48.0           # ruimer raakvlak (was 34.0)
const MAGNET_RADIUS := 165.0   # afstand waarop de ster naar de speler toe begint te vliegen
# De geheime ster hangt hoog, waar je alleen met de trampoline komt. Daar mag je hem iets
# makkelijker pakken: je stuitert omhoog en stuurt in de lucht een beetje bij, dus je komt er niet
# altijd precies onderdoor. (Vanaf de richel is hij met een volle sprong nog steeds niet te pakken.)
const MAGNET_RADIUS_GEHEIM := 190.0
const MAGNET_MIN_SPEED := 340.0
const MAGNET_MAX_SPEED := 980.0

signal collected(pickup: Area2D)

# Geheime ster (blauw): hangt hoog in de lucht en is alleen met de trampoline te pakken
# (level_generator.gd zet dit aan en hangt hem op de plek waar de trampoline je brengt).
var geheim: bool = false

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
	if geheim:
		queue_redraw()   # het flonkertje van de geheime ster beweegt mee

	var player := _find_player()
	if player and not player.is_dead and not player.level_finished and player.has_started:
		# Richt op het visuele midden van de speler (boven de voet van de pogostick)
		var target_global := player.global_position + Vector2(0.0, -65.0)
		var dist := global_position.distance_to(target_global)

		var bereik: float = MAGNET_RADIUS_GEHEIM if geheim else MAGNET_RADIUS
		if GameManager.current_level == 1:
			bereik = 270.0 if player.is_big_jump else 125.0
			_attract_speed = MAGNET_MAX_SPEED
		if dist <= bereik:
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
	if geheim:
		StarsUI.draw_star(self, Vector2.ZERO, GROOTTE_GEHEIM, Color.WHITE, StarsUI.blauwe_ster())
		_teken_glans()
	else:
		StarsUI.draw_star(self, Vector2.ZERO, GROOTTE)


# Klein flonkertje dat om de paar seconden over de geheime ster glijdt: hij hangt hoog, dus zo
# valt hij op tussen alle bouwzooi.
func _teken_glans() -> void:
	if GameManager.current_level <= 20:
		# Afwisselende lichtpuntjes met gebogen zijden en een korte zachte gloed.
		var plaatsen: Array[Vector2] = [Vector2(-28,-20),Vector2(36,8),Vector2(-12,33),Vector2(14,-36)]
		for i in plaatsen.size():
			var tijd: float = fposmod(_t + i * 0.53,2.12) / 1.08
			if tijd >= 1.0:
				continue
			var fel: float = sin(tijd*PI)
			var p: Vector2 = plaatsen[i] - Vector2(0,12*tijd)
			var r: float = (24.0 if i%2 == 0 else 17.0)*fel
			if r < 0.6:
				continue
			for j in 3:
				draw_circle(p,r*(0.6+j*0.38),Color(0.65,0.96,1.0,0.18*fel),true,-1,true)
			var punten: PackedVector2Array = PackedVector2Array()
			for k in 32:
				var a: float = TAU*k/32.0
				var v: Vector2 = Vector2(cos(a),sin(a))
				punten.append(p+(v*v*v*Vector2(0.78,1.14)*r).rotated(-0.44+0.65*tijd))
			draw_colored_polygon(punten,Color(1,1,1,fel))
			draw_circle(p+Vector2(13,-11),3*fel,Color.WHITE,true,-1,true)
		return
	var fase := fmod(_t, 2.6)
	if fase > 0.8:
		return
	var groei := sin(fase / 0.8 * PI)          # 0 -> 1 -> 0
	var maat := 26.0 + 34.0 * groei
	var kleur := Color(1.0, 1.0, 1.0, 0.9 * groei)
	var midden := Vector2(9.0, -13.0)
	draw_line(midden - Vector2(maat, 0.0), midden + Vector2(maat, 0.0), kleur, 3.0, true)
	draw_line(midden - Vector2(0.0, maat), midden + Vector2(0.0, maat), kleur, 3.0, true)
	draw_circle(midden, 3.0 + 3.0 * groei, kleur)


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