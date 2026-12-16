class_name FinishVaandel
extends Node2D

# De oorsprong staat op de finishstreep. Het doek blijft rechts van de aanvliegroute.
const INKT = Color("263461")
const GOUD = Color("FFCE32")
const MINT = Color("16D59C")
const PAAL = -312.0
const STAPPEN = 40
var tijd: float = 0.0
var voet: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	z_index = -1
	voet.bg_color = INKT
	voet.set_corner_radius_all(10)

func _process(delta: float) -> void:
	tijd += delta
	queue_redraw()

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
	draw_colored_polygon(rand,MINT)
	# Twee rijen finishblokken volgen dezelfde golf als het doek.
	for i in 10:
		var k: int = i*4
		for rij in 2:
			var blok: PackedVector2Array = PackedVector2Array()
			for j in 5:
				blok.append(onder[k+j]-Vector2(0,42-rij*21))
			for j in range(4,-1,-1):
				blok.append(onder[k+j]-Vector2(0,21-rij*21))
			draw_colored_polygon(blok,INKT if (i+rij)%2 == 0 else Color.WHITE)
	rand.append(rand[0])
	draw_polyline(rand,INKT,7.0,true)
	draw_polyline(boven,Color("86FFE1"),3.0,true)
	# Het vinkje volgt de golf in het midden.
	var m: Vector2 = boven[20]+Vector2(0,40)
	var vink: PackedVector2Array = PackedVector2Array([m+Vector2(-24,0),m+Vector2(-7,16),m+Vector2(25,-16)])
	draw_polyline(vink,Color.WHITE,13,true)
	for punt in vink:
		draw_circle(punt,6.5,Color.WHITE,true,-1,true)

func _ster(p: Vector2, straal: float, aantal: int, hoek: float, kleur: Color) -> void:
	var punten: PackedVector2Array = PackedVector2Array()
	for i in aantal*2:
		var maat: float = straal if i%2 == 0 else straal*(0.54 if aantal == 5 else 0.28)
		punten.append(p + Vector2.UP.rotated(hoek+PI*i/aantal)*maat)
	draw_colored_polygon(punten,kleur)
	if aantal == 5:
		punten.append(punten[0])
		draw_polyline(punten,INKT,6,true)
		draw_circle(p+Vector2(-6,-7),5,Color("FFFBD3"),true,-1,true)

func _draw() -> void:
	var top: Vector2 = Vector2(0,PAAL)
	var puls: float = sin(tijd*4.2)
	for i in 4:
		draw_circle(top,48+13*i+5*puls,Color(GOUD,0.09),true,-1,true)
	_doek()
	draw_line(Vector2.ZERO,top,INKT,20,true)
	draw_line(Vector2.ZERO,top,GOUD,10,true)
	draw_line(Vector2(-3,0),top+Vector2(-3,0),Color("FFF2AB"),3,true)
	draw_style_box(voet,Rect2(-34,-23,68,23))
	draw_line(Vector2(-23,-15),Vector2(23,-15),MINT,6,true)
	_ster(top,37+4*puls,5,0.13*puls,GOUD)
	for i in 6:
		var f: float = fposmod(tijd*0.68+i/6.0,1.0)
		var p: Vector2 = Vector2(232-55*i,-181-210*f)
		if i == 4:
			p.x = 54
		var r: float = sin(PI*f)*13.0
		if r > 1:
			_ster(p,r,4,f*0.8,GOUD if i%2 else Color.WHITE)
