class_name VlagHulp
extends Control

signal plaats()
const INKT = Color("26365D")
const GROEN = Color("15CA86")
const DUUR = 1.85
var mobiel: bool = false
var tijd: float = 0.0
var limiet: int = 3
var gebruikt: int = 0
var begonnen: bool = false
var puls: float = 0.0
var fout: bool = false
var toets: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	toets.set_corner_radius_all(13)
	toets.bg_color = Color.WHITE
	mobiel = GameManager.is_mobile()
	GameManager.touch_status_gewijzigd.connect(_wissel)

func _wissel(aan: bool) -> void:
	mobiel = aan
	tijd = 0.0
	queue_redraw()

func _maat() -> float:
	return minf(size.x, size.y) / 648.0

func centrum() -> Vector2:
	var s: float = _maat()
	return Vector2(size.x - 123*s, size.y - 302*s) if mobiel else Vector2(size.x / 2, size.y - 97*s)

func _input(event: InputEvent) -> void:
	if not mobiel and begonnen and visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var groot: bool = tijd < 2 * DUUR and gebruikt == 0
		var vak: Rect2 = Rect2(-136,-76,272,119) if groot else Rect2(-64,-24,128,48)
		if vak.has_point((event.position - centrum()) / _maat()):
			get_viewport().set_input_as_handled()
			plaats.emit()
	elif event is InputEventScreenTouch and event.pressed and not event.canceled:
		if begonnen and visible and mobiel and event.position.distance_to(centrum()) <= 62 * _maat():
			get_viewport().set_input_as_handled()
			plaats.emit()

func reactie(aantal: int) -> void:
	fout = aantal == gebruikt
	gebruikt = aantal
	puls = 0.42
	if not fout:
		tijd = 2 * DUUR
	queue_redraw()

func _process(delta: float) -> void:
	if not begonnen or not visible:
		return
	if tijd < 2 * DUUR or puls > 0:
		tijd += delta
		puls = maxf(0, puls - delta)
		queue_redraw()

func _vlag(p: Vector2, groei: float) -> void:
	var top: Vector2 = p - Vector2(0, 43 * groei)
	draw_line(p, top, INKT, 5, true)
	draw_circle(top, 4, INKT, true, -1, true)
	if groei > 0.01:
		draw_colored_polygon(PackedVector2Array([top+Vector2(2,2)*groei,top+Vector2(33,6)*groei,top+Vector2(26,15)*groei,top+Vector2(33,24)*groei,top+Vector2(2,21)*groei]), GROEN)
	draw_line(p-Vector2(9,0),p+Vector2(10,0),INKT,5,true)

func _hand(p: Vector2) -> void:
	for rand in [4.0,0.0]:
		var tint: Color = INKT if rand > 0 else Color.WHITE
		draw_circle(p+Vector2(12,30),17+rand,tint,true,-1,true)
		for i in 4:
			var v: Vector2 = p+Vector2(i*8,0 if i == 0 else 13+i*2)
			draw_line(v,v+Vector2(0,28 if i == 0 else 11),tint,10+rand*2,true)
			draw_circle(v,5+rand,tint,true,-1,true)

func _draw() -> void:
	if not begonnen:
		return
	var demo: bool = tijd < 2 * DUUR and gebruikt == 0
	var klein: bool = not demo and not mobiel
	var f: float = fmod(tijd, DUUR)
	var druk: float = smoothstep(0.12,0.48,f)*(1.0-smoothstep(0.57,0.82,f)) if demo else 0.0
	var s: float = _maat()
	var basis: Vector2 = centrum()
	if fout and puls > 0:
		basis.x += 8*sin(puls*47)*s
	draw_set_transform(basis,0,Vector2.ONE*s)
	if demo:
		var x: float = -142 if mobiel else -136
		var y: float = -95 if mobiel else -76
		var breed: float = 256 if mobiel else 272
		draw_style_box(toets,Rect2(x,y,breed,33))
		draw_string(ThemeDB.fallback_font, Vector2(x,y+23), "Tap to place a checkpoint" if mobiel else "Click or press C to place a checkpoint", HORIZONTAL_ALIGNMENT_CENTER,breed,17 if mobiel else 14,INKT)
	var kleur: Color = Color("FF5575") if fout and puls > 0 else INKT
	if klein:
		draw_style_box(toets, Rect2(-64,-24,128,48))
		draw_string(ThemeDB.fallback_font,Vector2(-55,8),"C",HORIZONTAL_ALIGNMENT_CENTER,25,22,kleur)
		_vlag(Vector2(-20,14),0.68)
	elif mobiel:
		draw_circle(Vector2.ZERO,51,kleur,true,-1,true)
		draw_circle(Vector2.ZERO,46-4*druk,Color.WHITE,true,-1,true)
		_vlag(Vector2(-12,13),1)
	else:
		draw_style_box(toets,Rect2(-119,-37,238,79))
		draw_rect(Rect2(-92,-19,47,45),kleur)
		draw_rect(Rect2(-89,-23+7*druk,41,39),Color("80E5FF"))
		draw_string(ThemeDB.fallback_font,Vector2(-89,7+7*druk),"C",HORIZONTAL_ALIGNMENT_CENTER,41,29,INKT)
		draw_polyline(PackedVector2Array([Vector2(-14,-10),Vector2(-3,1),Vector2(-14,12)]),INKT,5,true)
		_vlag(Vector2(49,17),smoothstep(0.44,0.79,f) if demo else 1.0)
	for i in limiet:
		var pos: Vector2 = Vector2((i-(limiet-1)*0.5)*15,0)
		pos += Vector2(30,0) if klein else Vector2(0 if mobiel else 61,28)
		draw_circle(pos,5,GROEN if i < limiet-gebruikt else Color("C1C9DA"),true,-1,true)
	if demo and f < 1.24:
		var doel: Vector2 = Vector2(9,1) if mobiel else Vector2(-54,8)
		var r: float = (f-0.44)/0.42
		if r > 0 and r < 1:
			draw_circle(doel,12+29*r,Color(GROEN,1-r),false,5,true)
		_hand(doel+Vector2(16,26)*(1-druk))
	if mobiel and demo and f > 0.44:
		_vlag(Vector2(-106,17),smoothstep(0.44,0.8,f))
