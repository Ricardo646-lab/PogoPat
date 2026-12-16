extends Node2D

# Bouwt level GameManager.current_level uit Scripts/level_data.gd (gemaakt uit Docs/LEVELS.md).
# Elke bouwsteen staat precies beschreven in Docs/LEVELS.md, hoofdstuk 2.
#
# Coordinaten: kolom x (naar rechts), rij (naar beneden). f = de rij van de bovenste grondtegel
# waar je op staat ("vloer"). Omhoog = kleinere rij.

# Routes: Docs/LEVELS.md -> Docs/export_levels.py -> Scripts/level_data.gd.
var eigen_aantal: int = 0
var feedback: SprongFeedback
var hulp: VlagHulp
var tip: Label
var tip_tijd: float = 0.0
var kleuren: LevelKleuren
const LevelData = preload("res://Scripts/level_data.gd")

const TILE = 70
const HALF_TILE = 35          # halve tile, als heel getal
const SOURCE = 1
const TOP_TILES = [Vector2i(4, 0), Vector2i(5, 0)]
const FILL_TILES = [Vector2i(8, 0), Vector2i(9, 0), Vector2i(8, 1), Vector2i(9, 1)]
# Tegel met de spike-botsing (driehoek-botsvlak + "is_trap"). Staat alleen in de onzichtbare
# SpikeCollision-laag: wat je ziet is getekend (Scripts/spikes.gd), niet deze tegel.
const SPIKE_UP = Vector2i(18, 7)
const ARROW_RIGHT = Vector2i(26, 8)
const ARROW_LEFT = Vector2i(26, 12)
const FINISH_STREEP = [Vector2i(14, 8), Vector2i(15, 8)]   # geel-zwarte streep: hier telt de finish

const SAW = preload("res://Scenes/Obstacles/Sawblade.tscn")
const BALL = preload("res://Scenes/Obstacles/WreckingBall.tscn")
const PLATFORM = preload("res://Scenes/Obstacles/MovingPlatform.tscn")
const TRAMPOLINE = preload("res://Scenes/Obstacles/Trampoline.tscn")
const Achtergrond = preload("res://Scripts/construction_background.gd")
const TouchControls = preload("res://Scripts/touch_controls.gd")
const StarPickup = preload("res://Scripts/star_pickup.gd")
const Palettes = preload("res://Scripts/palettes.gd")

const STER_PLEKKEN = [0.25, 0.5, 0.75]   # sterren op ~1/4, 1/2 en 3/4 van de weg start -> finish
const STER_HOOGTE = 100                  # midden van de ster boven de vloer (px): je raakt hem al lopend
const STER_AFSTAND = 4                   # min. kolommen tussen sterren en van start/finish

const SAW_SPEED = {"normaal": 150.0, "snel": 320.0, "razend": 400.0}
const VSAW_SPEED = {"normaal": 150.0, "snel": 250.0}
const SAW_RADIUS = {"klein": 70.0, "normaal": 100.0, "groot": 130.0}
const BALL_SWING = {"normaal": 1.6, "snel": 2.2}
const PLATFORM_SPEED = {"normaal": 170.0, "snel": 230.0}
const PLATFORM_TILES = 3
const WALL_W = 18          # breedte muren aan begin/eind (net buiten beeld)

# Trampoline met de geheime blauwe ster (Docs/LEVELS.md 2.9). TRAMPING(h): h = rijen tussen de
# mat en de ster. De richel ligt RICHEL_HOOGTE rijen boven de route, dus je loopt er gewoon langs.
# De bouwsteen is expres breed: na een sprong kun je een paar kolommen opzij sturen, dus er moet
# links en rechts genoeg veilige route zijn om op te landen (anders val je in een kuil van de buur).
const TRAMPING_BREEDTE = 14     # breedte van de hele bouwsteen (vlakke route)
const RICHEL_W = 5              # de richel: 3 trampoline + 2 tegels om op te landen
const RICHEL_KOLOM = 4          # de richel begint hier, dus 4 kolommen veilige route ervoor
const RICHEL_HOOGTE = 4         # rijen boven de route: hoog genoeg om eronder door te hossen
								# (de speler-botsing is ~3 rijen hoog), laag genoeg om erop te springen
const TRAMPOLINE_TILES = 3      # breedte van de mat in tegels
const GEHEIM_MIN = 12           # rijen: lager zou je de ster met een volle sprong al pakken
const GEHEIM_MAX = 16           # rijen: hoger duurt de sprong te lang
const STER_MARGE = 35           # px die de voeten boven het midden van de ster uitkomen. Klein houden:
								# de ster heeft een magneet, maar hoe hoger je langs hem heen gaat, hoe
								# minder ruimte je hebt om in de lucht bij te sturen.
# De geheime ster hangt een stukje RECHTS van het midden van de mat: in de lucht stuur je bij
# (iedereen houdt een richting vast), dus daar kom je langs. Precies boven de mat zou je er met
# bijsturen net naast schieten; zonder bijsturen pak je hem juist wel (de magneet is ruim genoeg).
const STER_OFFSET = 1.25        # kolommen rechts van het midden van de mat
# TRAMPING-DAK(h): hetzelfde, maar de ster staat op het dak van een gebouw naast de trampoline.
const DAK_BREEDTE = 14          # breedte van de hele bouwsteen (vlakke route)
const DAK_KOLOM = 7             # kolom waar het gebouw begint: direct naast de mat (die ligt op 4..6)
const DAK_W = 6                 # breedte van het gebouw = breedte van het dak (kolom 7..12)
const DAK_VRIJ = 6              # het gebouw begint zoveel rijen boven de route: eronder loop je door
const DAK_MARGE = 3 * TILE      # px die de voeten boven het dak uitkomen: je stuitert tegen de
								# zijkant en komt er met je hele lijf boven; DAK_MARGE rijen om bij te sturen
# Checkpoints (Docs/LEVELS.md 2.11): de generator zet ze zelf neer, net als de sterren. Eentje op de
# helft van de route en, als er na dat punt nog een link stuk komt, eentje pal daarvoor. Nooit meer
# dan 2, zodat korte levels kort blijven. Ga je dood, dan kom je bij je laatste checkpoint terug.
const CHECKPOINT = preload("res://Scenes/Obstacles/Checkpoint.tscn")
const CP_MIN_VAN_START = 4         # kolommen: niet meteen naast de start
const CP_MIN_VOOR_FINISH = 6       # kolommen: nooit in het finishgebied zelf
const CP_AFSTAND = 6               # min. kolommen tussen twee checkpoints
const CP_MARGE = 2                 # min. kolommen tussen een checkpoint en een ster
const CP_VOOR_GEVAAR = 3           # zoveel kolommen voor een link stuk
# Blokken waar je dood kunt gaan of waar je precies moet timen: daar zetten we graag een checkpoint
# voor neer (het hele blok, dus de kuil zelf telt ook mee).
const CP_RISICO = ["ZAAG", "VZAAG", "KOGEL", "KOGEL-KUIL", "KUIL", "KUIL-OP", "TOREN", "SCHACHT",
		"PILAREN", "TREDEPILAREN", "DAL", "LIFT-AF", "LIFT-OVER", "TRAMPING", "TRAMPING-DAK"]

const MARGE = 12           # muur: zoveel rijen boven het hoogste punt
const MARGE_ONDER = 22     # grond: zoveel rijen onder het laagste punt in beeld (portret kijkt ~20 rijen omlaag)
const ZICHT = 17           # zoveel kolommen ziet de camera links en rechts van de speler

@onready var tilemap: TileMapLayer = $TileMapLayer
@onready var player = $Player
@onready var camera = $Camera2D
@onready var flag = $FinishFlag

