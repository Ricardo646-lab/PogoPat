@tool
extends Node2D
class_name GebakkenVormen

# Vormen tekenen in EEN draw call.
#
# Waarom: met losse draw_line/draw_circle/draw_colored_polygon/draw_arc/draw_style_box wordt elke
# polygoon, elke cirkel en elke antialiased lijn een eigen draw call. Hier gaan alle vormen als
# driehoeken met een kleur per hoekpunt in een lijst, en die lijst wordt met een draw call getekend.
# Antialiasing doen we zelf: een randje van 1 px dat naar doorzichtig loopt (zachte_rand).
#
# Twee manieren om het te gebruiken:
#
# 1. Statisch (grond, achtergrond, spikes): zet vormen in `vormen` en roep bak() aan. Ze worden 1 keer
#    omgezet en daarna nooit meer (Godot houdt ze op de GPU).
#      ["rect",  Rect2, Color]
#      ["rrect", Rect2, Color, hoekstraal]
#      ["lijn",  van, naar, Color, dikte(, zachte_rand)]
#      ["poly",  PackedVector2Array, Color]
#      ["cirkel", midden, straal, Color(, zachte_rand)]
#      ["polylijn", PackedVector2Array, Color, dikte, zachte_rand]
#
# 2. Elk frame opnieuw (speler, HUD): maak een GebakkenVormen.Driehoeken, roep in _draw() dezelfde
#    functies aan als draw_* (rect, lijn, cirkel, ...) en sluit af met teken(get_canvas_item()).
#    draw_set_transform() werkt gewoon mee. Moet er tekst tussendoor (draw_string), roep dan eerst
#    teken() aan, zodat de volgorde klopt.

var vormen: Array = []
var _d := Driehoeken.new()


func bak() -> void:
	_d.leeg()
	for v in vormen:
		_d.vorm(v)
	vormen = []
	queue_redraw()


func _draw() -> void:
	_d.teken(get_canvas_item(), false)


