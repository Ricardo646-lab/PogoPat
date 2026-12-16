extends Node2D
class_name Terrein

# Alleen de echte landingsvlakken krijgen een lichte bovenrand.
const Achtergrond = preload("res://Scripts/construction_background.gd")

const TEGEL := 70.0
const STUK := 1400.0         # breedte van een stuk (px) voor het culleren
const GLANS_H := 5.0         # glimmend streepje helemaal bovenop
const RAND_H := 16.0         # de lichte rand waar je op landt
const SCHADUW_H := 5.0       # donker randje onder de lichte rand: geeft de plaat diepte
const DIEP_RIJEN := 4        # vanaf zoveel rijen onder de bovenkant wordt de plaat een tint dieper


class Stuk extends Node2D:
	var vormen: Array = []
	func _draw() -> void:
		for v in vormen:
			match v[0]:
				"rect": draw_rect(v[1], v[2])
				"glas": draw_style_box(v[2], v[1])
				"lijn": draw_line(v[1], v[2], v[3], v[4])
				"poly": draw_colored_polygon(v[1], v[2])


var vormen: Array = []

# Kleuren (gevuld in bouw(), allemaal tinten van dezelfde kleur per wereld)
var kleur: Color          # de plaat zelf
var kleur_glans: Color    # het glimmende streepje bovenop
var kleur_rand: Color     # de lichte rand: hier land je op
var kleur_schaduw: Color  # het donkere randje eronder
var kleur_diep: Color     # dieper in de grond
var geel: Color
var zwart: Color
var groen: Color


# cfg: level, surface (kolom -> bovenste rij), diepte (kolom -> rij eronder), solids (Dictionary van
# Vector2i), muren (Array van kolommen), finish_kolommen (Array), finish_rij (int), borden (Array),
# palet ({} = originele kleuren)
func bouw(cfg: Dictionary) -> void:
	var pal: Dictionary = Achtergrond.palet_voor(int(cfg.level), cfg.palet)
	kleur = pal.vast
	kleur_glans = pal.vast.lightened(0.79)
	kleur_rand = pal.vast.lightened(0.38)
	kleur_schaduw = pal.vast.lerp(Color("222658"), 0.36)
	kleur_diep = pal.vast.lerp(Color("29265F"), 0.20)
	geel = Color(0.97, 0.79, 0.20)
	zwart = Color(0.16, 0.15, 0.17)
	groen = Color(0.34, 0.70, 0.38)
	z_index = -2

	var surface: Dictionary = cfg.surface
	var diepte: Dictionary = cfg.diepte
	for c in surface.keys():
		_kolom(int(c), int(surface[c]), int(diepte.get(c, int(surface[c]) + 1)))

	# Verticale lagen zonder valse opstapjes.
	for c in cfg.muren:
		var kant: int = 1 if c < 0 else -1
		if cfg.muren.has(c + kant):
			continue
		var grens: float = (c + (1 if kant == 1 else 0)) * TEGEL
		var top: float = surface[c] * TEGEL
		var hoogte: float = surface[c + kant] * TEGEL - top
		for i in 4:
			var breed: float = [490.0, 214.0, 72.0, 14.0][i]
			var tint: Color = [kleur, kleur.lightened(0.07), kleur.lightened(0.16), kleur_schaduw][i]
			vormen.append(["rect", Rect2(grens - (breed if kant == 1 else 0.0), top, breed, hoogte), tint])

	# Losse stukken grond: richels, torenvloeren en het gebouw van TRAMPING-DAK
	var solids: Dictionary = cfg.solids
	for cell in solids:
		if not cfg.veer_vakken.has(cell):
			_stuk(cell, solids)

	_gevels(surface, solids, cfg.muren, cfg.level)

	# Gele finishstreep over de bovenkant van het finishgebied
	for c in cfg.finish_kolommen:
		_streep(int(c), int(cfg.finish_rij))

	# Groene pijlborden (stonden als tegels in torens en schachten)
	for bord in cfg.borden:
		_bord(bord.cel, bool(bord.rechts))

	verdeel()