## X = level, Y = kolom, Z = rij. Druk tijdens testen op C voor de waarden.
@export var checkpoint_spots: Array[Vector3i] = []
var eigen_vlaggen: Array[Vector2i] = []
var level = 1
var decor: TileMapLayer   # pijlborden in torens (geen botsing)
var vulling: TileMapLayer # binnenste grondtiles: de speler kan ze nooit raken, dus geen botsing (sneller laden)
var spike_laag: TileMapLayer  # onzichtbaar: alleen de botsing + "is_trap" van de spikes
var spike_teken: Spikes       # de getekende spikes (Scripts/spikes.gd)
var solids = {}           # Vector2i -> true   (losse grond: richels, vloeren, muren)
var surface = {}          # kolom -> rij van de bovenste grondtegel (grond loopt door naar beneden)
var diepte = {}           # kolom -> rij waar de grond ophoudt (wat eronder zit is nooit in beeld)
var walls = []            # kolommen van de hoge muren aan begin en eind
var borden = []           # groene pijlborden in torens/schachten: [{cel: Vector2i, rechts: bool}]
var streep_laag: TileMapLayer = null   # de geel-zwarte finishstreep (tegel); de getekende grond neemt dit over
var finish_breed = 0      # breedte van het finishgebied in kolommen
var finish_vloer = 0      # rij van de grond onder de finishvlag
var f = 0                 # huidige vloer (rij)
var x = 0                 # huidige kolom
var spawn_col = 0
var kogels = []            # ophangpunten van de sloopkogels (daar komt een kraan in de achtergrond)
var gevaar = {}            # kolommen in het bereik van een zaag of sloopkogel (liever geen ster)
var platform_plekken = []  # [kolom, rij] boven de baan van horizontale platforms (ook plek voor een ster)
var geen_ster = {}         # kolommen waar geen gewone ster mag komen (de richel bij de trampoline)
var veer_vakken: Dictionary = {}
var geheimen = []          # de geheime blauwe sterren van dit level (voor de controle na _paint)
var finish_col = 0
var sterren = []           # de 3 sterren in dit level
var checkpoints = []       # de checkpoints van dit level (max 2)
var blokken = []           # [{naam, van, tot}] per bouwsteen: waar staat een link stuk?
var star_display = null    # HUD: de 3 sterren-vakjes (stars_ui.gd)

# ---------------------------------------------------------------------------------------------
func _ready() -> void:
	level = clampi(GameManager.current_level, 1, LevelData.LEVELS.size() - 1)

	kleuren = LevelKleuren.voor_level(level)
	if kleuren:
		player.kleuren = kleuren
		player.queue_redraw()
	decor = TileMapLayer.new()
	decor.tile_set = tilemap.tile_set
	decor.collision_enabled = false
	decor.z_index = -1
	add_child(decor)

	vulling = TileMapLayer.new()
	vulling.tile_set = tilemap.tile_set
	vulling.collision_enabled = false
	vulling.rendering_quadrant_size = 32
	add_child(vulling)

	# Spikes: de botsing blijft in tegels zitten, maar in een onzichtbare laag (dus zonder de
	# grijze tekening van de tilesheet). De punten zelf worden getekend door Scripts/spikes.gd.
	spike_laag = TileMapLayer.new()
	spike_laag.name = "SpikeCollision"
	spike_laag.tile_set = tilemap.tile_set
	spike_laag.visible = false
	add_child(spike_laag)

	spike_teken = Spikes.new()
	spike_teken.kleuren = kleuren
	spike_teken.name = "Spikes"
	add_child(spike_teken)
	move_child(spike_teken, tilemap.get_index() + 1)   # boven de grond, achter de speler

	for seg in LevelData.LEVELS[level].split(" · "):
		_segment(seg.strip_edges())

	_paint()
	_controleer_geheimen()   # hangt elke geheime ster wel in vrije lucht?

	# Getekende bouwplaats-achtergrond (elk level anders) + kranen bij de sloopkogels
	var achtergrond = Achtergrond.new()
	add_child(achtergrond)
	# Kleurpalet: elk level een ander (9 stuks, daarna weer van voren af aan)
	var palet: Dictionary = Palettes.voor_level(level)
	if kleuren:
		palet = {"sky": kleuren.sky, "skyline": kleuren.skyline, "ground": kleuren.ground, "accent": kleuren.crane, "knop": kleuren.knop}
	achtergrond.bouw(level, -WALL_W * TILE, (x + WALL_W) * TILE, camera, kogels, get_node_or_null("SkyBackgroundLayer/TextureRect"), palet)
	Palettes.kleur_hud(self, palet)

	# Getekende grond: de golfjes-tegels worden niet meer getekend, maar blijven bestaan voor de
	# botsing (net als bij de spikes). Zie Scripts/terrein.gd en Docs/LEVELS.md.
	var terrein = Terrein.new()
	terrein.name = "Terrein"
	add_child(terrein)
	var finish_kolommen := []
	for c in finish_breed:
		if level <= 5 or not kleuren or absi(finish_col + c - floori(flag.position.x / TILE)) <= 1:
			finish_kolommen.append(finish_col + c)
	terrein.bouw({
		"level": level,
		"surface": surface,
		"diepte": diepte,
		"solids": solids,
		"veer_vakken": veer_vakken,
		"muren": walls,
		"finish_kolommen": finish_kolommen,
		"finish_rij": finish_vloer,
		"borden": borden,
		"palet": palet,
	})
	tilemap.visible = false
	vulling.visible = false
	decor.visible = false
	if streep_laag:
		streep_laag.visible = false

	var spawn = Vector2(spawn_col * TILE + HALF_TILE, -60)
	player.global_position = spawn
	player.spawn_position = spawn
	if kleuren:
		player.eerste_sprong = level == 1
		player.finish_punt = Vector2((finish_kolommen.front() + finish_kolommen.size() * 0.5) * TILE, finish_vloer * TILE)
		player.finish_marge = finish_kolommen.size() * HALF_TILE
		tip = Label.new()
		$CanvasLayer/HUD.add_child(tip)
		tip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.position.y = 84
		tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tip.add_theme_font_size_override("font_size", 17)
		tip.add_theme_color_override("font_color", kleuren.knop)
		tip.add_theme_color_override("font_outline_color", Color.WHITE)
		tip.add_theme_constant_override("outline_size", 5)
		tip.hide()
	camera.global_position = spawn
	# Meer route in beeld zonder in te zoomen.
	camera.limit_left = -5 * TILE
	camera.limit_right = (x + 5) * TILE

	star_display = find_child("StarDisplay", true, false)
	_plaats_sterren()
	if level >= 2:
		_plaats_checkpoints()
	player.respawned.connect(_reset_sterren)

	var label = find_child("LevelLabel", true, false)
	if label:
		label.text = "LEVEL %d" % level
	# Portret: camera iets omhoog, zodat de speler lager in beeld staat en je meer boven je ziet
	get_tree().root.size_changed.connect(_camera_portret)
	_camera_portret()

	# Joystick + springknop altijd aanmaken; touch_controls.gd regelt zelf zijn zichtbaarheid
	var laag = CanvasLayer.new()
	laag.layer = 4
	add_child(laag)
	var controls = TouchControls.new()
	laag.add_child(controls)
	controls.setup(player, level == 1)
	if kleuren and level >= 2:
		hulp = VlagHulp.new()
		hulp.limiet = 3 + floori((level - 1) / 10.0)
		laag.add_child(hulp)
		hulp.plaats.connect(_vraag_vlag)
	if kleuren:
		player.helm_wiebelt = level == 5
		feedback = SprongFeedback.new()
		$CanvasLayer/HUD.add_child(feedback)
		feedback.start(player)
		if level == 1:
			player._klaar_voor_start()
		else:
			player.begin_rit()

