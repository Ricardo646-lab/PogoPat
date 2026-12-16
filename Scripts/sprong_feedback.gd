class_name SprongFeedback
extends Control

# Alle vormen gaan in een lijst driehoeken: 1 draw call (zie Scripts/gebakken_vormen.gd).
const GebakkenVormenScript = preload("res://Scripts/gebakken_vormen.gd")
var _d := GebakkenVormenScript.Driehoeken.new()

const INKT = Color("202452")
const DUUR = 1.42
const LETTER = 43
var volgende: String = ""
var speler: CharacterBody2D
var tijd: float = 0.0
var tekst: String = ""

func start(pat: CharacterBody2D) -> void:
	speler = pat
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	speler.mooie_landing.connect(_landing)
	resized.connect(queue_redraw)
	queue_redraw()

func _landing(flip: bool) -> void:
	if tekst == "SECRET!" and tijd > 0.0:
		if flip:
			volgende = "PERFECT FLIP!"
		return
	if flip:
		_roep("PERFECT FLIP!")
	else:
		_roep("PERFECT!")

func ster_gepakt() -> void:
	_roep("SECRET!")

func _roep(woord: String) -> void:
	tekst = woord
	tijd = DUUR
	queue_redraw()

func _process(delta: float) -> void:
	if tijd > 0:
		tijd = 0.0 if speler.is_dead else maxf(0,tijd-delta)
		if tijd <= 0.0 and volgende != "":
			if not speler.is_dead:
				_roep(volgende)
			volgende = ""
		queue_redraw()

func _draw() -> void:
	if speler == null:
		return
	var font: Font = ThemeDB.fallback_font
	if tijd <= 0:
		return
	var t: float = DUUR - tijd
	# Een vast punt onder het levelnummer blijft leesbaar tijdens de camerabeweging.
	var breed: float = ceilf(font.get_string_size(tekst,HORIZONTAL_ALIGNMENT_LEFT,-1,LETTER).x) + 10.0
	var pas: float = minf(1.0, size.x / ((breed + 86.0)*1.2))
	var schaal: float = pas * (1.0 - 0.72 * exp(-12.0*t) * cos(24.0*t))
	var dekking: float = smoothstep(0.0,0.28,tijd)
	var punt: Vector2 = Vector2(size.x * 0.5, maxf(160.0, size.y * 0.27) - 13.0*t)
	draw_set_transform(punt,-0.045,Vector2.ONE*schaal)
	var kleur: Color = Color("79F6FF") if tekst == "SECRET!" else Color("FFEA58")
	var begin: Vector2 = Vector2(-breed*0.5,13)
	draw_string_outline(font,begin+Vector2(0,5),tekst,HORIZONTAL_ALIGNMENT_CENTER,breed,LETTER,12,Color(INKT,dekking))
	draw_string_outline(font,begin,tekst,HORIZONTAL_ALIGNMENT_CENTER,breed,LETTER,10,Color(INKT,dekking))
	draw_string_outline(font,begin,tekst,HORIZONTAL_ALIGNMENT_CENTER,breed,LETTER,2,Color(kleur,dekking))
	draw_string(font,begin,tekst,HORIZONTAL_ALIGNMENT_CENTER,breed,LETTER,Color(kleur,dekking))
	for kant in [-1,1]:
		var p: Vector2 = Vector2((breed*0.5+17)*kant,-3)
		var r: float = 10 + 3*sin(t*9+kant)
		var ster: PackedVector2Array = PackedVector2Array()
		for i in 8:
			ster.append(p+Vector2.UP.rotated(i*PI/4+0.18*kant)*r*(1.0 if i%2 == 0 else 0.35))
		_d.poly(ster,Color(kleur,dekking))
		_d.polylijn(ster + PackedVector2Array([ster[0]]),Color(INKT,dekking),2.5,true)
	_d.teken(get_canvas_item())
