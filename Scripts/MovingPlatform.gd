@tool
extends AnimatableBody2D

var kleuren: LevelKleuren

# Platform dat heen en weer rijdt (of als lift op en neer). Position = linkerbovenhoek.
# Snel: platform en rail worden 1 keer getekend; tijdens het spel verschuift alleen de positie.

@export var vertical: bool = false:    # Aan = lift (omhoog en terug), uit = naar rechts en terug
	set(v):
		vertical = v
		queue_redraw()
@export var distance: float = 280.0:   # Hoe ver het platform rijdt (pixels)
	set(v):
		distance = v
		queue_redraw()
@export var speed: float = 120.0       # Pixels per seconde
@export var width: float = 210.0:      # Breedte van het platform
	set(v):
		width = v
		queue_redraw()

const THICKNESS = 32.0

var start: Vector2
@export_range(0.0, 1.0) var start_offset: float = 0.0   # waar in de heen-en-weer beweging hij begint (0,5 = andersom)
var travelled: float = 0.0
var rail: Node2D

@onready var moving_platform_sound: AudioStreamPlayer2D = $MovingPlatformSound

class Rail extends Node2D:
	var lengte: Vector2
	func _draw() -> void:
		draw_line(Vector2.ZERO, lengte, Color(0.25, 0.25, 0.25, 0.6), 8.0)

func _ready() -> void:
	start = position
	travelled = start_offset * 2.0 * distance
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(width, THICKNESS)
	shape.position = Vector2(width / 2, THICKNESS / 2)
	shape.one_way_collision = true       # NIEUW: speler kan van onderaf er doorheen springen
	add_child(shape)
	queue_redraw()
	if Engine.is_editor_hint():
		return
	rail = Rail.new()
	rail.lengte = _axis() * distance
	rail.show_behind_parent = true       # achter het platform
	add_child(rail)
	_zet_rail()

	if moving_platform_sound and not moving_platform_sound.playing:
		moving_platform_sound.play()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	travelled += speed * delta
	position = start + _axis() * pingpong(travelled, distance)
	_zet_rail()

	# Subtiele pitch-modulatie om het eentonige loop-effect te breken
	if moving_platform_sound:
		var base_pitch = remap(speed, 60.0, 200.0, 0.9, 1.2)
		var loop_masker = sin(Time.get_ticks_msec() * 0.005) * 0.02
		moving_platform_sound.pitch_scale = base_pitch + loop_masker

func _draw() -> void:
	# Rail: in het spel een los onderdeel (zie _ready), hier alleen als voorbeeld in de editor
	if Engine.is_editor_hint():
		var mid = Vector2(width / 2, THICKNESS / 2)
		draw_line(mid, mid + _axis() * distance, Color(0.25, 0.25, 0.25, 0.6), 8.0)

	var stijl: StyleBoxFlat = StyleBoxFlat.new()
	stijl.set_corner_radius_all(13)
	stijl.bg_color = (kleuren.frame if kleuren else Color("334273"))
	draw_style_box(stijl, Rect2(0, 0, width, THICKNESS))
	stijl = stijl.duplicate()
	stijl.bg_color = (kleuren.platform if kleuren else Color("44E9CF"))
	draw_style_box(stijl, Rect2(4, 3, width - 8, THICKNESS - 10))
	draw_line(Vector2(15, 6), Vector2(width - 15, 6), Color.WHITE, 4, true)
	for i in [-1, 0, 1]:
		draw_circle(Vector2(width / 2 + i * 18, 16), 4, Color("277F96"), true, -1, true)

# Rail blijft op zijn plek: alleen verschuiven, niet hertekenen
func _zet_rail() -> void:
	rail.position = start - position + Vector2(width / 2, THICKNESS / 2)

func _axis() -> Vector2:
	return Vector2.UP if vertical else Vector2.RIGHT
