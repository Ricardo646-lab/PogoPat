class_name FinishVaandel
extends Node2D

# De oorsprong staat op de finishstreep. Het doek blijft rechts van de aanvliegroute.
#
# Het doek wappert, dus de vormen worden elk frame opnieuw opgebouwd. Ze gaan als een lijst
# driehoeken naar een GebakkenVormen-kind: zo is de hele vlag 1 draw call in plaats van ~60.
const Gebakken = preload("res://Scripts/gebakken_vormen.gd")
const INKT = Color("263461")
const GOUD = Color("FFCE32")
const MINT = Color("16D59C")
const PAAL = -312.0
const STAPPEN = 40
var tijd: float = 0.0
var _beeld: Node2D
var v: Array = []   # de vormen van dit frame

func _ready() -> void:
	z_index = -1
	_beeld = Gebakken.new()
	add_child(_beeld)
	_teken()

func _process(delta: float) -> void:
	tijd += delta
	_teken()

func _doek() -> void:
	var rand: PackedVector2Array = PackedVector2Array()
	var boven: PackedVector2Array = PackedVector2Array()
	var onder: PackedVector2Array = PackedVector2Array()
	var hoogte: float = 124.0
	var wind: float = tijd * 5.3
	for i in STAPPEN + 1:
		var f: float = float(i) / STAPPEN
		var golf: float = sin(6.6*f-wind)*27.0 + 5.0*sin(12.0*f-wind*1.6)
		var p: Vector2 = Vector2(4.0+f*(210.0+9.0*sin(wind)),PAAL+21.0+golf*f-9.0*f)
		boven.append(p)
		onder.append(p+Vector2(0,hoogte))
	rand.append_array(boven)
	for i in range(STAPPEN,-1,-1):
		rand.append(onder[i])
	v.append(["poly",rand,MINT])
	# Twee rijen finishblokken volgen dezelfde golf als het doek.
	for i in 10:
		var k: int = i*4
		for rij in 2:
			var blok: PackedVector2Array = PackedVector2Array()
			for j in 5:
				blok.append(onder[k+j]-Vector2(0,42-rij*21))
			for j in range(4,-1,-1):
				blok.append(onder[k+j]-Vector2(0,21-rij*21))
			v.append(["poly",blok,INKT if (i+rij)%2 == 0 else Color.WHITE])
	rand.append(rand[0])
	v.append(["polylijn",rand,INKT,7.0,true])
	v.append(["polylijn",boven,Color("86FFE1"),3.0,true])
	# Het vinkje volgt de golf in het midden.
	var m: Vector2 = boven[20]+Vector2(0,40)
	var vink: PackedVector2Array = PackedVector2Array([m+Vector2(-24,0),m+Vector2(-7,16),m+Vector2(25,-16)])
	v.append(["polylijn",vink,Color.WHITE,13.0,true])
	for punt in vink:
		v.append(["cirkel",punt,6.5,Color.WHITE])

func _ster(p: Vector2, straal: float, aantal: int, hoek: float, kleur: Color) -> void:
	var punten: PackedVector2Array = PackedVector2Array()
	for i in aantal*2:
		var maat: float = straal if i%2 == 0 else straal*(0.54 if aantal == 5 else 0.28)
		punten.append(p + Vector2.UP.rotated(hoek+PI*i/aantal)*maat)
	v.append(["poly",punten,kleur])
	if aantal == 5:
		punten.append(punten[0])
		v.append(["polylijn",punten,INKT,6.0,true])
		v.append(["cirkel",p+Vector2(-6,-7),5.0,Color("FFFBD3")])

func _teken() -> void:
	v = []
	var top: Vector2 = Vector2(0,PAAL)
	var puls: float = sin(tijd*4.2)
	for i in 4:
		v.append(["cirkel",top,48+13*i+5*puls,Color(GOUD,0.09)])
	_doek()
	v.append(["lijn",Vector2.ZERO,top,INKT,20.0,true])
	v.append(["lijn",Vector2.ZERO,top,GOUD,10.0,true])
	v.append(["lijn",Vector2(-3,0),top+Vector2(-3,0),Color("FFF2AB"),3.0,true])
	v.append(["rrect",Rect2(-34,-23,68,23),INKT,10.0])
	v.append(["lijn",Vector2(-23,-15),Vector2(23,-15),MINT,6.0,true])
	_ster(top,37+4*puls,5,0.13*puls,GOUD)
	for i in 6:
		var f: float = fposmod(tijd*0.68+i/6.0,1.0)
		var p: Vector2 = Vector2(232-55*i,-181-210*f)
		if i == 4:
			p.x = 54
		var r: float = sin(PI*f)*13.0
		if r > 1:
			_ster(p,r,4,f*0.8,GOUD if i%2 else Color.WHITE)
	_beeld.vormen = v
	_beeld.bak()