# Verdiepingen binnen de muren; nooit versiering op de landingsrand.
func _gevels(vloer: Dictionary, los: Dictionary, muren: Array, niveau: int) -> void:
	var c: int = 0
	while vloer.has(c) and not muren.has(c):
		var begin: int = c
		while vloer.get(c) == vloer[begin] and not muren.has(c):
			c += 1
		var breed: float = (c - begin) * TEGEL
		var y: float = vloer[begin] * TEGEL
		if breed < 140:
			continue
		var x: float = begin * TEGEL
		vormen.append(["rect", Rect2(x+breed-19,y+21,19,570),Color(kleur_schaduw,0.43)])
		for i in maxi(1, floori(breed / 330)):
			var midden: float = x + (i+0.5)*breed / maxi(1, floori(breed / 330))
			var variant_nr: int = 0 if niveau == 5 else posmod(begin + niveau, 3)
			if breed >= 500 and (i + variant_nr) % 3 == 1:
				_steiger(Vector2(midden,y+45),3)
			else:
				for rij in (2 if variant_nr == 2 else 3):
					var pos: Vector2 = Vector2(midden-6,y+96+rij*158)
					if variant_nr == 1 and breed >= 290:
						_raam(pos-Vector2(56,0),92)
						_raam(pos+Vector2(56,0),92)
					else:
						_raam(pos,minf(158,breed*0.52))
	# De hoge zijwand en de toren boven de trampoline.
	_steiger(Vector2(-126,-850),6)
	_steiger(Vector2(c*TEGEL+126,vloer[c-1]*TEGEL-850),6)
	for cel: Vector2i in los:
		if los.has(cel+Vector2i.UP) or los.has(cel+Vector2i.LEFT) or not los.has(cel+Vector2i(5,9)):
			continue
		# Alleen een gesloten gevel; nooit over de open vloeren in een toren.
		var dicht: bool = true
		for dx in 6:
			for dy in 11:
				if not los.has(cel+Vector2i(dx,dy)):
					dicht = false
		if not dicht:
			continue
		var hoek: Vector2 = Vector2(cel)*TEGEL
		# Bij de voorbeeldroute wijst een dubbele pijl langs de muur naar het geheime dak.
		if niveau == 5:
			var bodem: Vector2i = cel
			while los.has(bodem+Vector2i.DOWN):
				bodem += Vector2i.DOWN
			for h in [48,82]:
				var punt: Vector2 = Vector2(bodem)*TEGEL+Vector2(94,TEGEL-h)
				for richting in [-1,1]:
					vormen.append(["lijn",punt,punt+Vector2(richting*32,22),kleur_glans,10.0])
		_steiger(hoek+Vector2(98,60),5)
		for rij in 4:
			_raam(hoek+Vector2(286,122+rij*158),156)

func _raam(m: Vector2, breed: float) -> void:
	var glas: Color = kleur.lerp(Color("96EFFF"),0.52)
	var vak: Rect2 = Rect2(m-Vector2(breed/2,36),Vector2(breed,72))
	for i in 2:
		var stijl: StyleBoxFlat = StyleBoxFlat.new()
		stijl.set_corner_radius_all(13-i*4)
		stijl.bg_color = kleur_schaduw if i == 0 else glas
		vormen.append(["glas",vak.grow(-6*i),stijl])
	var glans: Color = Color(1,1,1,0.22)
	var a: Vector2 = m+Vector2(-breed*0.14,-29)
	vormen.append(["poly",PackedVector2Array([a,a+Vector2(17,0),a+Vector2(-1,58),a+Vector2(-18,58)]),glans])
	vormen.append(["rect",Rect2(m.x+breed*0.14,m.y-32,6,64),kleur_schaduw])

func _steiger(p: Vector2, aantal: int) -> void:
	var staal: Color = kleur.lerp(Color("A3D9FF"),0.44)
	for kant in [-1,1]:
		var a: Vector2 = p+Vector2(kant*63,0)
		vormen.append(["lijn",a,a+Vector2(0,132*aantal),staal,9.0])
	for i in aantal:
		var m: Vector2 = p+Vector2(0,132*i)
		for kant in [-1,1]:
			vormen.append(["lijn",m+Vector2(kant*61,4),m+Vector2(-kant*61,128),staal,6.0])
			vormen.append(["rect",Rect2(m.x+kant*63-9,m.y-6,18,14),kleur.lerp(geel,0.72)])