class Driehoeken extends RefCounted:
	const HOEK_STAPPEN := 4      # punten per afgeronde hoek van een rrect
	const MAX_VERSTEK := 4.0     # scherpe hoeken in lijnen: niet verder uitsteken dan 4x de halve dikte

	var punten := PackedVector2Array()
	var kleuren := PackedColorArray()
	var indices := PackedInt32Array()

	func leeg() -> void:
		punten.clear()
		kleuren.clear()
		indices.clear()

	func is_leeg() -> bool:
		return indices.is_empty()

	# Teken alles wat erin zit op dit canvas item (in _draw) en maak de lijst daarna leeg.
	func teken(ci: RID, daarna_leeg: bool = true) -> void:
		if not indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(ci, indices, punten, kleuren)
		if daarna_leeg:
			leeg()

	# Een vorm uit een vormen-lijst (zie boven)
	func vorm(v: Array) -> void:
		match v[0]:
			"rect":
				rect(v[1], v[2])
			"rrect":
				rrect(v[1], v[2], float(v[3]))
			"lijn":
				lijn(v[1], v[2], v[3], float(v[4]), v.size() > 5 and bool(v[5]))
			"poly":
				poly(v[1], v[2])
			"cirkel":
				cirkel(v[1], float(v[2]), v[3], v.size() > 4 and bool(v[4]))
			"polylijn":
				polylijn(v[1], v[2], float(v[3]), bool(v[4]))

	# --- Vormen ---------------------------------------------------------------------------------

	func rect(r: Rect2, kleur: Color) -> void:
		r = r.abs()
		_waaier([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], kleur)

	# Afgeronde rechthoek, zoals een StyleBoxFlat met alleen een achtergrondkleur
	func rrect(r: Rect2, kleur: Color, straal: float, zachte_rand: bool = false) -> void:
		r = r.abs()
		straal = minf(straal, minf(r.size.x, r.size.y) * 0.5)
		if straal <= 0.5:
			rect(r, kleur)
			return
		var hoeken := [
			[Vector2(r.end.x - straal, r.position.y + straal), -PI / 2.0],
			[Vector2(r.end.x - straal, r.end.y - straal), 0.0],
			[Vector2(r.position.x + straal, r.end.y - straal), PI / 2.0],
			[Vector2(r.position.x + straal, r.position.y + straal), PI],
		]
		var pts := PackedVector2Array()
		for h in hoeken:
			for i in HOEK_STAPPEN + 1:
				var hoek: float = h[1] + (PI / 2.0) * float(i) / HOEK_STAPPEN
				pts.append(h[0] + Vector2(cos(hoek), sin(hoek)) * straal)
		_waaier(pts, kleur)
		if zachte_rand:
			_veer(pts, kleur)

	func lijn(a: Vector2, b: Vector2, kleur: Color, dikte: float, zachte_rand: bool = false) -> void:
		polylijn(PackedVector2Array([a, b]), kleur, dikte, zachte_rand)

	func poly(pts: PackedVector2Array, kleur: Color) -> void:
		if pts.size() < 3:
			return
		var tri := Geometry2D.triangulate_polygon(pts)
		if tri.is_empty():
			_waaier(pts, kleur)       # ongeldige vorm (bv. zichzelf snijdend): gewoon als waaier
			return
		var start := punten.size()
		punten.append_array(pts)
		for i in pts.size():
			kleuren.append(kleur)
		for i in tri:
			indices.append(start + i)

	func cirkel(m: Vector2, straal: float, kleur: Color, zachte_rand: bool = false) -> void:
		if straal <= 0.0:
			return
		var pts := _rondje(m, straal - (0.5 if zachte_rand else 0.0), _stappen(straal))
		_waaier(pts, kleur)
		if zachte_rand:
			_veer(pts, kleur)

	# Zoals draw_arc: een boog van hoek van tot hoek tot, met een dikte
	func boog(m: Vector2, straal: float, van: float, tot: float, aantal_punten: int, kleur: Color, dikte: float, zachte_rand: bool = false) -> void:
		var pts := PackedVector2Array()
		var n := maxi(aantal_punten, 2)
		for i in n:
			var hoek := lerpf(van, tot, float(i) / (n - 1))
			pts.append(m + Vector2(cos(hoek), sin(hoek)) * straal)
		polylijn(pts, kleur, dikte, zachte_rand)

	# Zoals draw_polyline: verstekhoeken (geen overlap, ook niet bij doorzichtige kleuren).
	# Is het eerste punt gelijk aan het laatste, dan is de lijn rondom gesloten.
	func polylijn(pts_in: PackedVector2Array, kleur: Color, dikte: float, zachte_rand: bool = false) -> void:
		var pts := PackedVector2Array()
		for p in pts_in:
			if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(p) > 0.0001:
				pts.append(p)
		var gesloten := pts.size() > 2 and pts[0].distance_squared_to(pts[pts.size() - 1]) < 0.01
		if gesloten:
			pts.remove_at(pts.size() - 1)
		var n := pts.size()
		if n < 2:
			return
		var half := maxf(dikte, 1.0) * 0.5
		var binnen := maxf(half - 0.5, 0.25) if zachte_rand else half   # tot hier volle kleur
		var buiten := half + 0.5                                          # tot hier zachte rand
		var leeg_kleur := Color(kleur, 0.0)

		# Per punt de richting waarin de rand verschuift (verstek tussen twee stukken)
		var verschuif := PackedVector2Array()
		for i in n:
			var heeft_in := gesloten or i > 0
			var heeft_uit := gesloten or i < n - 1
			var n_in := (pts[i] - pts[(i - 1 + n) % n]).normalized().orthogonal() if heeft_in else Vector2.ZERO
			var n_uit := (pts[(i + 1) % n] - pts[i]).normalized().orthogonal() if heeft_uit else Vector2.ZERO
			if not heeft_in:
				n_in = n_uit
			if not heeft_uit:
				n_uit = n_in
			var m := (n_in + n_uit)
			if m.length_squared() < 0.000001:
				m = n_in
			m = m.normalized()
			verschuif.append(m / maxf(m.dot(n_in), 1.0 / MAX_VERSTEK))

		# Hoekpunten: per punt 2 (of 4 met zachte rand) naast elkaar
		var start := punten.size()
		var per := 4 if zachte_rand else 2
		for i in n:
			var o := verschuif[i]
			if zachte_rand:
				punten.append_array(PackedVector2Array([pts[i] + o * buiten, pts[i] + o * binnen, pts[i] - o * binnen, pts[i] - o * buiten]))
				kleuren.append_array(PackedColorArray([leeg_kleur, kleur, kleur, leeg_kleur]))
			else:
				punten.append_array(PackedVector2Array([pts[i] + o * half, pts[i] - o * half]))
				kleuren.append_array(PackedColorArray([kleur, kleur]))
		var stukken := n if gesloten else n - 1
		for i in stukken:
			var a := start + i * per
			var b := start + ((i + 1) % n) * per
			for strook in per - 1:
				_vierhoek(a + strook, b + strook, b + strook + 1, a + strook + 1)
		# Zachte uiteinden (zoals Godot bij antialiased lijnen): 1 px voorbij het begin en het eind
		if zachte_rand and not gesloten:
			for kant in [[0, pts[0] - pts[1]], [n - 1, pts[n - 1] - pts[n - 2]]]:
				var eind: int = start + int(kant[0]) * per
				var uit: Vector2 = (kant[1] as Vector2).normalized()
				var kop := punten.size()
				for k in 4:
					punten.append(punten[eind + k] + uit)
					kleuren.append(leeg_kleur)
				for k in 3:
					_vierhoek(eind + k, eind + k + 1, kop + k + 1, kop + k)

	# --- Hulpjes --------------------------------------------------------------------------------

	func _stappen(straal: float) -> int:
		return clampi(int(straal * 1.2), 12, 64)

	func _rondje(m: Vector2, straal: float, n: int) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in n:
			var hoek := TAU * float(i) / n
			pts.append(m + Vector2(cos(hoek), sin(hoek)) * straal)
		return pts

	# Bolle vorm (punten in volgorde rondom): waaier van driehoeken vanuit het eerste punt
	func _waaier(pts, kleur: Color) -> void:
		var start := punten.size()
		for p in pts:
			punten.append(p)
			kleuren.append(kleur)
		for i in range(1, pts.size() - 1):
			indices.append(start)
			indices.append(start + i)
			indices.append(start + i + 1)

	# Zachte rand van 1 px rondom een bolle vorm (naar buiten toe)
	func _veer(pts: PackedVector2Array, kleur: Color) -> void:
		var n := pts.size()
		if n < 3:
			return
		var oppervlak := 0.0
		for i in n:
			oppervlak += pts[i].cross(pts[(i + 1) % n])
		var naar_buiten := 1.0 if oppervlak > 0.0 else -1.0   # y wijst omlaag: dan wijst orthogonal() naar buiten
		var start := punten.size()
		var leeg_kleur := Color(kleur, 0.0)
		for i in n:
			var n_in := (pts[i] - pts[(i - 1 + n) % n]).normalized().orthogonal()
			var n_uit := (pts[(i + 1) % n] - pts[i]).normalized().orthogonal()
			var m := (n_in + n_uit).normalized()
			m = m / maxf(m.dot(n_in), 1.0 / MAX_VERSTEK)
			punten.append(pts[i])
			kleuren.append(kleur)
			punten.append(pts[i] + m * naar_buiten)
			kleuren.append(leeg_kleur)
		for i in n:
			var a := start + i * 2
			var b := start + ((i + 1) % n) * 2
			_vierhoek(a, b, b + 1, a + 1)

	func _vierhoek(a: int, b: int, c: int, d: int) -> void:
		indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
