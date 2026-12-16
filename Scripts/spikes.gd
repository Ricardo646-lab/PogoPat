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
# Snel als de zaag (Scripts/Sawblade.gd): de punten worden 1 keer getekend en daarna nooit meer;
# alleen de alpha van de gloed-laag verandert per frame (geen queue_redraw per frame).

var kleuren: LevelKleuren

const TEGEL := 70.0             # grootte van een tegel (px), net als in level_generator.gd
const HALF_TEGEL := 35.0
const BREEDTE := 68.0           # breedte van de voet van een punt (2 px smaller dan de tegel)
const HOOGTE := 62.0            # hoogte van een punt
const MARGE := 3.0              # zoveel px binnen de tegel (links, rechts en onder)

const VLAK = Color("DF2254")
const LICHT = Color("FF6374")
const RAND = Color("982646")
const GLOED := Color(1.0, 0.18, 0.10)    # rood = gevaar
const VUUR := Color(1.0, 0.36, 0.12)     # heter
const HEET := Color(1.0, 0.80, 0.40)     # het puntje gloeit het felst

var cellen: Array[Vector2i] = []         # tegels met een spike (pixels = cel * TEGEL)
var _gloed: Node2D = null
var _t := 0.0


func _ready() -> void:
	# Twee eigen tekenlagen: eerst de gloed, dan de punten erover. Deze node staat in de
	# niveau-boom boven de grond en achter de speler (level_generator.gd zet hem daar neer).
	var gloed := Gloed.new()
	gloed.cellen = cellen
	if kleuren:
		gloed.tint = kleuren.heat
	add_child(gloed)
	var punten := Punten.new()
	punten.kleuren = kleuren
	punten.cellen = cellen
	add_child(punten)
	_gloed = gloed


# Wordt door level_generator.gd aangeroepen voor elke spike-tegel
func plaats(cel: Vector2i) -> void:
	cellen.append(cel)
	for laag in get_children():
		laag.queue_redraw()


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


# De punten zelf: donkere driehoek, lichte linkerhelft, rode punt en een bijna zwarte rand
class Punten extends Node2D:
	var kleuren: LevelKleuren
	var cellen: Array[Vector2i] = []

	func _draw() -> void:
		for cel in cellen:
			teken(self, Vector2(cel) * Spikes.TEGEL, kleuren)

	static func teken(ci: CanvasItem, cel_links_boven: Vector2, pal: LevelKleuren = null) -> void:
		var h := Spikes.hoeken(cel_links_boven)
		var links := h[0]
		var punt := h[1]
		var rechts := h[2]
		var midden := Vector2((links.x + rechts.x) * 0.5, links.y)

		ci.draw_colored_polygon(h, (pal.spike if pal else Spikes.VLAK))                                              # de punt
		ci.draw_colored_polygon(PackedVector2Array([links, punt, midden]), (pal.facet if pal else Spikes.LICHT))     # lichte kant
		# Rode gloed in de punt: dezelfde driehoek naar het puntje toe, steeds heter
		_laag(ci, punt, h, 0.88, (pal.heat if pal else Spikes.GLOED), 0.22)
		_laag(ci, punt, h, 0.64, (pal.heat if pal else Spikes.GLOED), 0.45)
		_laag(ci, punt, h, 0.42, Spikes.VUUR, 0.72)
		_laag(ci, punt, h, 0.20, Spikes.HEET, 1.0)
		# Hete snijkanten vlak binnen de zwarte rand: de punt zelf lijkt roodgloeiend
		ci.draw_polyline(_krimp(h, punt, 0.95), (pal.heat if pal else Spikes.GLOED), 2.5, true)
		# Rand eromheen, ook langs de voet: hierdoor lees je de punten op elke achtergrond
		ci.draw_polyline(PackedVector2Array([links, punt, rechts, links]), (pal.edge if pal else Spikes.RAND), 3.6, true)

	# Driehoek naar het puntje toe geschaald (blijft binnen de punt zelf)
	static func _laag(ci: CanvasItem, punt: Vector2, h: PackedVector2Array, schaal: float, kleur: Color, dekking: float) -> void:
		ci.draw_colored_polygon(_krimp(h, punt, schaal), Color(kleur, dekking))

	# Dezelfde driehoek, geschaald naar het puntje toe (puntje blijft op zijn plek)
	static func _krimp(h: PackedVector2Array, punt: Vector2, schaal: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for hoek in h:
			pts.append(punt + (hoek - punt) * schaal)
		return pts


# De gloed onder de punten: dezelfde driehoek een paar keer, steeds groter en zwakker
class Gloed extends Node2D:
	var tint: Color = Spikes.GLOED
	var cellen: Array[Vector2i] = []

	func _draw() -> void:
		for cel in cellen:
			teken(self, Vector2(cel) * Spikes.TEGEL, tint)

	static func teken(ci: CanvasItem, cel_links_boven: Vector2, gloedkleur: Color = Spikes.GLOED) -> void:
		var h := Spikes.hoeken(cel_links_boven)
		var punt := h[1]
		var voet := Vector2((h[0].x + h[2].x) * 0.5, h[0].y)   # schalen om de voet: de punt groeit
		# De gloed zit strak om de punt heen; een rij spikes wordt zo een gloeiende zaagtand
		var schalen := [1.06, 1.16, 1.30]
		var dekkings := [0.40, 0.24, 0.12]
		for i in schalen.size():
			var pts := PackedVector2Array()
			for hoek in h:
				pts.append(voet + (hoek - voet) * float(schalen[i]))
			ci.draw_colored_polygon(pts, Color(gloedkleur, float(dekkings[i])))
		# Warme kern bij het hete puntje
		var heet := punt.lerp(voet, 0.28)
		ci.draw_circle(heet, 14.0, Color(gloedkleur, 0.24))
		ci.draw_circle(heet, 8.0, Color(Spikes.HEET, 0.30))