func _kolom(c: int, top: int, bodem: int) -> void:
	var y0 := float(top) * TEGEL
	var y1 := maxf(float(bodem) * TEGEL, y0 + TEGEL)
	_plaat(float(c) * TEGEL, y0, y1)


# De plaat: glans, lichte rand, donker randje, de plaat zelf en dieper een tint donkerder
func _plaat(x0: float, y0: float, y1: float) -> void:
	var kop := RAND_H + SCHADUW_H
	var diep := minf(y1, y0 + kop + DIEP_RIJEN * TEGEL)
	vormen.append(["rect", Rect2(x0, y0, TEGEL, GLANS_H), kleur_glans])
	vormen.append(["rect", Rect2(x0, y0 + GLANS_H, TEGEL, RAND_H - GLANS_H), kleur_rand])
	vormen.append(["rect", Rect2(x0, y0 + RAND_H, TEGEL, SCHADUW_H), kleur_schaduw])
	if diep > y0 + kop:
		vormen.append(["rect", Rect2(x0, y0 + kop, TEGEL, diep - y0 - kop), kleur])
	if y1 > diep:
		vormen.append(["rect", Rect2(x0, diep, TEGEL, y1 - diep), kleur_diep])


# Losse stukken grond: richels, torenvloeren en het gebouw van TRAMPING-DAK
func _stuk(cell: Vector2i, solids: Dictionary) -> void:
	var x0 := float(cell.x) * TEGEL
	var y0 := float(cell.y) * TEGEL
	if solids.has(cell + Vector2i.UP):
		# Binnenkant van een blok: alleen de plaat (met een donkere onderkant als er niets onder zit)
		vormen.append(["rect", Rect2(x0, y0, TEGEL, TEGEL), kleur])
		if not solids.has(cell + Vector2i.DOWN):
			vormen.append(["rect", Rect2(x0, y0 + TEGEL - SCHADUW_H, TEGEL, SCHADUW_H), kleur_schaduw])
		return
	# Bovenkant: precies hetzelfde als de grond, zodat alles wat je kunt aanraken er hetzelfde uitziet
	_plaat(x0, y0, y0 + TEGEL)


# Geel-zwarte streep: hier telt de finish
func _streep(c: int, rij: int) -> void:
	var x0 := float(c) * TEGEL
	var y0 := float(rij) * TEGEL
	var n := 5
	var bw := TEGEL / n
	for i in n:
		vormen.append(["rect", Rect2(x0 + i * bw, y0 + 1.0, bw, 15.0), geel if (c + i) % 2 == 0 else zwart])


# Groen pijlbord: de oude tegel stond als blok van 2x2 tegels in een toren of schacht (cel = linksonder)
func _bord(cel: Vector2i, rechts: bool) -> void:
	var x0 := float(cel.x) * TEGEL
	var y0 := float(cel.y - 1) * TEGEL
	var midden := Vector2(x0 + TEGEL, y0 + 57.0)
	vormen.append(["rect", Rect2(midden.x - 4.0, y0 + 78.0, 8.0, 62.0), zwart])                  # paal
	vormen.append(["rect", Rect2(x0 + 6.0, y0 + 28.0, TEGEL * 2.0 - 12.0, 58.0), zwart])        # bord
	vormen.append(["rect", Rect2(x0 + 11.0, y0 + 33.0, TEGEL * 2.0 - 22.0, 48.0), groen])
	var d := 1.0 if rechts else -1.0
	vormen.append(["poly", PackedVector2Array([
		Vector2(midden.x + d * 30.0, midden.y),
		Vector2(midden.x - d * 16.0, midden.y - 18.0),
		Vector2(midden.x - d * 16.0, midden.y + 18.0),
	]), Color(1, 1, 1, 0.94)])


func verdeel() -> void:
	var stukken := {}
	for v in vormen:
		var links: float
		var breed: float
		match v[0]:
			"rect", "glas":
				links = v[1].position.x
				breed = v[1].size.x
			"lijn":
				links = minf(v[1].x, v[2].x)
				breed = absf(v[2].x - v[1].x)
			_:
				links = v[1][0].x
				breed = 0.0
		var sleutel: String = "breed" if breed > STUK else str(floori(links / STUK))
		if not stukken.has(sleutel):
			var st = Stuk.new()
			add_child(st)
			stukken[sleutel] = st
		stukken[sleutel].vormen.append(v)
	vormen = []