func _camera_portret() -> void:
	var beeld = get_viewport().get_visible_rect().size
	if beeld.y > beeld.x:
		camera.offset = Vector2(0, -beeld.y / camera.zoom.y * 0.15)
	else:
		camera.offset = Vector2.ZERO

func _toon_tip(tekst: String, duur: float) -> void:
	tip.text = tekst
	tip_tijd = duur
	tip.show()

func _physics_process(_delta: float) -> void:
	if hulp:
		hulp.visible = player.has_started and not player.is_dead and not player.level_finished
		if hulp.visible and not hulp.begonnen and (hulp.mobiel or player.global_position.x > (spawn_col + 1) * TILE):
			hulp.begonnen = true
			hulp.queue_redraw()
	if tip and player.has_started:
		tip_tijd -= _delta
		if tip_tijd <= 0.0:
			if level > 1 and absf(player.position.x - flag.position.x) < 730.0:
				tip.text = "Land your pogo on the stripe under the flag!"
				tip.show()
			else:
				tip.hide()
	# Vangnet: ver onder de grond = dood (zou niet moeten kunnen)
	if player.is_dead or player.level_finished:
		return
	var col = floori(player.global_position.x / TILE)
	var lowest = -9999
	for c in range(col - 6, col + 7):
		lowest = max(lowest, surface.get(c, -9999))
	if lowest > -9999 and player.global_position.y > (lowest + 3) * TILE:
		player.die()

# ---------------------------------------------------------------------------------------------
# Lezen: "OP(3,4)+VZAAG(4,normaal,0)@trede 2" -> [[naam, [args], plek], ...]
func _parse(seg: String) -> Array:
	var re = RegEx.new()
	re.compile("([A-Z][A-Z-]*)\\(([^)]*)\\)(@[^+]*)?")
	var out = []
	for m in re.search_all(seg):
		var args = []
		for a in m.get_string(2).split(","):
			if a.strip_edges() != "":
				args.append(a.strip_edges())
		out.append([m.get_string(1), args, m.get_string(3).trim_prefix("@").strip_edges()])
	if out.is_empty():
		push_error("Level %d: kan '%s' niet lezen" % [level, seg])
	return out

func _segment(seg: String) -> void:
	var parts = _parse(seg)
	if parts.is_empty():
		return
	if parts[0][0] == "CHECKPOINT":
		var waarden: Array = parts[0][1]
		if waarden.size() == 2:
			eigen_vlaggen.append(Vector2i(_i(waarden[0]), _i(waarden[1])))
		return
	var van_kolom = x
	var targets = _build(parts[0][0], parts[0][1])
	blokken.append({"naam": parts[0][0], "van": van_kolom, "tot": x})
	for i in range(1, parts.size()):
		var att = parts[i]
		var plek: String = att[2]
		var list = []
		if plek == "":
			list = [targets.get("main")]
		else:
			var soort = plek.get_slice(" ", 0)
			var nums = plek.get_slice(" ", 1) if plek.contains(" ") else soort
			if soort.is_valid_int():
				soort = "platform"
			for nr in nums.split(","):
				var lst = targets.get(soort, [])
				var idx = nr.to_int() - 1
				if idx >= 0 and idx < lst.size():
					list.append(lst[idx])
				else:
					push_error("Level %d: plek @%s bestaat niet in %s" % [level, plek, seg])
		for t in list:
			if t != null:
				_attach(att[0], att[1], t)
			else:
				push_error("Level %d: %s heeft geen plek voor %s" % [level, seg, att[0]])

# Een doel: waar een obstakel komt. cx = midden in pixels, floor = vloerrij, col0/w = kolommen (voor KUIL op trede)
func _target(col0: int, w: int, floor_row: int) -> Dictionary:
	return {"cx": (col0 + w / 2.0) * TILE, "floor": floor_row, "col0": col0, "w": w}

func _i(v) -> int:
	return String(v).to_int()   # werkt ook voor "+2" en "-1"

# ---------------------------------------------------------------------------------------------
# Bouwstenen
func _build(naam: String, a: Array) -> Dictionary:
	match naam:
		"START":
			return _start(a[0])
		"FINISH":
			return _finish(a[0])
		"VLAK":
			var t = _target(x, _i(a[0]), f)
			_ground(_i(a[0]))
			return {"main": t}
		"OP", "AF":
			f += -_i(a[0]) if naam == "OP" else _i(a[0])
			var t = _target(x, _i(a[1]), f)
			_ground(_i(a[1]))
			return {"main": t}
		"HEUVEL":
			for v in a:
				f -= _i(v)
				_ground(3)
			return {}
		"TRAP", "TRAP-AF":
			var treden = []
			for i in _i(a[0]):
				f += -_i(a[1]) if naam == "TRAP" else _i(a[1])
				treden.append(_target(x, _i(a[2]), f))
				_ground(_i(a[2]))
			return {"trede": treden, "main": treden[floori(treden.size() / 2.0)]}
		"KUIL":
			var t = _target(x, _i(a[0]), f)
			_pit(_i(a[0]), _i(a[1]))
			_ground(2)
			return {"main": t, "kuil": [t]}
		"KUIL-OP":
			var h = _i(a[1])
			var t = _target(x, _i(a[0]), f)
			_pit_at(_i(a[0]), max(f, f - h) + 1)
			f -= h
			_ground(2)
			return {"main": t, "kuil": [t]}
		"DAL":
			var w = _i(a[0])
			var d = _i(a[1])
			var s = _i(a[2])
			var c0 = x
			for c in w:
				surface[x + c] = f + d
			for c in s:
				_spike(c0 + floori((w - s) / 2.0) + c, f + d - 1)
			x += w
			_ground(2)
			return {"main": _target(c0, w, f + d)}
		"PILAREN":
			return _pilaren(a)
		"TREDEPILAREN":
			return _tredepilaren(a)
		"ZAAG":
			var c0 = x
			_ground(_i(a[0]) + 4)
			_saw(Vector2((c0 + 2) * TILE, f * TILE), false, _i(a[0]), a[1], float(a[2]), a[3])
			return {}
		"VZAAG":
			var c0 = x
			_ground(4)
			_vsaw((c0 + 2) * TILE, f, _i(a[0]), a[1], float(a[2]))
			return {}
		"KOGEL":
			return _kogel(a)
		"KOGEL-KUIL":
			return _kogel_kuil(a)
		"PLATFORM":
			var w = _i(a[0])
			var c0 = x
			_pit(w, 2)
			_ground(3)
			_platform(Vector2(c0 * TILE, f * TILE), false, w - PLATFORM_TILES, a[1], float(a[2]))
			return {"main": _target(c0, w, f)}
		"PLATFORMS":
			var n = _i(a[0])
			var c0 = x
			_pit(9 * n, 2)
			_ground(3)
			var lst = []
			for i in n:
				_platform(Vector2((c0 + 9 * i) * TILE, f * TILE), false, 9 - PLATFORM_TILES, a[1], float(a[2]))
				lst.append(_target(c0 + 9 * i, 9, f))
			return {"platform": lst, "main": lst[0]}
		"TRAMPING":
			return _tramping(_i(a[0]))
		"TRAMPING-DAK":
			return _tramping_dak(_i(a[0]))
		"LIFT", "LIFT-OVER":
			var h = _i(a[0])
			_ground(3)
			var c0 = x
			_pit_at(3, f + 1, false)
			_platform(Vector2(c0 * TILE, f * TILE), true, h, "normaal", 0.0)
			var t = _target(c0, 3, f)
			if naam == "LIFT-OVER":
				_pit_at(_i(a[1]), f + 1)      # spikes onder de oversteek
			f -= h
			_ground(3)
			return {"main": t}
		"LIFT-AF":
			var h = _i(a[0])
			_ground(3)
			var c0 = x
			_pit_at(3, f + h + 3, false)      # liftschacht, spikes diep onderin
			for c in 3:
				_spike(c0 + c, f + h + 2)
			_platform(Vector2(c0 * TILE, (f + h) * TILE), true, h, "normaal", 0.0)
			_pit_at(3, f + h + 1)             # spikes tussen lift en uitgang
			f += h
			_ground(3)
			return {"main": _target(c0, 3, f)}
		"TOREN":
			return _toren(_i(a[0]), a[1], Array(String(a[2]).split("/")))
		"SCHACHT":
			return _schacht(_i(a[0]), a[1], _i(a[2]))
	push_error("Level %d: onbekende bouwsteen %s" % [level, naam])
	return {}

