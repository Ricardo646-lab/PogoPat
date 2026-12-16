@tool
extends Area2D
class_name Checkpoint

# Checkpoint: kom je er langs, dan is dit vanaf nu je herstartpunt (Docs/LEVELS.md 2.11).
# level_generator.gd zet hem automatisch op veilige grond. De vlag staat eerst grijs; zodra je hem
# gehaald hebt wordt hij groen, zwaait hij levendiger en springt er een groene wolk vanaf.
#
# De oorsprong is het punt op de grond waar de paal staat (net als bij de trampoline). Er is geen
# botsing: hij mag je nooit tegenhouden. De speler zelf onthoudt de plek (character_body_2d.gd,
# zet_checkpoint). Geluid ontbreekt nog (er is nog geen passend geluidje gemaakt).

var kleuren: LevelKleuren

const TEGEL := 70.0

const PAAL := Color(0.30, 0.32, 0.36)
const PAAL_LICHT := Color(0.53, 0.56, 0.61)
const DOEK_UIT := Color("7385CD")    # nog niet gehaald: grijs
const DOEK_AAN := Color(0.22, 0.85, 0.42)          # gehaald: fel groen
const RAND := Color("3B4273")

const HOOGTE := 2.9 * TEGEL       # totale hoogte van de paal
const DOEK_BREEDTE := 62.0        # het doek: groot genoeg om van een afstandje te zien
const DOEK_HOOGTE := 42.0
const VOET_HOOGTE := 12.0

# Gehaald? De generator kan hem ook meteen "aan" zetten (niet gebruikt, maar handig bij testen)
@export var actief: bool = false:
	set(v):
		if actief == v:
			return
		actief = v
		if _doek != null:
			_doek.kleur = (kleuren.active if actief else kleuren.flag) if kleuren else (DOEK_AAN if actief else DOEK_UIT)
			_doek.queue_redraw()
		queue_redraw()

var _t := 0.0
var _doek: Doek = null


func _ready() -> void:
	z_index = -1                  # achter de speler en de spikes, voor de getekende grond
	collision_layer = 0           # zelf niets raken: alleen kijken wie er langskomt
	collision_mask = 1
	monitorable = false
	monitoring = true

	var vorm := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TEGEL * 0.9, HOOGTE)
	vorm.shape = rect
	vorm.position = Vector2(0.0, -HOOGTE * 0.5)
	add_child(vorm)

	_doek = Doek.new()
	_doek.breedte = DOEK_BREEDTE
	_doek.hoogte = DOEK_HOOGTE
	_doek.kleur = (kleuren.active if actief else kleuren.flag) if kleuren else (DOEK_AAN if actief else DOEK_UIT)
	_doek.position = Vector2(4.0, -HOOGTE + 5.0)
	add_child(_doek)

	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	_t += delta
	if _doek != null:
		# Rustig wapperen; gehaald = een stuk levendiger (dat is je nieuwe startpunt)
		var wapper := 0.20 if actief else 0.06
		_doek.rotation = sin(_t * (4.5 if actief else 2.0)) * wapper
		_doek.scale = Vector2(1.0, 1.0 + sin(_t * 3.0) * 0.06)

	if actief:
		return
	# Elke frame kijken (net als de trampoline): de speler hobbelt, dus hij komt langszij zonder
	# netjes "binnen te stappen".
	for wie in get_overlapping_bodies():
		if _probeer_activeren(wie):
			break


func _probeer_activeren(wie: Node2D) -> bool:
	var speler := wie as CharacterBody2D
	if speler == null or not speler.has_method("zet_checkpoint"):
		return false
	if "is_dead" in speler and speler.is_dead:
		return false

	actief = true
	# De speler staat met zijn voeten op de grond; zijn oorsprong ligt daar 60 px boven (feet_y)
	speler.zet_checkpoint(global_position + Vector2(0.0, -60.0))
	_vier()
	return true


func _vier() -> void:
	if not has_node("/root/Spark"):
		return
	get_node("/root/Spark").call("burst", global_position + Vector2(0.0, -HOOGTE * 0.8), {
		"amount": 24,
		"color": Color(0.45, 1.0, 0.62, 0.95),
		"color2": Color(0.85, 1.0, 0.9, 0.0),
		"speed": 160.0,
		"lifetime": 0.65,
		"size": 5.0,
		"gravity": 180.0,
		"damping": 4.0,
		"spread": PI * 2.0,
		"direction": -PI / 2.0,
	})


func _draw() -> void:
	# Voet van beton op de grond
	draw_rect(Rect2(-19.0, -VOET_HOOGTE, 38.0, VOET_HOOGTE), PAAL.darkened(0.25))
	draw_rect(Rect2(-19.0, -VOET_HOOGTE, 38.0, 4.0), PAAL_LICHT)
	draw_rect(Rect2(-19.0, -VOET_HOOGTE, 38.0, VOET_HOOGTE), RAND, false, 2.0)
	# Paal
	draw_rect(Rect2(-4.0, -HOOGTE, 8.0, HOOGTE - VOET_HOOGTE), kleuren.pole if kleuren else PAAL)
	draw_rect(Rect2(-4.0, -HOOGTE, 3.0, HOOGTE - VOET_HOOGTE), PAAL_LICHT)
	draw_rect(Rect2(-4.0, -HOOGTE, 8.0, HOOGTE - VOET_HOOGTE), RAND, false, 2.0)
	# Knop bovenop de paal
	draw_circle(Vector2(0.0, -HOOGTE - 3.0), 6.5, DOEK_AAN if actief else PAAL_LICHT)
	draw_arc(Vector2(0.0, -HOOGTE - 3.0), 6.5, 0.0, TAU, 16, RAND, 2.0)


# Het doek van de vlag: eigen laag, zodat alleen de stand hoeft te veranderen (geen hertekenen)
class Doek extends Node2D:
	var breedte: float = 44.0
	var hoogte: float = 30.0
	var kleur: Color = Color("7385CD")

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(breedte, hoogte * 0.16),
			Vector2(breedte, hoogte * 0.84),
			Vector2(0.0, hoogte),
		])
		draw_colored_polygon(pts, kleur)
		draw_circle(Vector2(breedte * 0.4, hoogte * 0.5), 7.0, Color.WHITE, true, -1, true)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color("3B4273"), 2.5, true)
