class_name Spikes
extends Node2D

# De spikes in de levels zijn getekend. De grijze tegel uit de tilesheet wordt niet meer getoond:
# elke punt is een donkere driehoek met een bijna zwarte rand en een rode punt met een pulserende
# gloed eromheen, zodat je meteen ziet dat je ze moet ontwijken.
#
# De botsing zit NIET in deze tekening maar in de onzichtbare SpikeCollision-laag ernaast
# (level_generator.gd, _spike()): die tegels leveren het driehoekige botsvlak en het
# "is_trap"-vlaggetje waar character_body_2d.gd op afgaat.
#
# Snel: alle punten worden 1 keer omgezet naar driehoeken (Scripts/gebakken_vormen.gd), verdeeld
# over stukken van STUK px breed. Elk stuk is 1 draw call en Godot tekent alleen de stukken die in
# beeld zijn. Alleen de alpha van de gloed-laag verandert per frame (geen queue_redraw per frame).

const Gebakken = preload("res://Scripts/gebakken_vormen.gd")

var kleuren: LevelKleuren

const TEGEL := 70.0             # grootte van een tegel (px), net als in level_generator.gd
const HALF_TEGEL := 35.0
const BREEDTE := 68.0           # breedte van de voet van een punt (2 px smaller dan de tegel)
const HOOGTE := 62.0            # hoogte van een punt
const MARGE := 3.0              # zoveel px binnen de tegel (links, rechts en onder)
const STUK := 1400.0            # breedte van een stuk (px) voor het culleren

const VLAK = Color("DF2254")
const LICHT = Color("FF6374")
const RAND = Color("982646")
const GLOED := Color(1.0, 0.18, 0.10)    # rood = gevaar
const VUUR := Color(1.0, 0.36, 0.12)     # heter
const HEET := Color(1.0, 0.80, 0.40)     # het puntje gloeit het felst

var cellen: Array[Vector2i] = []         # tegels met een spike (pixels = cel * TEGEL)
var _gloed: Node2D = null                # laag met alle gloed-stukken (alpha pulseert)
var _punten: Node2D = null               # laag met alle punt-stukken
var _t := 0.0
var _bouwen_gepland := false


func _ready() -> void:
	# Twee eigen tekenlagen: eerst de gloed, dan de punten erover. Deze node staat in de
	# niveau-boom boven de grond en achter de speler (level_generator.gd zet hem daar neer).
	_gloed = Node2D.new()
	_gloed.name = "Gloed"
	add_child(_gloed)
	_punten = Node2D.new()
	_punten.name = "Punten"
	add_child(_punten)
	if not cellen.is_empty():
		_plan_bouw()


# Wordt door level_generator.gd aangeroepen voor elke spike-tegel
func plaats(cel: Vector2i) -> void:
	cellen.append(cel)
	_plan_bouw()


# Alle spikes van een level komen in een keer binnen: bouw pas als ze er allemaal zijn.
func _plan_bouw() -> void:
	if _bouwen_gepland or _gloed == null:
		return
	_bouwen_gepland = true
	_bouw.call_deferred()


func _bouw() -> void:
	_bouwen_gepland = false
	for laag in [_gloed, _punten]:
		for kind in laag.get_children():
			kind.queue_free()
	var gloed_stukken := {}
	var punt_stukken := {}
	var tint: Color = kleuren.heat if kleuren else GLOED
	for cel in cellen:
		var sleutel := floori(cel.x * TEGEL / STUK)
		if not gloed_stukken.has(sleutel):
			gloed_stukken[sleutel] = _stuk(_gloed)
			punt_stukken[sleutel] = _stuk(_punten)
		var links_boven := Vector2(cel) * TEGEL
		gloed_vormen(gloed_stukken[sleutel].vormen, links_boven, tint)
		punt_vormen(punt_stukken[sleutel].vormen, links_boven, kleuren)
	for st in gloed_stukken.values() + punt_stukken.values():
		st.bak()