func _start(soort: String) -> Dictionary:
	_wall(x - WALL_W)
	var w = {"vlak": 8, "kort": 3}.get(soort, 5)
	spawn_col = x + (3 if soort == "vlak" else 1)
	_ground(w)
	return {}

func _finish(soort: String) -> Dictionary:
	# Het finishgebied = de grond onder de vlag (col0, breedte). Die tiles krijgen de geel-zwarte streep.
	var col0: int
	var breed: int
	match soort:
		"piek":
			f -= 2
			col0 = x
			breed = 3
			_ground(3)
			f += 2
			_ground(4)
			f -= 2                         # vlag en finishgebied staan op de piek
		"dal":
			f += 2
			col0 = x
			breed = 6
			_ground(6)
		"pilaar":
			_pit(3, 1)
			f -= 3
			col0 = x
			breed = 3
			_ground(3)
		"dak":
			col0 = x
			breed = 4
			_ground(4)
		_:
			col0 = x
			breed = 6
			_ground(6)
	# De eerste tegel na de sprong is al deel van het finishdak.
	if level == 1:
		col0 -= 1
		breed += 1
	var vloer = f
	finish_col = col0
	finish_breed = breed
	finish_vloer = vloer
	if soort == "piek":
		f += 2
	_wall(x)

	# Vlag midden op het finishgebied
	flag.global_position = Vector2((col0 + floori(breed / 2.0)) * TILE + HALF_TILE, vloer * TILE - 49)
	if kleuren:
		flag.get_node("FinishFlag").hide()
		var vaandel: FinishVaandel = FinishVaandel.new()
		vaandel.position.y = vloer * TILE - flag.position.y
		flag.add_child(vaandel)
	# Botsing: de hele breedte van het finishgebied, van de grond tot 3 tiles erboven
	var vorm = flag.get_node("CollisionShape2D")
	var rect = RectangleShape2D.new()
	rect.size = Vector2(breed * TILE, 3 * TILE)
	vorm.shape = rect
	vorm.global_position = Vector2((col0 + breed / 2.0) * TILE, vloer * TILE - 1.5 * TILE + 10)
	# Geel-zwarte streep over de bovenrand van die tiles (eigen laag, geen botsing, boven de grond)
	streep_laag = TileMapLayer.new()
	streep_laag.tile_set = tilemap.tile_set
	streep_laag.collision_enabled = false
	streep_laag.z_index = 1
	add_child(streep_laag)
	for c in breed:
		streep_laag.set_cell(Vector2i(col0 + c, vloer), SOURCE, FINISH_STREEP[posmod(col0 + c, 2)])
	return {}

func _pilaren(a: Array) -> Dictionary:
	var hs = Array(String(a[0]).split("/")).map(func(v): return String(v).to_int())
	var b = _i(a[1])
	var gs = Array(String(a[2]).split("/")).map(func(v): return String(v).to_int())
	var kuilen = []
	var c0 = x
	for i in gs.size():
		kuilen.append(_target(x, gs[i], f))
		_pit(gs[i], 1)
		if i < hs.size():
			for c in b:
				surface[x + c] = f - hs[i]
			x += b
	_ground(2)
	return {"kuil": kuilen, "main": _target(c0, x - c0, f)}

func _tredepilaren(a: Array) -> Dictionary:
	var n = _i(a[0])
	var s = _i(a[1])
	var g = _i(a[2])
	var tops = []
	for i in n:
		tops.append(2 + i * s)
	var pit_row = max(f, f - tops.min()) + 1
	var kuilen = []
	for i in n + 1:
		kuilen.append(_target(x, g, f - (tops[i - 1] if i > 0 else 0)))
		_pit_at(g, pit_row)
		if i < n:
			for c in 2:
				surface[x + c] = f - tops[i]
			x += 2
	f -= tops[-1]
	_ground(2)
	return {"kuil": kuilen, "main": kuilen[0]}

# Trampoline met de geheime blauwe ster: zie Docs/LEVELS.md 2.9. Je loopt gewoon langs de route
# door; de trampoline staat op een richel RICHEL_HOOGTE rijen hoger. De sprong wordt uit h
# berekend (niet uit een vaste kracht), dus de ster is altijd te halen en nooit met een gewone
# sprong te pakken.
func _tramping(h: int) -> Dictionary:
	var c0 = x
	h = clampi(h, GEHEIM_MIN, GEHEIM_MAX)
	_ground(TRAMPING_BREEDTE)

	# Richel: losse vloer boven de veilige route (zoals de vloeren in een toren)
	var richel = f - RICHEL_HOOGTE
	for c in RICHEL_W:
		solids[Vector2i(c0 + RICHEL_KOLOM + c, richel)] = true
		geen_ster[c0 + RICHEL_KOLOM + c] = true      # hier geen gewone ster: dit is de geheime plek

	# De mat ligt met zijn bovenkant precies op de richel
	var mat_y = float(richel * TILE)
	_plaats_trampoline((c0 + RICHEL_KOLOM) * TILE, mat_y, h * TILE + STER_MARGE)
	# Geheime ster: boven de mat, een stukje naar rechts (daar kom je met bijsturen langs)
	_plaats_geheim((c0 + RICHEL_KOLOM + TRAMPOLINE_TILES / 2.0 + STER_OFFSET) * TILE, mat_y - h * TILE)

	return {"main": _target(c0, TRAMPING_BREEDTE, f)}


# TRAMPING-DAK(h): trampoline met het dak van een gebouw ernaast (Docs/LEVELS.md 2.9). De sprong
# komt ruim boven het dak uit, je stuurt in de lucht bij en landt op het dak, waar de ster staat.
func _tramping_dak(h: int) -> Dictionary:
	var c0 = x
	h = clampi(h, GEHEIM_MIN, GEHEIM_MAX)
	_ground(DAK_BREEDTE)

	# Richel met de trampoline, net als bij TRAMPING: 4 rijen boven de route
	var richel = f - RICHEL_HOOGTE
	for c in RICHEL_W:
		solids[Vector2i(c0 + RICHEL_KOLOM + c, richel)] = true
		geen_ster[c0 + RICHEL_KOLOM + c] = true

	# Het gebouw: een dichte wand vanaf DAK_VRIJ rijen boven de route tot het dak. Je stuitert
	# tegen de zijkant, komt boven het dak uit en landt erop; onder het gebouw loop je gewoon door.
	var dak_rij = richel - h
	for c in DAK_W:
		var kol = c0 + DAK_KOLOM + c
		geen_ster[kol] = true
		for r in range(dak_rij, f - DAK_VRIJ + 1):
			solids[Vector2i(kol, r)] = true

	var mat_y = float(richel * TILE)
	_plaats_trampoline((c0 + RICHEL_KOLOM) * TILE, mat_y, h * TILE + DAK_MARGE)
	# De geheime ster staat op het dak (zoals een gewone ster: een rij boven de vloer)
	_plaats_geheim((c0 + DAK_KOLOM + DAK_W / 2.0) * TILE, float(dak_rij * TILE) - STER_HOOGTE)

	return {"main": _target(c0, DAK_BREEDTE, f)}


