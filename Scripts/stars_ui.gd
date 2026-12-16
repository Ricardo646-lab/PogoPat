@tool
extends Control

# De sterren in de HUD: 3 gele vakjes voor de sterren langs de route, en daar rechts van 1 blauw
# vakje voor de geheime ster (je komt er met de trampoline, zie Scripts/trampoline.gd). Ze beginnen
# leeg; een opgepakte ster (star_pickup.gd) vliegt naar het eerste lege vakje en vult het bij
# aankomst. Na een death worden de gele sterren weer leeg; de blauwe blijft staan zodra hij
# gevonden is, want hij is dan al opgeslagen (GameManager.save_level_secret()).

const STER_TEX := preload("res://Sprites/UI/star-01-classic.svg")   # dezelfde ster als in de level-popup
const VOL := Color.WHITE
const LEEG := Color(0.3, 0.3, 0.3, 0.6)   # leeg vakje: donkere, doorzichtige ster
const VAKJE := 46.0                       # grootte van een ster in een vakje (px)
const VAKJE_GEHEIM := 40.0                # het blauwe vakje is iets kleiner
const VLIEGTIJD := 0.6

# De blauwe ster is dezelfde afbeelding, maar de geel/oranje kleuren zijn in code vervangen door
# blauwtinten (zo is er geen tweede plaatje nodig). Hoe lichter de oorspronkelijke kleur, hoe
# lichter het blauw.
const BLAUW_DONKER := Color(0.10, 0.30, 0.78)
const BLAUW_LICHT := Color(0.60, 0.92, 1.0)
const GEHEIM_LEEG := Color(0.35, 0.50, 0.70, 0.55)

@export var current_stars: int = 0   # gevulde gele vakjes

var _gereserveerd := 0   # opgepakt, inclusief sterren die nog onderweg zijn
var _geheim := false     # de blauwe ster is in deze level gevonden
var _vliegers: Array[Node2D] = []
var _geheim_vlieger: Node2D = null

static var _blauwe_ster: Texture2D = null


func _ready() -> void:
	# Al eerder gevonden in deze level? Dan staat het blauwe vakje meteen vol.
	if not Engine.is_editor_hint() and GameManager.has_secret(GameManager.current_level):
		_geheim = true
	queue_redraw()


func _draw() -> void:
	for i in range(3):
		draw_star(self, slot_position(i), VAKJE, VOL if i < current_stars else LEEG)
	if Engine.is_editor_hint() or GameManager.current_level != 1:
		draw_star(self, geheim_positie(), VAKJE_GEHEIM, Color.WHITE if _geheim else GEHEIM_LEEG, blauwe_ster())


# Midden van vakje i (0, 1, 2), in de coordinaten van deze Control
func slot_position(i: int) -> Vector2:
	return Vector2(25 + i * 50, 40)


# Het blauwe vakje staat rechts van de drie gele
func geheim_positie() -> Vector2:
	return Vector2(25 + 3 * 50 + 6, 42)


# Dezelfde ster-afbeelding met blauwe kleuren. Wordt 1 keer gemaakt en daarna hergebruikt.
static func blauwe_ster() -> Texture2D:
	if _blauwe_ster == null:
		_blauwe_ster = _maak_blauw(STER_TEX)
	return _blauwe_ster


static func _maak_blauw(bron: Texture2D) -> Texture2D:
	var img: Image = bron.get_image()
	if img == null:
		return bron
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(96, 96, Image.INTERPOLATE_LANCZOS)   # klein houden: dit is een HUD-sterretje
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var licht := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var blauw := BLAUW_DONKER.lerp(BLAUW_LICHT, clampf((licht - 0.45) / 0.5, 0.0, 1.0))
			img.set_pixel(x, y, Color(blauw.r, blauw.g, blauw.b, c.a))
	return ImageTexture.create_from_image(img)