func _stuk(laag: Node2D) -> Node2D:
	var st = Gebakken.new()
	laag.add_child(st)
	return st


func _process(delta: float) -> void:
	if _gloed == null or Engine.is_editor_hint():
		return
	_t += delta
	# Rustig ademen: je oog gaat naar het gevaar zonder dat het gaat knipperen
	_gloed.modulate.a = 0.68 + sin(_t * 2.4) * 0.32


# De drie hoeken van een punt, in de tegel waarvan de linkerbovenhoek op cel_links_boven ligt
static func hoeken(cel_links_boven: Vector2) -> PackedVector2Array:
	var x := cel_links_boven.x + HALF_TEGEL
	var voet := cel_links_boven.y + TEGEL - MARGE
	return PackedVector2Array([
		Vector2(x - BREEDTE * 0.5, voet),
		Vector2(x, voet - HOOGTE),
		Vector2(x + BREEDTE * 0.5, voet),
	])


# De punt zelf: donkere driehoek, lichte linkerhelft, rode punt en een bijna zwarte rand
static func punt_vormen(vormen: Array, cel_links_boven: Vector2, pal: LevelKleuren = null) -> void:
	var h := hoeken(cel_links_boven)
	var links := h[0]
	var punt := h[1]
	var rechts := h[2]
	var midden := Vector2((links.x + rechts.x) * 0.5, links.y)
	var heat: Color = pal.heat if pal else GLOED

	vormen.append(["poly", h, (pal.spike if pal else VLAK)])                                              # de punt
	vormen.append(["poly", PackedVector2Array([links, punt, midden]), (pal.facet if pal else LICHT)])     # lichte kant
	# Rode gloed in de punt: dezelfde driehoek naar het puntje toe, steeds heter
	vormen.append(["poly", _krimp(h, punt, 0.88), Color(heat, 0.22)])
	vormen.append(["poly", _krimp(h, punt, 0.64), Color(heat, 0.45)])
	vormen.append(["poly", _krimp(h, punt, 0.42), Color(VUUR, 0.72)])
	vormen.append(["poly", _krimp(h, punt, 0.20), Color(HEET, 1.0)])
	# Hete snijkanten vlak binnen de zwarte rand: de punt zelf lijkt roodgloeiend
	vormen.append(["polylijn", _krimp(h, punt, 0.95), heat, 2.5, true])
	# Rand eromheen, ook langs de voet: hierdoor lees je de punten op elke achtergrond
	vormen.append(["polylijn", PackedVector2Array([links, punt, rechts, links]), (pal.edge if pal else RAND), 3.6, true])


# De gloed onder de punt: dezelfde driehoek een paar keer, steeds groter en zwakker
static func gloed_vormen(vormen: Array, cel_links_boven: Vector2, gloedkleur: Color = GLOED) -> void:
	var h := hoeken(cel_links_boven)
	var punt := h[1]
	var voet := Vector2((h[0].x + h[2].x) * 0.5, h[0].y)   # schalen om de voet: de punt groeit
	# De gloed zit strak om de punt heen; een rij spikes wordt zo een gloeiende zaagtand
	var schalen := [1.06, 1.16, 1.30]
	var dekkings := [0.40, 0.24, 0.12]
	for i in schalen.size():
		var pts := PackedVector2Array()
		for hoek in h:
			pts.append(voet + (hoek - voet) * float(schalen[i]))
		vormen.append(["poly", pts, Color(gloedkleur, float(dekkings[i]))])
	# Warme kern bij het hete puntje
	var heet := punt.lerp(voet, 0.28)
	vormen.append(["cirkel", heet, 14.0, Color(gloedkleur, 0.24)])
	vormen.append(["cirkel", heet, 8.0, Color(HEET, 0.30)])


# Dezelfde driehoek, geschaald naar het puntje toe (puntje blijft op zijn plek)
static func _krimp(h: PackedVector2Array, punt: Vector2, schaal: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for hoek in h:
		pts.append(punt + (hoek - punt) * schaal)
	return pts