# Trampoline aan een kuil (KUIL(w,d)+TRAMPING(h), Docs/LEVELS.md 2.9): de mat hangt in de opening
# van de kuil, op de hoogte van de route. Mis je de mat, dan val je tussen de spikes. De ster hangt
# h rijen boven de mat.
func _tramping_op_kuil(h: int, t: Dictionary) -> void:
	h = clampi(h, GEHEIM_MIN, GEHEIM_MAX)
	var mat_y = float(t.floor * TILE)
	var breedte_px = TRAMPOLINE_TILES * TILE
	# De mat ligt tegen de LINKERrand van de kuil, niet in het midden: vanaf de route stap (of hots)
	# je er zo op. In het midden zou er een gat van een tegel naast zitten en viel je meteen in de
	# spikes. De rest van de kuil blijft open: spring je over de mat heen, dan liggen daar de spikes.
	var mat_x = float(t.col0 * TILE)
	_plaats_trampoline(mat_x, mat_y, h * TILE + STER_MARGE)
	_plaats_geheim(mat_x + breedte_px / 2.0 + TILE, mat_y - h * TILE)   # net rechts van het midden
	# Boven de kuil komt geen gewone ster: daar hangt de geheime
	for c in range(t.col0, t.col0 + t.w):
		geen_ster[c] = true


# De mat zelf: elke trampoline ziet er hetzelfde uit (roze, zie Scripts/trampoline.gd)
func _plaats_trampoline(x_px: float, mat_y: float, hoogte_px: float) -> void:
	for i in TRAMPOLINE_TILES:
		veer_vakken[Vector2i(roundi(x_px / TILE) + i, roundi(mat_y / TILE))] = true
	var tramp = TRAMPOLINE.instantiate()
	tramp.kleuren = kleuren
	if kleuren:
		tramp.zet_kleuren(kleuren.pad, kleuren.base)
	tramp.name = "Trampoline"
	tramp.position = Vector2(x_px, mat_y)
	tramp.breedte = TRAMPOLINE_TILES * TILE
	tramp.hoogte_px = hoogte_px
	add_child(tramp)


# De geheime blauwe ster (los van de 3 gewone sterren van het level)
func _plaats_geheim(x_px: float, y_px: float) -> void:
	var ster = StarPickup.new()
	ster.name = "GeheimeSter"
	ster.geheim = true
	ster.position = Vector2(x_px, y_px)
	ster.collected.connect(_geheime_ster_gepakt)
	add_child(ster)
	geheimen.append(ster)

func _kogel(a: Array) -> Dictionary:
	var k = _i(a[0])
	var extra = String(a[3]) if a.size() > 3 else ""
	var c0 = x
	if extra == "rand":
		_ground(4)
		_ball(Vector2((c0 + 2) * TILE, (f - k - 2) * TILE), k, float(a[1]), a[2])
		return {}
	_ground(2 * k + 1)
	_ball(Vector2((c0 + k) * TILE + HALF_TILE, (f - k - 2) * TILE), k, float(a[1]), a[2])
	if extra.begins_with("muur "):
		f -= extra.substr(5).to_int()
		_ground(3)
	return {}

func _kogel_kuil(a: Array) -> Dictionary:
	var w = _i(a[0])
	var k = _i(a[1])
	var total = max(w + 2, 2 * k + 1)
	var c0 = x
	var left = floori((total - w) / 2.0)
	_ground(left)
	_pit(w, 1)
	_ground(total - left - w)
	_ball(Vector2(c0 * TILE + total * TILE / 2.0, (f - k - 2) * TILE), k, float(a[2]), a[3])
	if a.size() > 4 and String(a[4]).begins_with("muur "):
		f -= String(a[4]).substr(5).to_int()
		_ground(3)
	return {"main": _target(c0, total, f)}

# Toren: zie Docs/LEVELS.md 2.8. Wordt als raster gebouwd en daarna geplaatst.
func _toren(n: int, richting: String, inhoud: Array) -> Dictionary:
	var W = 22
	var GAP = 6
	var HOLE = 4
	var B = GAP * n + 1
	var g = []
	for r in B + 1:
		g.append([])
		for c in W:
			g[r].append("#" if r == B else ".")
	var s = {}
	for k in range(1, n + 1):
		s[k] = B - GAP * (k - 1)
	for r in range(s[n], B):
		g[r][W - 1] = "#"
	for r in range(s[n] - 5, s[2] + 1):
		g[r][1] = "#"
		g[r][2] = "#"
	for k in range(1, n):
		if k % 2 == 1:
			for r in [s[k] - 2, s[k] - 1]:
				g[r][W - 3] = "#"
				g[r][W - 2] = "#"
			for c in range(1, W - 1 - HOLE):
				g[s[k + 1]][c] = "#"
			g[s[k + 1] - 1][floori(W / 2.0) + 2] = "L"
		else:
			for r in [s[k] - 2, s[k] - 1]:
				g[r][3] = "#"
				g[r][4] = "#"
			for c in range(3 + HOLE, W):
				g[s[k + 1]][c] = "#"
			g[s[k + 1] - 1][floori(W / 2.0) + 2] = "R"
	var m = floori(W / 2.0)
	for k in range(1, n + 1):
		var woord = String(inhoud[k - 1]) if k - 1 < inhoud.size() else "spikes"
		match woord:
			"spikes":
				for c in [m - 2, m - 1, m]:
					g[s[k] - 1][c] = "^"
			"zaag", "zaag-snel":
				g[s[k] - 1][m - 3] = "s" if woord == "zaag" else "t"
				for c in range(m - 2, m + 2):
					g[s[k] - 1][c] = "-"
			"vzaag":
				g[s[k] - 5][m] = "Z"
				for r in range(s[k] - 4, s[k]):
					g[r][m] = "|"
	var rows = []
	for r in g:
		rows.append("".join(r))
	if richting == "omlaag":
		rows = _mirror(rows)
	_place_grid(rows)
	return {}

# Schacht: zie Docs/LEVELS.md 2.8.
func _schacht(h: int, richting: String, rr: int) -> Dictionary:
	var W = 9
	var B = h + 3
	var g = []
	for r in B + 1:
		g.append([])
		for c in W:
			g[r].append("#" if r == B else ".")
	for r in range(B - h, B):
		g[r][W - 1] = "#"                 # muur aan de uitgangskant (staat op de grond), uitgang bovenop
	# Geen muur aan de ingangskant: die zou los in de lucht hangen. De richels daar zijn losse
	# opstapjes van 2 breed, boven het veilige stuk grond bij de ingang (nooit boven spikes).
	for c in range(3, W - 1):
		g[B - 1][c] = "^"                 # spikes, behalve 3 tiles bij de ingang
	var richels = []
	var i = 1
	while i * rr < h:
		var r = B - i * rr
		var cols = [W - 3, W - 2] if i % 2 == 1 else [1, 2]
		for c in cols:
			g[r][c] = "#"
		richels.append(r)
		i += 1
	var rows = []
	for r in g:
		rows.append("".join(r))
	if richting == "omlaag":
		rows = _mirror(rows)
	var x0 = x
	var dy = _place_grid(rows)
	var lijst = []
	for r in richels:
		lijst.append({"cx": (x0 + W / 2.0) * TILE, "floor": r + dy, "col0": x0, "w": W})
	return {"richel": lijst}