# Tekent de ster-afbeelding met het midden op center, grootte px breed en hoog
static func draw_star(ci: CanvasItem, center: Vector2, grootte: float, color: Color = Color.WHITE, tex: Texture2D = null) -> void:
	var plaatje: Texture2D = tex if tex != null else STER_TEX
	ci.draw_texture_rect(plaatje, Rect2(center - Vector2(grootte, grootte) / 2.0, Vector2(grootte, grootte)), false, color)


# Aantal opgepakte sterren deze poging (ook als ze nog onderweg zijn naar hun vakje)
func get_collected() -> int:
	return _gereserveerd


# Is de geheime (blauwe) ster in deze level gevonden?
func get_geheim() -> bool:
	return _geheim


# Laat een ster vanaf screen_pos (schermcoordinaten) naar het eerste lege vakje vliegen.
# start_scale: hoe groot de ster in het level op het scherm was, t.o.v. een vakje.
func fly_in(screen_pos: Vector2, start_scale: float = 1.0) -> void:
	if _gereserveerd >= 3:
		return
	var slot := _gereserveerd
	_gereserveerd += 1

	var ster := Node2D.new()
	ster.process_mode = Node.PROCESS_MODE_ALWAYS   # blijft vliegen als de level-popup pauzeert
	ster.z_index = 1
	ster.draw.connect(func(): draw_star(ster, Vector2.ZERO, VAKJE))
	add_child(ster)
	ster.position = get_global_transform_with_canvas().affine_inverse() * screen_pos
	ster.scale = Vector2.ONE * start_scale
	_vliegers.append(ster)

	var doel := slot_position(slot)
	var tween := ster.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ster, "position", doel, VLIEGTIJD).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(ster, "rotation", TAU, VLIEGTIJD).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ster, "scale", Vector2.ONE * 1.4, VLIEGTIJD * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(ster, "scale", Vector2.ONE, 0.15)
	tween.chain().tween_callback(func():
		_vliegers.erase(ster)
		ster.queue_free()
		current_stars = maxi(current_stars, slot + 1)
		queue_redraw()
	)


# De geheime (blauwe) ster vliegt naar zijn eigen vakje, rechts van de gele.
func fly_in_geheim(screen_pos: Vector2, start_scale: float = 1.0) -> void:
	_geheim = true
	queue_redraw()

	if _geheim_vlieger != null and is_instance_valid(_geheim_vlieger):
		_geheim_vlieger.queue_free()

	var ster := Node2D.new()
	ster.process_mode = Node.PROCESS_MODE_ALWAYS
	ster.z_index = 1
	var plaatje := blauwe_ster()
	ster.draw.connect(func(): draw_star(ster, Vector2.ZERO, VAKJE_GEHEIM, Color.WHITE, plaatje))
	add_child(ster)
	ster.position = get_global_transform_with_canvas().affine_inverse() * screen_pos
	ster.scale = Vector2.ONE * start_scale
	_geheim_vlieger = ster

	var tween := ster.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ster, "position", geheim_positie(), VLIEGTIJD).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(ster, "rotation", TAU, VLIEGTIJD).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ster, "scale", Vector2.ONE * 1.4, VLIEGTIJD * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(ster, "scale", Vector2.ONE, 0.15)
	tween.chain().tween_callback(func():
		_geheim_vlieger = null
		ster.queue_free()
		queue_redraw()
	)


# Na een death bij een checkpoint: de sterren die je al voorbij was blijven staan (die kun je niet
# meer ophalen), de rest is weer leeg. level_generator.gd geeft hier het aantal door.
func zet_aantal(aantal: int) -> void:
	for ster in _vliegers:
		if is_instance_valid(ster):
			ster.queue_free()
	_vliegers.clear()
	_gereserveerd = clampi(aantal, 0, 3)
	current_stars = _gereserveerd
	queue_redraw()


# Na een death: de gele vakjes weer leeg, de blauwe blijft (die is al opgeslagen)
func reset() -> void:
	for ster in _vliegers:
		if is_instance_valid(ster):
			ster.queue_free()
	_vliegers.clear()
	_gereserveerd = 0
	current_stars = 0
	queue_redraw()
