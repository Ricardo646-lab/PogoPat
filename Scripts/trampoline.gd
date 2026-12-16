@tool
extends StaticBody2D

var kleuren: LevelKleuren

# Trampoline: je landt op de mat en hij schiet je recht omhoog. level_generator.gd zet hem op
# een richel naast de route en geeft door hoe hoog de sprong moet komen (precies tot de geheime
# blauwe ster). De sprong zelf zit in character_body_2d.gd (spring()).
#
# De oorsprong is de linkerbovenhoek van de mat: de bovenkant van de mat ligt op y = 0, precies
# op de grond waarop hij staat.

const TEGEL := 70.0
const BREEDTE := 3 * TEGEL        # 210 px, net als een lift of platform
const MAT_HOOGTE := 26.0          # dikte van de mat (dit is ook het botsvlak)
const RAND = Color("e6cd55ff")
const MAT = Color("FF952C")
const BASIS = Color("F47724")

@export var breedte: float = BREEDTE:
	set(v):
		breedte = maxf(v, TEGEL)
		_teken_opnieuw()
@export var hoogte_px: float = 910.0:
	# Hoe hoog de voeten komen (px boven de mat). De generator rekent dit uit, zodat de sprong
	# precies bij de geheime ster uitkomt.
	set(v):
		hoogte_px = maxf(v, TEGEL)
@export var mat_kleur: Color = MAT:
	set(v):
		mat_kleur = v
		_teken_opnieuw()
@export var frame_kleur: Color = BASIS:
	set(v):
		frame_kleur = v
		_teken_opnieuw()

var _veer: float = 0.0        # 1 = helemaal ingedrukt, loopt vanzelf terug naar 0
var _wacht: float = 0.0       # korte rem: niet twee keer in hetzelfde frame afgaan
var _t: float = 0.0           # tijd voor de eigen rustige beweging (ademen)
var _sensor: Area2D = null    # kijkt wie er op de mat staat (zie _physics_process)

@onready var boing: AudioStreamPlayer2D = get_node_or_null("Boing") as AudioStreamPlayer2D


func _ready() -> void:
	# Botsvlak: de bovenkant van de mat ligt op y = 0
	var vorm := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(breedte, MAT_HOOGTE)
	vorm.shape = rect
	vorm.position = Vector2(breedte / 2.0, MAT_HOOGTE / 2.0)
	add_child(vorm)

	# Sensor boven de mat: hiermee voelen we dat de speler erop komt
	_sensor = Area2D.new()
	_sensor.name = "Sensor"
	_sensor.collision_layer = 0        # zelf niets raken: alleen kijken wie erop komt
	_sensor.collision_mask = 1
	_sensor.monitorable = false
	_sensor.monitoring = true
	var sensor_vorm := CollisionShape2D.new()
	var sensor_rect := RectangleShape2D.new()
	# Iets smaller dan de mat: wie op de rand ernaast staat (de landingsstrook) springt niet mee
	sensor_rect.size = Vector2(breedte - 24.0, 40.0)
	sensor_vorm.shape = sensor_rect
	sensor_vorm.position = Vector2(breedte / 2.0, -14.0)   # van 34 px boven tot 6 px onder de mat
	_sensor.add_child(sensor_vorm)
	add_child(_sensor)

	queue_redraw()


# Door level_generator.gd aangeroepen als de mat op de richel staat
func zet_kleuren(mat: Color, frame: Color) -> void:
	mat_kleur = mat
	frame_kleur = frame
	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _wacht > 0.0:
		_wacht -= delta
	_veer = move_toward(_veer, 0.0, delta * 3.4)

	# Eigen beweging: een grote stuiter en een kleine nastuiter. Zo zie je
	# meteen dat dit een trampoline is ("spring erop!"). Inveren na een sprong komt erbij.
	_t += delta
	queue_redraw()

	# Wie staat er op de mat? Elke frame kijken (niet alleen bij het instappen): de speler hobbelt
	# met de pogo, dus hij komt vaak al springend binnen en raakt de sensor niet "vers".
	if _wacht <= 0.0 and _sensor != null:
		for wie in _sensor.get_overlapping_bodies():
			if _probeer_spring(wie):
				break


func _probeer_spring(wie: Node2D) -> bool:
	var speler := wie as CharacterBody2D
	if speler == null or not speler.has_method("spring"):
		return false
	if "is_dead" in speler and speler.is_dead:
		return false
	if kleuren and (speler.velocity.y < 0.0 or speler.is_launched or not speler.has_started):
		return false
	if "is_springing" in speler and speler.is_springing:
		return false
	_wacht = 0.25
	_veer = 1.0
	speler.spring(hoogte_px)
	if boing and boing.stream != null:
		boing.pitch_scale = randf_range(0.94, 1.08)   # elke sprong net anders
		boing.play()
	elif has_node("/root/AudioManager"):
		var am := get_node("/root/AudioManager")
		am.trampoline_sound.pitch_scale = randf_range(0.94, 1.08)
		am.play_trampoline()
	return true


func _teken_opnieuw() -> void:
	queue_redraw()

func _plaat(y: float, tint: Color) -> void:
	var a: Vector2 = Vector2(9, y)
	var b: Vector2 = Vector2(breedte - 9, y)
	for i in 2:
		var dik: float = 18.0 if i == 0 else 13.0
		var kleur: Color = (kleuren.pad_edge if kleuren else RAND) if i == 0 else tint
		draw_line(a, b, kleur, dik, true)
		for eind in [a, b]:
			draw_circle(eind, dik / 2.0, kleur, true, -1, true)
	draw_line(a + Vector2(1,-4), b + Vector2(-1,-4), Color("FFE7A3"), 3, true)

func _ruststand() -> float:
	if not kleuren:
		return sin(_t * 4.0) * 3.0
	# Twee boogjes per cyclus; de plaat blijft even hangen op het hoogste punt.
	var fase: float = fposmod(_t, 1.18)
	if fase < 0.72:
		return 8.0 - 20.0 * sin(PI * fase / 0.72)
	return 8.0 - 10.0 * sin(PI * (fase - 0.72) / 0.46)

func _draw() -> void:
	# De voet blijft staan terwijl de bovenplaat inveert en even doorschiet.
	var rust: float = _ruststand() * (1.0 - _veer if kleuren else 1.0)
	var y: float = 8.0 + rust + 17.0 * _veer * cos((1.0 - _veer) * TAU)
	var winding: float = 0.18 + (y - 8.0) * 0.002 if kleuren else 0.18
	var lijn: PackedVector2Array = PackedVector2Array()
	for i in 73:
		var f: float = i / 72.0
		var fase: float = f * TAU * 2.5
		lijn.append(Vector2(breedte * (0.5 + winding * sin(fase)), lerpf(y, 62, f) + 1.5 * cos(fase)))
	draw_polyline(lijn, (kleuren.coil_edge if kleuren else Color("234468")), 11, true)
	draw_polyline(lijn, (kleuren.coil if kleuren else Color("65C7EB")), 5, true)
	_plaat(61, frame_kleur)
	_plaat(y, mat_kleur)