# ---------------------------------------------------------------------------------------------
# Obstakels bij een bouwsteen (+X of +X@plek)
func _attach(naam: String, a: Array, t: Dictionary) -> void:
	match naam:
		"HANGZAAG":
			var tiles = _i(a[1])
			var pos = Vector2(t.cx - tiles * TILE / 2.0, (t.floor - _i(a[0])) * TILE)
			_saw(pos, false, tiles, a[2], 0.0, a[3])
		"VZAAG":
			_vsaw(t.cx, t.floor, _i(a[0]), a[1], float(a[2]))
		"ZAAG":
			var tiles = _i(a[0])
			_saw(Vector2(t.cx - tiles * TILE / 2.0, t.floor * TILE), false, tiles, a[1], float(a[2]), a[3])
		"KOGEL":
			var k = _i(a[0])
			_ball(Vector2(t.cx, (t.floor - k - 2) * TILE), k, float(a[1]), a[2])
		"KUIL":
			var w = _i(a[0])
			var d = _i(a[1])
			var c0 = t.col0 + floori((t.w - w) / 2.0)
			for c in w:
				surface[c0 + c] = t.floor + d
				_spike(c0 + c, t.floor + d - 1)
		"TRAMPING":
			_tramping_op_kuil(_i(a[0]), t)
		_:
			push_error("Level %d: %s kan niet als bijlage" % [level, naam])

# ---------------------------------------------------------------------------------------------
# Hulpfuncties
func _ground(w: int) -> void:
	for c in w:
		surface[x + c] = f
	x += w

func _pit(w: int, d: int) -> void:
	_pit_at(w, f + d)

func _pit_at(w: int, bottom_row: int, spikes: bool = true) -> void:
	for c in w:
		surface[x + c] = bottom_row
		if spikes:
			_spike(x + c, bottom_row - 1)
	x += w

func _spike(c: int, r: int) -> void:
	# Botsing + "is_trap" uit de onzichtbare tegel; de punt zelf wordt getekend
	var cel := Vector2i(c, r)
	spike_laag.set_cell(cel, SOURCE, SPIKE_UP)
	spike_teken.plaats(cel)

func _wall(from_col: int) -> void:
	for c in range(from_col, from_col + WALL_W):
		surface[c] = f
		walls.append(c)

func _saw(pos: Vector2, vertical: bool, tiles: int, speed: String, offset: float, maat: String) -> void:
	var saw = SAW.instantiate()
	saw.kleuren = kleuren
	saw.position = pos
	saw.vertical = vertical
	saw.distance = tiles * TILE
	saw.speed = (VSAW_SPEED if vertical else SAW_SPEED).get(speed, 150.0)
	saw.radius = SAW_RADIUS.get(maat, 100.0)
	saw.start_offset = offset
	add_child(saw)
	var breed = 0.0 if vertical else saw.distance
	_markeer_gevaar(pos.x - saw.radius, pos.x + breed + saw.radius)

func _markeer_gevaar(van_px: float, tot_px: float) -> void:
	for c in range(floori(van_px / TILE), ceili(tot_px / TILE) + 1):
		gevaar[c] = true

# Verticale zaag: bovenste stand midden 5 rijen boven de vloer, zakt 'slag' rijen
func _vsaw(cx: float, floor_row: int, slag: int, speed: String, offset: float) -> void:
	_saw(Vector2(cx, (floor_row - 5) * TILE + HALF_TILE), true, slag, speed, offset, "normaal")

func _ball(anchor: Vector2, k: int, fase: float, speed: String) -> void:
	var ball = BALL.instantiate()
	ball.kleuren = kleuren
	ball.position = anchor
	ball.chain_length = k * TILE + HALF_TILE
	ball.ball_radius = 80.0
	ball.swing_speed = BALL_SWING.get(speed, 1.6)
	ball.phase_deg = fase
	add_child(ball)
	kogels.append(anchor)
	var bereik = ball.chain_length + ball.ball_radius
	_markeer_gevaar(anchor.x - bereik, anchor.x + bereik)

func _platform(pos: Vector2, vertical: bool, tiles: int, speed: String, offset: float) -> void:
	var p = PLATFORM.instantiate()
	p.kleuren = kleuren
	p.position = pos
	p.vertical = vertical
	p.distance = tiles * TILE
	p.width = PLATFORM_TILES * TILE
	p.speed = PLATFORM_SPEED.get(speed, 170.0)
	p.start_offset = offset
	add_child(p)
	if not vertical:
		var c0 = floori(pos.x / TILE)
		for c in range(c0, c0 + tiles + PLATFORM_TILES):
			platform_plekken.append(Vector2i(c, floori(pos.y / TILE)))

func _decor(bottom_left: Vector2i, atlas: Vector2i) -> void:
	for dx in 2:
		for dy in 2:
			decor.set_cell(bottom_left + Vector2i(dx, dy - 1), SOURCE, atlas + Vector2i(dx, dy))
	borden.append({"cel": bottom_left, "rechts": atlas == ARROW_RIGHT})

# Raster plaatsen (toren/schacht). Kolom 0 begint op de huidige vloer. Geeft dy terug (rij-verschuiving).
func _place_grid(rows: Array) -> int:
	var h = rows.size()
	var w = rows[0].length()
	var dy = f - _stack_top(rows, 0)
	for c in w:
		var col = x + c
		surface[col] = _stack_top(rows, c) + dy
		for r in h:
			var cell = Vector2i(col, r + dy)
			match rows[r][c]:
				"#":
					solids[cell] = true
				"^":
					_spike(col, r + dy)
				"s", "t":
					var n = 0
					while c + 1 + n < w and rows[r][c + 1 + n] == "-":
						n += 1
					_saw(Vector2(col * TILE + HALF_TILE, (r + dy + 1) * TILE), false, n, "normaal" if rows[r][c] == "s" else "snel", 0.0, "klein")
				"Z":
					var n = 0
					while r + 1 + n < h and rows[r + 1 + n][c] == "|":
						n += 1
					_saw(Vector2(col * TILE + HALF_TILE, (r + dy) * TILE + HALF_TILE), true, n, "normaal", 0.0, "normaal")
				"L":
					_decor(cell, ARROW_LEFT)
				"R":
					_decor(cell, ARROW_RIGHT)
	f = _stack_top(rows, w - 1) + dy
	x += w
	return dy

func _stack_top(rows: Array, col: int) -> int:
	var r = rows.size() - 1
	while r > 0 and rows[r - 1][col] == "#":
		r -= 1
	return r

func _mirror(rows: Array) -> Array:
	var out = []
	var r1 = RegEx.new()
	r1.compile("(-+)([st])")
	for row in rows:
		var m: String = row.reverse()
		m = r1.sub(m, "$2$1", true)
		out.append(m)
	return out

# ---------------------------------------------------------------------------------------------
# Sterren: 3 per level, automatisch op een tegel waar je op kunt staan (grond, torenvloer,
# richel, pilaar) langs de route. Nooit op spikes; liefst niet bij een zaag of sloopkogel.
func _plaats_sterren() -> void:
	# Korte levels: sterren mogen dichter bij elkaar
	var afstand = clampi(floori((finish_col - spawn_col) / 5.0), 2, STER_AFSTAND)
	var rand_marge = mini(afstand, 2)
	var tegels := _veilige_tegels()
	var veilig = []    # [kolom, rij] van de tegel waar je op staat
	var riskant = []
	for cell in tegels[0]:
		if cell.x >= spawn_col + rand_marge:
			veilig.append(cell)
	for cell in tegels[1]:
		if cell.x >= spawn_col + rand_marge:
			riskant.append(cell)

	# Per plek de dichtstbijzijnde veilige tegel; is er geen, dan een tegel bij een zaag/kogel.
	var gekozen = []
	for p in STER_PLEKKEN:
		var doel = spawn_col + (finish_col - spawn_col) * p
		var geplaatst := false
		for min_dist in [afstand, 2, 1]:
			for lijst in [veilig, riskant]:
				var beste = null
				for cell in lijst:
					var te_dichtbij = gekozen.any(func(g): return abs(g.x - cell.x) < min_dist)
					if te_dichtbij:
						continue
					# Dichtst bij het doel; bij gelijke kolom de hoogste vloer (de route in torens)
					if beste == null or abs(cell.x - doel) < abs(beste.x - doel) \
							or (cell.x == beste.x and cell.y < beste.y):
						beste = cell
				if beste != null:
					gekozen.append(beste)
					geplaatst = true
					break
			if geplaatst:
				break
	if gekozen.size() < 3:
		push_warning("Level %d: maar %d sterren geplaatst" % [level, gekozen.size()])
	gekozen.sort_custom(func(a, b): return a.x < b.x)
	if level == 1:
		# De sterren wijzen omhoog naar de rand, niet terug naar de start.
		gekozen = [Vector2i(6,-2), Vector2i(8,-4), Vector2i(10,-5)]

	for cell in gekozen:
		var ster = StarPickup.new()
		ster.position = Vector2(cell.x * TILE + HALF_TILE, cell.y * TILE - STER_HOOGTE)
		ster.collected.connect(_ster_gepakt)
		add_child(ster)
		sterren.append(ster)

