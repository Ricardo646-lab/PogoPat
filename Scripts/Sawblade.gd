@tool
extends Node2D

var kleuren: LevelKleuren

# Cirkelzaag die heen en weer over een rail rijdt. Aanraken = dood.
# Snel: rail en zaagblad worden maar 1 keer getekend. Tijdens het spel wordt alleen de positie
# verschoven en het blad gedraaid (geen queue_redraw per frame).

@export var vertical: bool = false:    # Aan = op en neer, uit = links/rechts
	set(v):
		vertical = v
		queue_redraw()
@export var distance: float = 300.0:   # Hoe ver de zaag rijdt (naar rechts of naar beneden, pixels)
	set(v):
		distance = v
		queue_redraw()
@export var speed: float = 150.0       # Rijsnelheid (pixels per seconde)
@export var radius: float = 100.0:     # Grootte van de zaag
	set(v):
		radius = v
		queue_redraw()
@export var teeth: int = 16            # Aantal tanden
@export_range(0.0, 1.0) var start_offset: float = 0.0   # waar in de heen-en-weer beweging hij begint (0,5 = andersom)

var start: Vector2
var travelled: float = 0.0
var blade: Node2D
var rail: Node2D

@onready var saw_sound: AudioStreamPlayer2D = $SawSound

const Gebakken = preload("res://Scripts/gebakken_vormen.gd")

# In het spel worden rail en blad gebakken (Scripts/gebakken_vormen.gd): 1 draw call per stuk.
# De vormen hieronder zijn dezelfde als de teken()-functies die de editor gebruikt.
static func rail_vormen(l: Vector2, pal: LevelKleuren = null) -> Array:
	var as_kleur: Color = pal.axle if pal else Color("403957")
	return [
		["lijn", Vector2.ZERO, l, pal.rail if pal else Color(0.25, 0.25, 0.25), 10.0],
		["cirkel", Vector2.ZERO, 10.0, as_kleur],
		["cirkel", l, 10.0, as_kleur],
	]

static func blad_vormen(r: float, n: int, pal: LevelKleuren = null) -> Array:
	var pts = PackedVector2Array()
	for i in range(n):
		var a = TAU * i / n
		var a_next = TAU * (i + 1) / n
		pts.append(Vector2(cos(a), sin(a)) * r * 0.78)
		pts.append(Vector2(cos(a_next - 0.08), sin(a_next - 0.08)) * r)
	var v := [
		["poly", pts, (pal.blade if pal else Color("FF5268"))],
		["polylijn", pts + PackedVector2Array([pts[0]]), (pal.rim if pal else Color("9A2450")), 3.5, true],
		["cirkel", Vector2.ZERO, r * 0.55, (pal.hub if pal else Color("FFE5D7"))],
		["cirkel", Vector2.ZERO, r * 0.18, (pal.axle if pal else Color("403957"))],
	]
	for i in range(3):
		var a = TAU * i / 3
		v.append(["cirkel", Vector2(cos(a), sin(a)) * r * 0.35, r * 0.06, Color(0.3, 0.3, 0.3)])
	return v

class Rail extends Node2D:
	var kleuren: LevelKleuren
	var lengte: Vector2
	func _draw() -> void:
		teken(self, lengte, kleuren)
	static func teken(ci: CanvasItem, l: Vector2, pal: LevelKleuren = null) -> void:
		ci.draw_line(Vector2.ZERO, l, pal.rail if pal else Color(0.25, 0.25, 0.25), 10.0)
		ci.draw_circle(Vector2.ZERO, 10.0, (pal.axle if pal else Color("403957")))
		ci.draw_circle(l, 10.0, (pal.axle if pal else Color("403957")))

class Blad extends Node2D:
	var kleuren: LevelKleuren
	var radius: float
	var teeth: int
	func _draw() -> void:
		teken(self, radius, teeth, kleuren)
	static func teken(ci: CanvasItem, r: float, n: int, pal: LevelKleuren = null) -> void:
		var pts = PackedVector2Array()
		for i in range(n):
			var a = TAU * i / n
			var a_next = TAU * (i + 1) / n
			pts.append(Vector2(cos(a), sin(a)) * r * 0.78)
			pts.append(Vector2(cos(a_next - 0.08), sin(a_next - 0.08)) * r)
		ci.draw_colored_polygon(pts, (pal.blade if pal else Color("FF5268")))
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), (pal.rim if pal else Color("9A2450")), 3.5, true)
		ci.draw_circle(Vector2.ZERO, r * 0.55, (pal.hub if pal else Color("FFE5D7")), true, -1, true)
		ci.draw_circle(Vector2.ZERO, r * 0.18, (pal.axle if pal else Color("403957")))
		for i in range(3):
			var a = TAU * i / 3
			ci.draw_circle(Vector2(cos(a), sin(a)) * r * 0.35, r * 0.06, Color(0.3, 0.3, 0.3))

func _ready() -> void:
	start = position
	travelled = start_offset * 2.0 * distance
	if Engine.is_editor_hint():
		queue_redraw()
		return

	rail = Gebakken.new()                # eerst toevoegen = onder het zaagblad getekend
	rail.vormen = rail_vormen(_axis() * distance, kleuren)
	add_child(rail)
	rail.bak()

	blade = Gebakken.new()
	blade.vormen = blad_vormen(radius, teeth, kleuren)
	add_child(blade)
	blade.bak()

	# Hitbox iets kleiner dan de tekening, dan voelt het eerlijk
	var area := Area2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	shape.shape.radius = radius * 0.85
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)

	# Controleer of het geluid speelt
	if saw_sound and not saw_sound.playing:
		saw_sound.play()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	travelled += speed * delta
	position = start + _axis() * pingpong(travelled, distance)
	rail.position = start - position     # rail blijft op zijn plek (alleen verschuiven, niet hertekenen)
	blade.rotation += 12.0 * delta

# Pas de pitch aan én voeg een mini-golfje toe om de loop te maskeren
	if saw_sound:
		var base_pitch = remap(speed, 50.0, 300.0, 0.8, 1.4)
		# Dit zorgt voor een subtiele schommeling in de toonhoogte (breekt de loop)
		var loop_masker = sin(Time.get_ticks_msec() * 0.008) * 0.03
		saw_sound.pitch_scale = base_pitch + loop_masker

# Alleen in de editor: voorbeeld van rail + blad
func _draw() -> void:
	if Engine.is_editor_hint():
		Rail.teken(self, _axis() * distance)
		Blad.teken(self, radius, teeth)

func _on_body_entered(body: Node2D) -> void:
	if body.has_method("die"):
		body.die()

func _axis() -> Vector2:
	return Vector2.DOWN if vertical else Vector2.RIGHT