# Alle tegels waar je op kunt staan, met 3 rijen lucht erboven (geen spike, plafond of richel). De
# sterren en de checkpoints kiezen hier allebei uit: veilig = buiten het bereik van een zaag of
# kogel, riskant = er middenin (daar liever niets neerzetten). Kolommen met een geheime ster of een
# trampoline-richel slaan we over: daar hoort niets anders te staan.
func _veilige_tegels() -> Array:
	var veilig = []
	var riskant = []
	for cell in tilemap.get_used_cells() + platform_plekken:
		var c = cell.x
		var r = cell.y
		if c < spawn_col + 1 or c > finish_col:
			continue
		if spike_laag.get_cell_source_id(cell) != -1 or geen_ster.has(c):
			continue
		var vrij = true
		for dr in range(1, 4):
			var boven = Vector2i(c, r - dr)
			if tilemap.get_cell_source_id(boven) != -1 or vulling.get_cell_source_id(boven) != -1 \
					or spike_laag.get_cell_source_id(boven) != -1:
				vrij = false
				break
		if vrij:
			(riskant if gevaar.has(c) else veilig).append(cell)
	return [veilig, riskant]


# ---------------------------------------------------------------------------------------------
# Checkpoints (Docs/LEVELS.md 2.11). Eentje op de helft van de route en, als er daarna nog een link
# stuk komt (zaag, kogel, kuil, toren, trampoline), eentje pal daarvoor. Altijd op veilige, vlakke
# grond: nooit in een kuil, op spikes of op een bewegend platform.
func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if kleuren:
		if event.keycode == KEY_C and event.pressed and not event.echo and not event.is_command_or_control_pressed():
			_vraag_vlag()
		return
	if not OS.has_feature("editor"):
		return
	if event.keycode != KEY_C or not event.pressed or event.echo or event.is_command_or_control_pressed():
		return
	var voeten: Vector2 = player.global_position + Vector2.DOWN * player.feet_y * player.scale.y
	var cel: Vector2i = Vector2i(floori(voeten.x / TILE), roundi(voeten.y / TILE))
	if not player.is_on_floor() or player.is_dead or not _kan_vlag(cel, _veilige_tegels()[0]):
		print("Checkpoint: land op veilige vaste grond buiten het bereik van obstakels.")
		return
	print("Checkpoint Spots: X=%d  Y=%d  Z=%d" % [level, cel.x, cel.y])
	if not checkpoints.any(func(cp: Checkpoint) -> bool: return floori(cp.position.x / TILE) == cel.x and roundi(cp.position.y / TILE) == cel.y):
		_plaats_checkpoint(cel)

func _vraag_vlag() -> void:
	if not hulp:
		return
	_speler_vlag()
	hulp.reactie(eigen_aantal)

func _speler_vlag() -> void:
	if player.is_dead or player.level_finished or player.is_intro_playing:
		return
	if eigen_aantal >= hulp.limiet:
		_toon_tip("All %d checkpoints used" % hulp.limiet, 2.0)
		return
	var voeten: Vector2 = player.to_global(player._get_pose_data().origin)
	var cel: Vector2i = Vector2i(floori(voeten.x / TILE), roundi(voeten.y / TILE))
	if not player.has_started or player.is_launched or not player._is_pogo_tip_on_floor() or not _kan_vlag(cel, _veilige_tegels()[0]):
		_toon_tip("Stand on safe, solid ground first", 2.0)
		return
	for vlag in checkpoints:
		if vlag.position.distance_to(voeten) < TILE * 0.55:
			_toon_tip("There's already a checkpoint here", 2.0)
			return
	_plaats_checkpoint(cel)
	var nieuw: Checkpoint = checkpoints.back()
	nieuw._probeer_activeren(player)
	eigen_aantal += 1

	_toon_tip("Checkpoint placed!  •  %d / %d" % [eigen_aantal, hulp.limiet], 2.0)
	if OS.has_feature("editor"):
		print("Checkpoint Spots: X=%d  Y=%d  Z=%d" % [level, cel.x, cel.y])

func _kan_vlag(cel: Vector2i, veilig: Array) -> bool:
	return cel.x > spawn_col and cel.x < finish_col and veilig.has(cel) and not platform_plekken.has(cel) and not veer_vakken.has(cel)

func _plaats_checkpoints() -> void:
	var tegels: Array = _veilige_tegels()
	var plekken: Array[Vector2i] = []
	for punt in checkpoint_spots:
		if punt.x == level:
			plekken.append(Vector2i(punt.y, punt.z))
	if plekken.is_empty():
		plekken = eigen_vlaggen
	var gekozen: Array[Vector2i] = []
	for cel in plekken:
		if not _kan_vlag(cel, tegels[0]) or gekozen.has(cel) or gekozen.size() >= 2:
			push_warning("Level %d: checkpoint %s overgeslagen (onveilig, dubbel of meer dan twee)." % [level, cel])
			continue
		gekozen.append(cel)
		_plaats_checkpoint(cel)
	if not gekozen.is_empty():
		return
	var ster_kolommen := []
	for ster in sterren:
		ster_kolommen.append(floori(ster.global_position.x / TILE))
	for ster in geheimen:
		ster_kolommen.append(floori(ster.global_position.x / TILE))

	var midden: float = spawn_col + (finish_col - spawn_col) / 2.0
	var doelen := [midden]
	var gevaar_kolom := _eerste_gevaar_na(midden)
	doelen.append(float(gevaar_kolom - CP_VOOR_GEVAAR) if gevaar_kolom >= 0 else -1.0)

	for doel in doelen:
		if doel < 0.0 or checkpoints.size() >= 2:
			continue
		# Liefst veilige grond (buiten het bereik van zagen en kogels), anders grond waar wel iets
		# langskomt: een checkpoint is altijd nog beter dan terug naar de start.
		var tegel: Vector2i = _kies_checkpoint(tegels[0], doel, ster_kolommen)
		if tegel.x < 0:
			tegel = _kies_checkpoint(tegels[1], doel, ster_kolommen)
		if tegel.x >= 0:
			_plaats_checkpoint(tegel)


# De eerstvolgende plek na deze kolom waar het link wordt: een zaag of sloopkogel, of een blok waar
# je makkelijk doodgaat. -1 = niets gevaarlijks meer.
func _eerste_gevaar_na(kolom: float) -> int:
	var eerste := -1
	for c in gevaar:
		if c > kolom and (eerste < 0 or c < eerste):
			eerste = c
	for blok in blokken:
		if blok.van > kolom and CP_RISICO.has(blok.naam) and (eerste < 0 or blok.van < eerste):
			eerste = blok.van
	return eerste


# De tegel die het dichtst bij de doelkolom ligt en overal ver genoeg vandaan blijft. Lukt dat niet
# (kort level, veel kuilen), dan laten we de eisen stap voor stap los: eerst dichter bij een ster,
# dan dichter bij de finish. Zo heeft elk level er minstens één.
func _kies_checkpoint(veilig: Array, doel: float, ster_kolommen: Array) -> Vector2i:
	for eisen in [
		[CP_MARGE, CP_MIN_VOOR_FINISH, CP_AFSTAND, false],
		[1, CP_MIN_VOOR_FINISH, CP_AFSTAND, false],
		[1, 4, 4, false],
		[0, 3, 3, false],
		[0, 2, 2, false],
		[0, 2, 2, true],   # uiterste geval (level met alleen bewegende platforms): dan maar daar
	]:
		var tegel := _beste_tegel(veilig, doel, ster_kolommen, eisen[0], eisen[1], eisen[2], eisen[3])
		if tegel.x >= 0:
			return tegel
	return Vector2i(-1, 0)


func _beste_tegel(lijst: Array, doel: float, ster_kolommen: Array, marge_ster: int,
		marge_finish: int, afstand_cp: int, toestaan_platform: bool) -> Vector2i:
	var beste := Vector2i(-1, 0)
	var beste_score := 1.0e20
	for cel in lijst:
		if cel.x < spawn_col + CP_MIN_VAN_START or cel.x > finish_col - marge_finish:
			continue
		# Boven een bewegend platform kun je niet staan: dat rijdt weg. Alleen als er echt niets
		# anders is (een level van alleen platforms) gebruiken we zo'n plek toch.
		if not toestaan_platform and platform_plekken.has(cel):
			continue
		if ster_kolommen.any(func(k): return absi(cel.x - k) < marge_ster):
			continue
		if checkpoints.any(func(cp): return absi(cel.x - floori(cp.global_position.x / TILE)) < afstand_cp):
			continue
		# Bij gelijke afstand de hoogste tegel: dat leest als "bovenop", niet in een hoekje
		var score := absf(cel.x - doel) + float(cel.y) * 0.01
		if score < beste_score:
			beste_score = score
			beste = cel
	return beste


func _plaats_checkpoint(cel: Vector2i) -> void:
	var cp = CHECKPOINT.instantiate()
	cp.kleuren = kleuren
	cp.name = "Checkpoint%d" % (checkpoints.size() + 1)
	cp.position = Vector2(cel.x * TILE + HALF_TILE, cel.y * TILE)
	add_child(cp)
	checkpoints.append(cp)


func _ster_gepakt(ster) -> void:
	if star_display == null:
		return
	# Van de plek in het level (scherm) naar het eerste lege vakje in de HUD
	var scherm = ster.get_global_transform_with_canvas()
	var start_scale = scherm.get_scale().x * StarPickup.GROOTTE / star_display.VAKJE / star_display.get_global_transform_with_canvas().get_scale().x
	star_display.fly_in(scherm.origin, start_scale)

func _reset_sterren() -> void:
	# Je komt terug bij je laatste checkpoint: de sterren die je daarvoor al gepakt hebt kun je niet
	# meer ophalen, dus die laten we staan. De sterren verderop komen terug zodat je ze opnieuw kunt
	# pakken (net als vroeger, toen je altijd bij de start terugkwam).
	var grens: float = player.spawn_position.x
	var gehouden := 0
	for ster in sterren:
		if ster.global_position.x < grens and not ster.visible:
			gehouden += 1
		else:
			ster.reset()
	for ster in geheimen:
		if not GameManager.has_secret(level):
			ster.reset()
	if star_display:
		star_display.zet_aantal(gehouden)


# Pakte de speler de geheime ster? Die telt niet mee voor de 3 sterren: hij wordt direct
# opgeslagen (GameManager) en vliegt naar het eigen blauwe vakje in de HUD.
func _geheime_ster_gepakt(ster) -> void:
	if feedback:
		feedback.ster_gepakt()
	GameManager.save_level_secret(level)
	if star_display == null:
		return
	var scherm = ster.get_global_transform_with_canvas()
	var start_scale = scherm.get_scale().x * StarPickup.GROOTTE_GEHEIM / star_display.VAKJE_GEHEIM / star_display.get_global_transform_with_canvas().get_scale().x
	star_display.fly_in_geheim(scherm.origin, start_scale)


# Controle na het tekenen: een geheime ster moet in vrije lucht hangen, anders is hij niet te
# zien of te pakken (bijv. omdat er toch grond boven de trampoline zit). Grond onder de ster mag:
# bij TRAMPING-DAK staat de ster op het dak van een gebouw.
func _controleer_geheimen() -> void:
	for ster in geheimen:
		var cel = Vector2i(floori(ster.global_position.x / TILE), floori(ster.global_position.y / TILE))
		for dx in range(-2, 3):
			for dy in range(-2, 1):
				var check = cel + Vector2i(dx, dy)
				if tilemap.get_cell_source_id(check) != -1 or vulling.get_cell_source_id(check) != -1 \
						or spike_laag.get_cell_source_id(check) != -1 or solids.has(check):
					push_error("Level %d: geheime ster bij %s zit klem in de grond (TRAMPING past hier niet)" % [level, check])
					break

# ---------------------------------------------------------------------------------------------
func _paint() -> void:
	# Muren aan begin en eind MARGE rijen boven het hoogste punt (sprong haalt max ~7)
	var highest = 0
	for c in surface:
		highest = min(highest, surface[c])
	for cell in solids:
		highest = min(highest, cell.y)
	for c in walls:
		surface[c] = highest - MARGE
	# Grond loopt per kolom door tot MARGE rijen onder het laagste punt dat vanaf daar in beeld kan
	# komen (17 kolommen links en rechts). Dieper is nooit zichtbaar en kost alleen laadtijd.
	var cols = surface.keys()
	cols.sort()
	diepte = {}
	for c in cols:
		var laagste = surface[c]
		for k in range(c - ZICHT, c + ZICHT + 1):
			laagste = max(laagste, surface.get(k, laagste))
		diepte[c] = laagste + MARGE_ONDER
	# Kolommen: per kolom van de bovenkant tot de diepte. "Binnen" (geen botsing nodig) als de kolommen
	# links en rechts op die hoogte (en een rij erboven en eronder) ook grond zijn.
	for c in cols:
		var top = surface[c]
		var lo = max(surface.get(c - 1, 99999), top, surface.get(c + 1, 99999))
		var hi = min(diepte.get(c - 1, -99999), diepte[c], diepte.get(c + 1, -99999)) - 1
		for r in range(top, diepte[c]):
			var cell = Vector2i(c, r)
			solids.erase(cell)                    # niet dubbel tekenen in de lus hieronder
			var tile = FILL_TILES[posmod(c, 2) + posmod(r, 2) * 2]
			if r == top and not solids.has(cell + Vector2i.UP):
				tile = TOP_TILES[posmod(c, 2)]
			var binnen = r > lo and r < hi
			(vulling if binnen else tilemap).set_cell(cell, SOURCE, tile)
	# Losse grond (richels, torenvloeren, muren in torens): weinig tiles, gewone controle
	for cell in solids:
		var tile = FILL_TILES[posmod(cell.x, 2) + posmod(cell.y, 2) * 2]
		if not solids.has(cell + Vector2i.UP) and not (surface.has(cell.x) and cell.y - 1 >= surface[cell.x] and cell.y - 1 < diepte[cell.x]):
			tile = TOP_TILES[posmod(cell.x, 2)]
		tilemap.set_cell(cell, SOURCE, tile)
