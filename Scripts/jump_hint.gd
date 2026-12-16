extends Control

# TutorialHint (jump_hint.gd): een hologram-kaartje dat in level 1 en 2 zichtbaar blijft
# en om en om voordoet hoe je beweegt (MOVE) en opgeladen springt (JUMP), ook als de
# speler de acties al een keer (per ongeluk) heeft uitgevoerd.
# Alles wordt in code getekend (geen plaatjes). Plaats deze Control onder CanvasLayer/HUD.

enum Stage { MOVE, JUMP }

@export var max_level: int = 2
@export var start_delay: float = 0.3
## Zet aan om de hint in elk level te testen, los van max_level en start_delay.
@export var test_mode: bool = false

@export_group("Level 1 (Op gebouw onder finish)")
@export var level1_offset_from_finish: Vector2 = Vector2(-160.0, 84.0):
	set(v):
		level1_offset_from_finish = v
		queue_redraw()
@export var level1_world_size: Vector2 = Vector2(660.0, 410.0):
	set(v):
		level1_world_size = v
		queue_redraw()

@export_group("Level 2 (Bovenin scherm, wisselt halverwege)")
## Voortgang tussen start en finish (0.0 - 1.0) waarop de kaart van rechtsboven naar linksboven wisselt
@export_range(0.1, 0.9, 0.02) var level2_switch_progress: float = 0.42
@export_range(0.6, 1.4, 0.05) var level2_card_scale: float = 1.0:
	set(v):
		level2_card_scale = v
		queue_redraw()
## Afstand vanaf de bovenkant van het scherm (als deel van de schermhoogte, onder de knoppen/sterren)
@export_range(0.12, 0.30, 0.005) var level2_top_ratio: float = 0.165:
	set(v):
		level2_top_ratio = v
		queue_redraw()

@export_group("Teksten")
@export var move_text: String = "MOVE"
@export var key_text: String = "SPACE"
@export var hold_text: String = "HOLD"
@export var release_text: String = "RELEASE!"

# --- Tijdlijn Move-demo (seconden) ---
const M_FADE_IN = 0.35
const M_RIGHT_START = 0.45
const M_RIGHT_DUR = 1.55
const M_LEFT_START = 2.25
const M_LEFT_DUR = 1.55
const M_END_FADE = 0.4
const M_TOTAL = 4.2

# --- Tijdlijn Jump-demo (seconden) ---
const T_FADE_IN = 0.35
const T_PRESS = 0.6        # hier begint de hand te drukken en laadt het hologram op
const T_CHARGE = 1.1       # zo lang houdt hij vast
const T_AIR = 1.0          # vliegtijd van de sprong
const T_REST = 1.0         # blijft even staan op de richel
const T_END_FADE = 0.4
const LEAN_DEG = 14.0      # hoe ver het hologram leunt (richten)
const LEDGE = 0.16         # hoogte van de richel (deel van de kaarthoogte)
const APEX = 0.20          # extra hoogte van de boog boven de richel (deel van de kaarthoogte)

var player = null
var finish_flag: Node2D = null
var active_timer := 0.0
var move_hold_time := 0.0
var spawn_x := 0.0
var has_spawn_x := false
var initial_move_switched := false

# Voor Level 2 kantwissel (0.0 = rechtsboven, 1.0 = linksboven)
var level2_on_left := false
var _side_blend := 0.0

var desired_stage: Stage = Stage.MOVE
var shown_stage: Stage = Stage.MOVE
var alpha_master := 0.0
var t := 0.0
var clock := 0.0

# Pose van het hologram (zelfde betekenis als in character_body_2d.gd)
var p_charge := 0.0
var p_vs := 0.0
var p_squash := 0.0
var p_tuck := 0.0
var p_pivot := 0.0
var p_angle := 0.0
var p_stretch := 0.0
var _released := false
var _landed := false

var _sb := StyleBoxFlat.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	modulate.a = 0.0
	visible = false

	_resolve_scene_nodes()
	if player and player.has_signal("respawned"):
		player.respawned.connect(_on_player_respawned)

func _resolve_scene_nodes() -> void:
	var root = owner if owner else get_tree().current_scene
	if root == null:
		return
	if player == null or not is_instance_valid(player):
		player = root.find_child("Player", true, false)
	if finish_flag == null or not is_instance_valid(finish_flag):
		finish_flag = root.find_child("FinishFlag", true, false) as Node2D

func _on_player_respawned() -> void:
	has_spawn_x = false
	_update_level2_side(true)

func _world_rect_to_local(world_rect: Rect2) -> Rect2:
	var vp := get_viewport()
	if vp == null:
		return world_rect
	var canvas_xform: Transform2D = vp.get_canvas_transform()
	var top_left: Vector2 = (canvas_xform * world_rect.position) - get_global_transform_with_canvas().origin
	var scale_vec: Vector2 = canvas_xform.get_scale()
	return Rect2(top_left, world_rect.size * scale_vec)

func _get_card_rect() -> Rect2:
	_resolve_scene_nodes()
	var lvl: int = GameManager.current_level if has_node("/root/GameManager") else 1

	# Level 1: vast op het gebouw onder de finish
	if lvl == 1 and finish_flag != null and is_instance_valid(finish_flag):
		var world_pos := finish_flag.global_position + level1_offset_from_finish
		return _world_rect_to_local(Rect2(world_pos, level1_world_size))

	# Level 2: bovenin het scherm, start rechtsboven en wisselt halverwege naar linksboven
	var k := minf(size.x, size.y)
	var w := k * 0.45 * level2_card_scale
	var h := k * 0.25 * level2_card_scale
	var margin_x := k * 0.03
	var top_y := size.y * level2_top_ratio
	var right_x := size.x - margin_x - w
	var left_x := margin_x
	var eased_blend := smoothstep(0.0, 1.0, _side_blend)
	var card_x := lerpf(right_x, left_x, eased_blend)
	return Rect2(Vector2(card_x, top_y), Vector2(w, h))

func _update_level2_side(snap: bool = false) -> void:
	if player == null or not is_instance_valid(player):
		return
	var start_x: float = player.spawn_position.x if ("spawn_position" in player) else spawn_x
	var progress := 0.0
	if finish_flag != null and is_instance_valid(finish_flag) and absf(finish_flag.global_position.x - start_x) > 10.0:
		progress = inverse_lerp(start_x, finish_flag.global_position.x, player.global_position.x)
	else:
		var player_screen_x: float = player.get_global_transform_with_canvas().origin.x
		progress = player_screen_x / maxf(size.x, 1.0)

	# Kleine hysteresis (0.04) voorkomt heen-en-weer schieten als je precies op de grens staat
	if not level2_on_left and progress >= level2_switch_progress:
		level2_on_left = true
	elif level2_on_left and progress <= level2_switch_progress - 0.04:
		level2_on_left = false

	if snap:
		_side_blend = 1.0 if level2_on_left else 0.0

func _want() -> bool:
	if test_mode:
		return true
	if player == null or not is_instance_valid(player):
		return false
	if GameManager.current_level > max_level:
		return false
	if not player.has_started or player.is_dead or player.level_finished or player.is_intro_playing:
		return false
	return active_timer >= start_delay

func _process(delta: float) -> void:
	clock += delta
	_resolve_scene_nodes()
	if player == null or not is_instance_valid(player):
		return

	# Verberg direct bij finish (in elk level) of bij de eerste grote sprong in Level 1
	if player.level_finished or (GameManager.current_level == 1 and player.is_big_jump):
		hide()
		alpha_master = 0.0
		return

	var active_play: bool = player.has_started and not player.is_dead and not player.level_finished and not player.is_intro_playing
	if active_play:
		active_timer += delta
		if not has_spawn_x:
			spawn_x = player.global_position.x
			has_spawn_x = true

		# Zodra de speler voor het eerst even beweegt, meteen doorschakelen naar JUMP
		# zodat ze direct zien hoe ze over het eerste obstakel komen
		if not initial_move_switched and shown_stage == Stage.MOVE:
			if Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
				move_hold_time += delta
			if move_hold_time >= 0.25 or absf(player.global_position.x - spawn_x) >= 55.0:
				initial_move_switched = true
				desired_stage = Stage.JUMP

	if GameManager.current_level >= 2:
		_update_level2_side(false)
		var target_blend := 1.0 if level2_on_left else 0.0
		_side_blend = move_toward(_side_blend, target_blend, delta * 3.2)

	if desired_stage != shown_stage:
		# Eerst rustig uitfaden voordat we van Move naar Jump (en terug) wisselen
		alpha_master = move_toward(alpha_master, 0.0, delta * 4.5)
		modulate.a = alpha_master
		visible = alpha_master > 0.01
		if not visible:
			shown_stage = desired_stage
			t = 0.0
			_reset_pose()
		else:
			_advance(delta)
			queue_redraw()
		return

	# Tijdens het overglijden halverwege even iets transparanter zodat het niet afleidt
	var transition_dim := 1.0 - 0.55 * sin(_side_blend * PI)
	var target_alpha := (1.0 if _want() else 0.0) * transition_dim
	alpha_master = move_toward(alpha_master, target_alpha, delta * 3.5)
	modulate.a = alpha_master
	visible = alpha_master > 0.01
	if not visible:
		t = 0.0
		_reset_pose()
		return

	_advance(delta)
	queue_redraw()

func _reset_pose() -> void:
	p_charge = 0.0
	p_vs = 0.0
	p_squash = 0.0
	p_tuck = 0.0
	p_pivot = 0.0
	p_angle = 0.0
	p_stretch = 0.0
	_released = false
	_landed = false

func _advance(delta: float) -> void:
	if shown_stage == Stage.MOVE:
		_advance_move(delta)
	else:
		_advance_jump(delta)

func _advance_move(delta: float) -> void:
	t += delta
	if t >= M_TOTAL:
		t = 0.0
		_reset_pose()
		initial_move_switched = true
		desired_stage = Stage.JUMP
		return

	var right_end := M_RIGHT_START + M_RIGHT_DUR
	var left_end := M_LEFT_START + M_LEFT_DUR
	var target_deg := 0.0
	var hop_phase := -1.0

	if t >= M_RIGHT_START and t < right_end:
		target_deg = 11.0
		var u := (t - M_RIGHT_START) / M_RIGHT_DUR
		hop_phase = fmod(u * 3.0, 1.0)
	elif t >= M_LEFT_START and t < left_end:
		target_deg = -11.0
		var u := (t - M_LEFT_START) / M_LEFT_DUR
		hop_phase = fmod(u * 3.0, 1.0)

	p_angle = lerp_angle(p_angle, deg_to_rad(target_deg), 1.0 - exp(-10.0 * delta))
	if hop_phase >= 0.0 and hop_phase < 0.22:
		p_squash = 0.16 * (1.0 - hop_phase / 0.22)
	else:
		p_squash = move_toward(p_squash, 0.0, 3.0 * delta)

func _advance_jump(delta: float) -> void:
	var t_rel := T_PRESS + T_CHARGE
	var t_land := t_rel + T_AIR
	var t_end := t_land + T_REST

	t += delta
	if t >= t_end:
		t = 0.0
		_reset_pose()
		desired_stage = Stage.MOVE
		return

	var lean := deg_to_rad(LEAN_DEG)
	if t < t_rel:
		var f := clampf((t - T_PRESS) / T_CHARGE, 0.0, 1.0)
		p_charge = f
		p_angle = lean * smoothstep(0.0, 1.0, f)
	else:
		p_charge = 0.0
		if not _released:
			_released = true
			p_vs = -0.4
			p_squash = -0.2

	p_vs = move_toward(p_vs, 0.0, 8.0 * delta)
	p_squash = move_toward(p_squash, 0.0, 3.0 * delta)

	if t >= t_rel and t < t_land:
		var u := (t - t_rel) / T_AIR
		p_tuck = move_toward(p_tuck, 1.0, 6.0 * delta)
		p_pivot = move_toward(p_pivot, 1.0, 10.0 * delta)
		var slope := -LEDGE - 4.0 * APEX * (1.0 - 2.0 * u)
		p_stretch = clampf(-slope / (LEDGE + 4.0 * APEX), 0.0, 1.0) * 8.0
	elif t >= t_land:
		if not _landed:
			_landed = true
			p_squash = 0.25
		p_stretch = 0.0
		p_tuck = move_toward(p_tuck, 0.0, 6.0 * delta)
		p_pivot = move_toward(p_pivot, 0.0, 10.0 * delta)
		p_angle = lerp_angle(p_angle, 0.0, 1.0 - exp(-8.0 * delta))

# --- Hulpjes om te tekenen ---
func _box(rect: Rect2, fill: Color, border: Color, bw: int, radius: float, shadow_col: Color = Color(0, 0, 0, 0), shadow_off: float = 0.0) -> void:
	_sb.bg_color = fill
	_sb.border_color = border
	_sb.set_border_width_all(bw)
	_sb.set_corner_radius_all(int(radius))
	_sb.shadow_color = shadow_col
	_sb.shadow_offset = Vector2(0, shadow_off)
	_sb.shadow_size = 1 if shadow_col.a > 0.0 else 0
	draw_style_box(_sb, rect)

func _text(s: String, rect: Rect2, font_size: int, color: Color, vcenter: bool = false) -> void:
	var font := get_theme_default_font()
	var base := rect.position.y + font_size * 0.9
	if vcenter:
		base = rect.position.y + rect.size.y * 0.5 + font_size * 0.35
	draw_string(font, Vector2(rect.position.x, base), s, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)
	draw_string(font, Vector2(rect.position.x + 0.8, base), s, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)

func _draw_arrow_icon(center: Vector2, dir: Vector2, length: float, color: Color) -> void:
	var half := length * 0.5
	var tip := center + dir * half
	var tail := center - dir * half
	var perp := Vector2(-dir.y, dir.x)
	var head_len := length * 0.46
	var head_w := length * 0.38
	var stroke := maxf(2.0, length * 0.16)
	draw_line(tail, tip - dir * (head_len * 0.6), color, stroke, true)
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip - dir * head_len + perp * head_w,
		tip - dir * head_len - perp * head_w,
	]), color)

func _draw_alt_keys(rect: Rect2, font_size: int, color: Color, is_jump: bool) -> void:
	var font := get_theme_default_font()
	var cy := rect.position.y + rect.size.y * 0.5
	var baseline := cy + font_size * 0.35
	var arrow_len := font_size * 0.82

	if is_jump:
		var s1 := "or W / "
		var w1 := font.get_string_size(s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var total_w := w1 + arrow_len
		var cur_x := rect.position.x + (rect.size.x - total_w) * 0.5
		draw_string(font, Vector2(cur_x, baseline), s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		draw_string(font, Vector2(cur_x + 0.7, baseline), s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		cur_x += w1
		_draw_arrow_icon(Vector2(cur_x + arrow_len * 0.5, cy), Vector2.UP, arrow_len, color)
	else:
		var s1 := "or "
		var s2 := " / "
		var w1 := font.get_string_size(s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var w2 := font.get_string_size(s2, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var total_w := w1 + arrow_len + w2 + arrow_len
		var cur_x := rect.position.x + (rect.size.x - total_w) * 0.5
		draw_string(font, Vector2(cur_x, baseline), s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		draw_string(font, Vector2(cur_x + 0.7, baseline), s1, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		cur_x += w1
		_draw_arrow_icon(Vector2(cur_x + arrow_len * 0.5, cy), Vector2.LEFT, arrow_len, color)
		cur_x += arrow_len
		draw_string(font, Vector2(cur_x, baseline), s2, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		draw_string(font, Vector2(cur_x + 0.7, baseline), s2, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		cur_x += w2
		_draw_arrow_icon(Vector2(cur_x + arrow_len * 0.5, cy), Vector2.RIGHT, arrow_len, color)

func _draw_keycap(base_rect: Rect2, label: String, pr: float, font_ratio: float) -> void:
	var kh := base_rect.size.y
	var kr := Rect2(base_rect.position + Vector2(0, pr * kh * 0.14), base_rect.size)
	var fill := Color(0.93, 0.95, 0.98).lerp(Color(0.78, 0.93, 1.0), pr)
	var border := Color(0.24, 0.31, 0.40).lerp(Color(0.20, 0.55, 0.72), pr)
	var shadow := Color(0.55, 0.62, 0.70)
	var txt_col := Color(0.12, 0.16, 0.22)
	_box(kr, fill, border, int(kh * 0.08) + 1, kh * 0.26, shadow, kh * 0.14 * (1.0 - pr) + 2.0)
	_text(label, kr, int(kh * font_ratio), txt_col, true)

func _draw_hand(tip: Vector2, u: float) -> void:
	var fill := Color(0.97, 0.97, 1.0)
	var edge := Color(0.04, 0.12, 0.22)
	var bw := maxi(2, int(u * 0.09))
	_box(Rect2(tip.x - 0.2 * u, tip.y - 0.85 * u, 0.4 * u, 0.85 * u), fill, edge, bw, 0.2 * u)
	_box(Rect2(tip.x - 0.5 * u, tip.y - 1.7 * u, 0.95 * u, 0.95 * u), fill, edge, bw, 0.28 * u)
	var thumb := tip + Vector2(-0.52 * u, -1.05 * u)
	draw_circle(thumb, 0.2 * u + bw, edge)
	draw_circle(thumb, 0.2 * u, fill)

func _draw() -> void:
	var card := _get_card_rect()
	var w := card.size.x
	var h := card.size.y
	if w <= 4.0 or h <= 4.0:
		return
	var cyan := Color(0.4, 0.95, 1.0)

	# Kaart
	_box(card, Color(0.02, 0.1, 0.17, 0.84), Color(cyan, 0.92), 3, h * 0.08)

	if shown_stage == Stage.MOVE:
		_draw_move_content(card, w, h, cyan)
	else:
		_draw_jump_content(card, w, h, cyan)

	# Scanlines over alles voor het hologram-gevoel
	var y := card.position.y + 4.0
	while y < card.end.y - 4.0:
		draw_line(Vector2(card.position.x + 4.0, y), Vector2(card.end.x - 4.0, y), Color(cyan, 0.05), 1.0)
		y += 4.0
	var band_y := card.position.y + fmod(clock * 60.0, h)
	if band_y + 6.0 < card.end.y - 4.0:
		draw_rect(Rect2(card.position.x + 4.0, band_y, w - 8.0, 6.0), Color(cyan, 0.08))

# =============================================================================================
# FASE 1: BEWEGEN (A / D of joystick links / rechts)
# =============================================================================================
func _draw_move_content(card: Rect2, w: float, h: float, cyan: Color) -> void:
	var fade_in := clampf(t / M_FADE_IN, 0.0, 1.0)
	var fade_out := 1.0 - clampf((t - (M_TOTAL - M_END_FADE)) / M_END_FADE, 0.0, 1.0)
	var fig_a := fade_in * fade_out

	var right_end := M_RIGHT_START + M_RIGHT_DUR
	var left_end := M_LEFT_START + M_LEFT_DUR

	var press_r := clampf((t - (M_RIGHT_START - 0.12)) / 0.12, 0.0, 1.0) * (1.0 - clampf((t - right_end) / 0.12, 0.0, 1.0))
	var press_l := clampf((t - (M_LEFT_START - 0.12)) / 0.12, 0.0, 1.0) * (1.0 - clampf((t - left_end) / 0.12, 0.0, 1.0))

	# --- Podium rechts (vlakke vloer voor heen en weer hoppen) ---
	var y_g := card.position.y + 0.86 * h
	var sx := card.position.x + 0.40 * w
	var right := card.end.x - 6.0
	var ground := Color(cyan, 0.85)
	draw_rect(Rect2(sx, y_g, right - sx, card.end.y - 6.0 - y_g), Color(cyan, 0.07))
	draw_line(Vector2(sx, y_g), Vector2(right, y_g), ground, 2.5)

	# Horizontale voortgang + kleine sprongboogjes van het hologram
	var gx_left := card.position.x + 0.50 * w
	var gx_right := card.position.x + 0.86 * w
	var progress := 0.0
	var hop_y := 0.0
	if t >= M_RIGHT_START and t < M_LEFT_START:
		var u := clampf((t - M_RIGHT_START) / M_RIGHT_DUR, 0.0, 1.0)
		progress = u
		if u < 1.0:
			var hp := fmod(u * 3.0, 1.0)
			hop_y = 4.0 * 0.11 * h * hp * (1.0 - hp)
	elif t >= M_LEFT_START:
		var u := clampf((t - M_LEFT_START) / M_LEFT_DUR, 0.0, 1.0)
		progress = 1.0 - u
		if u < 1.0:
			var hp := fmod(u * 3.0, 1.0)
			hop_y = 4.0 * 0.11 * h * hp * (1.0 - hp)

	var feet := Vector2(lerpf(gx_left, gx_right, progress), y_g - hop_y)

	# Projector-ring schuift mee onder de speler
	draw_set_transform(Vector2(feet.x, y_g), 0.0, Vector2(1.0, 0.25))
	draw_arc(Vector2.ZERO, 0.10 * w, 0.0, TAU, 40, Color(cyan, 0.8 * fig_a), 2.5, true)
	draw_arc(Vector2.ZERO, 0.06 * w, 0.0, TAU, 32, Color(cyan, 0.5 * fig_a), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var glitch := Vector2(4.0, 0.0) if fmod(clock, 1.9) < 0.06 else Vector2.ZERO
	if fig_a > 0.0:
		_draw_figure(feet + glitch, 0.40 * h / 74.0, fig_a)

	# --- Linkerkant: A / D toetsen of virtuele joystick ---
	var lx := card.position.x + 0.05 * w
	var lw := 0.31 * w
	var mobile: bool = GameManager.is_mobile()
	var hand_pos := Vector2.ZERO
	var u_hand := 0.12 * h

	if mobile:
		var r := 0.15 * h
		var c := Vector2(lx + lw * 0.5, card.position.y + 0.44 * h)
		var joy_dir := press_r - press_l
		draw_circle(c, r, Color(1, 1, 1, 0.22))
		draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.9), maxf(2.0, h * 0.012), true)
		for kant in [-1.0, 1.0]:
			var punt := c + Vector2(kant * r * 0.82, 0.0)
			var basis := c + Vector2(kant * r * 0.62, 0.0)
			draw_colored_polygon(PackedVector2Array([punt, basis + Vector2(0, -r * 0.14), basis + Vector2(0, r * 0.14)]), Color(1, 1, 1, 0.85))
		var knob := c + Vector2(joy_dir * r * 0.72, 0.0)
		draw_circle(knob, r * 0.45, Color(1, 1, 1, 0.95))

		u_hand = minf(1.1 * r, 0.13 * h)
		var active_p := maxf(press_l, press_r)
		var hover_y := knob.y - r * 0.55 + sin(clock * 4.0) * 0.08 * r
		var press_y := knob.y + r * 0.15
		hand_pos = Vector2(knob.x, lerpf(hover_y, press_y, active_p))
	else:
		var gap := lw * 0.08
		var key_w := (lw - gap) * 0.5
		var key_h := 0.24 * h
		var key_y := card.position.y + 0.28 * h
		var rect_a := Rect2(lx, key_y, key_w, key_h)
		var rect_d := Rect2(lx + key_w + gap, key_y, key_w, key_h)

		_draw_keycap(rect_a, "A", press_l, 0.55)
		_draw_keycap(rect_d, "D", press_r, 0.55)

		u_hand = minf(0.6 * key_h, 0.12 * h)
		var blend_x := 1.0 if t < M_LEFT_START - 0.15 else clampf(1.0 - (t - (M_LEFT_START - 0.15)) / 0.15, 0.0, 1.0)
		var hx := lerpf(rect_a.position.x + rect_a.size.x * 0.55, rect_d.position.x + rect_d.size.x * 0.55, blend_x)
		var active_p := maxf(press_l, press_r)
		var hover_y := key_y - 0.28 * key_h + sin(clock * 4.0) * 0.05 * key_h
		var press_y := key_y + 0.46 * key_h
		hand_pos = Vector2(hx, lerpf(hover_y, press_y, active_p))

	_text(move_text, Rect2(lx, card.position.y + 0.64 * h, lw, 0.14 * h), int(0.115 * h), Color(1.0, 0.85, 0.2))
	if not mobile:
		_draw_alt_keys(Rect2(lx, card.position.y + 0.81 * h, lw, 0.13 * h), int(0.092 * h), Color(1, 1, 1, 0.88), false)

	_draw_hand(hand_pos, u_hand)

# =============================================================================================
# FASE 2: OPGELADEN SPRINGEN (SPACE of springknop)
# =============================================================================================
func _draw_jump_content(card: Rect2, w: float, h: float, cyan: Color) -> void:
	var t_rel := T_PRESS + T_CHARGE
	var t_land := t_rel + T_AIR
	var t_end := t_land + T_REST
	var fade_in := clampf(t / T_FADE_IN, 0.0, 1.0)
	var fade_out := 1.0 - clampf((t - (t_end - T_END_FADE)) / T_END_FADE, 0.0, 1.0)
	var fig_a := fade_in * fade_out

	# --- Podium rechts ---
	var gx := card.position.x + 0.52 * w
	var y_g := card.position.y + 0.86 * h
	var sx := card.position.x + 0.40 * w
	var right := card.end.x - 6.0
	var ledge_x := card.position.x + 0.80 * w
	var ledge_h := LEDGE * h
	var ground := Color(cyan, 0.85)
	draw_rect(Rect2(sx, y_g, right - sx, card.end.y - 6.0 - y_g), Color(cyan, 0.07))
	draw_rect(Rect2(ledge_x, y_g - ledge_h, right - ledge_x, ledge_h), Color(cyan, 0.14))
	draw_line(Vector2(sx, y_g), Vector2(ledge_x, y_g), ground, 2.5)
	draw_line(Vector2(ledge_x, y_g), Vector2(ledge_x, y_g - ledge_h), ground, 2.5)
	draw_line(Vector2(ledge_x, y_g - ledge_h), Vector2(right, y_g - ledge_h), ground, 2.5)

	# Projector-ring onder het hologram
	var ring_a := fade_in * fade_out
	draw_set_transform(Vector2(gx, y_g), 0.0, Vector2(1.0, 0.25))
	draw_arc(Vector2.ZERO, 0.11 * w, 0.0, TAU, 40, Color(cyan, 0.8 * ring_a), 2.5, true)
	draw_arc(Vector2.ZERO, 0.07 * w, 0.0, TAU, 32, Color(cyan, 0.5 * ring_a), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Positie van het hologram op de boog
	var d := (card.position.x + 0.88 * w) - gx
	var u := clampf((t - t_rel) / T_AIR, 0.0, 1.0)
	var feet := Vector2(gx + d * u, y_g - h * (LEDGE * u + 4.0 * APEX * u * (1.0 - u)))

	# Stippellijn
	var dots_a := 1.0 - clampf((t - t_rel) / 0.3, 0.0, 1.0)
	if t >= T_PRESS and dots_a > 0.0:
		var shown := clampf((t - T_PRESS) / T_CHARGE, 0.0, 1.0)
		for i in range(1, 15):
			var du := i / 15.0
			if du > shown:
				break
			var dp := Vector2(gx + d * du, y_g - h * (LEDGE * du + 4.0 * APEX * du * (1.0 - du)))
			draw_circle(dp, maxf(2.0, h * 0.013), Color(cyan, 0.9 * dots_a * fade_out))

	# Hologram zelf
	var glitch := Vector2(4.0, 0.0) if fmod(clock, 1.9) < 0.06 else Vector2.ZERO
	if fig_a > 0.0:
		_draw_figure(feet + glitch, 0.40 * h / 74.0, fig_a)

	# --- Linkerkant: toets of knop + hand + balk + tekst ---
	var lx := card.position.x + 0.05 * w
	var lw := 0.31 * w
	var press := clampf((t - (T_PRESS - 0.15)) / 0.15, 0.0, 1.0) * (1.0 - clampf((t - t_rel) / 0.12, 0.0, 1.0))
	var mobile: bool = GameManager.is_mobile()
	var target: Rect2

	if mobile:
		var r := 0.13 * h
		var c := Vector2(lx + lw * 0.5, card.position.y + 0.44 * h)
		target = Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		var pr := press
		draw_circle(c, r, Color(1, 1, 1, 0.22 + 0.15 * pr))
		draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.9), maxf(2.0, h * 0.012), true)
		var a := r * 0.45
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -a), c + Vector2(a * 0.8, 0), c + Vector2(-a * 0.8, 0)]), Color(1, 1, 1, 0.95))
		draw_rect(Rect2(c + Vector2(-a * 0.3, 0), Vector2(a * 0.6, a * 0.8)), Color(1, 1, 1, 0.95))
		if p_charge > 0.0:
			draw_arc(c, r + h * 0.03, -PI / 2.0, -PI / 2.0 + TAU * p_charge, 48, Color(1.0, 0.85, 0.2, 0.95), h * 0.03, true)
	else:
		var key_h := 0.22 * h
		var key_rect := Rect2(lx, card.position.y + 0.25 * h, lw, key_h)
		target = key_rect
		_draw_keycap(key_rect, key_text, press, 0.5)
		var bar := Rect2(lx, card.position.y + 0.54 * h, lw, 0.05 * h)
		_box(bar, Color(0.04, 0.06, 0.1, 0.85), Color(1, 1, 1, 0.3), 1, bar.size.y * 0.5)
		if p_charge > 0.02:
			_box(Rect2(bar.position + Vector2(1, 1), Vector2((bar.size.x - 2.0) * p_charge, bar.size.y - 2.0)), Color(1.0, 0.83, 0.18), Color(0, 0, 0, 0), 0, bar.size.y * 0.5)

	var caption := hold_text if t < t_rel else release_text
	var cap_col := Color(1.0, 0.85, 0.2) if t < t_rel else Color(0.5, 1.0, 0.6)
	_text(caption, Rect2(lx, card.position.y + 0.64 * h, lw, 0.14 * h), int(0.115 * h), cap_col)
	if not mobile:
		_draw_alt_keys(Rect2(lx, card.position.y + 0.81 * h, lw, 0.13 * h), int(0.092 * h), Color(1, 1, 1, 0.88), true)

	var u_hand := minf(0.6 * target.size.y, 0.13 * h)
	var hx := target.position.x + target.size.x * (0.5 if mobile else 0.72)
	var hover_y := target.position.y - 0.3 * target.size.y + sin(clock * 4.0) * 0.05 * target.size.y
	var press_y := target.position.y + 0.45 * target.size.y
	if mobile:
		press_y = target.position.y + 0.55 * target.size.y
	_draw_hand(Vector2(hx, lerpf(hover_y, press_y, press)), u_hand)

# De pogo-man, zelfde tekening als in character_body_2d.gd maar in hologram-kleuren
func _draw_figure(feet: Vector2, S: float, a: float) -> void:
	var col_body := Color(0.55, 0.95, 1.0, a)
	var col_metal := Color(0.85, 0.97, 1.0, a)
	var col_dark := Color(0.2, 0.35, 0.45, a)
	var col_spring := Color(1.0, 0.45, 0.5, a)
	var col_helmet := Color(1.0, 0.9, 0.35, a)

	var comp := clampf(p_charge * 12.0 + p_vs * 6.0 + p_squash * 14.0, -4.0, 12.0)
	var pivot := Vector2(0, -36.0 * p_pivot * S)
	var origin := feet + pivot - pivot.rotated(p_angle)
	draw_set_transform(origin, p_angle, Vector2(S * (1.0 + p_squash), S * (1.0 - p_squash)))

	var spring_bot := Vector2(0, -16 - p_stretch)
	var spring_top := Vector2(0, -40 + comp - p_stretch)
	var handle := Vector2(0, spring_top.y - 7)
	var footrest := Vector2(0, spring_bot.y - 2)

	draw_line(Vector2(0, -4), spring_bot, col_metal, 3.0)
	draw_rect(Rect2(-3.5, -4, 7, 4), col_body)
	draw_line(handle, spring_top, col_metal, 3.0)

	var spring_h := spring_bot.y - spring_top.y
	draw_rect(Rect2(-4, spring_top.y, 8, spring_h), col_dark)
	var coils := 9
	for i in range(coils):
		var y0 := spring_top.y + spring_h * (float(i) / coils)
		var y1 := y0 + spring_h / coils * 0.7
		draw_line(Vector2(-3.5, y1), Vector2(3.5, y0), col_spring, 2.0)

	draw_line(handle + Vector2(-7, 0), handle + Vector2(6, 0), col_metal, 3.0)
	draw_circle(handle + Vector2(-7, 0), 1.8, col_body)
	draw_circle(handle + Vector2(6, 0), 1.8, col_body)
	draw_line(footrest + Vector2(-6, 0), footrest + Vector2(6, 0), col_metal, 3.0)

	var lean := 0.35 + p_charge * 0.3
	var crouch := clampf(comp * 0.9 + p_tuck * 4.0, -3.0, 11.0)

	var foot := footrest + Vector2(0, -1)
	var hip := foot + Vector2(-9, -21 + crouch)
	var torso_dir := Vector2(sin(lean), -cos(lean))
	var shoulder := hip + torso_dir * 17.0
	var head := shoulder + torso_dir * 9.5
	var hand := handle

	var knee := _ik(hip, foot, 13.0, 13.0, -1.0)
	var elbow := _ik(shoulder, hand, 11.0, 11.0, 1.0)

	var th := 4.5
	var limbs := [
		[shoulder, hip],
		[hip, knee],
		[knee, foot],
		[shoulder, elbow],
		[elbow, hand],
	]
	for l in limbs:
		draw_line(l[0], l[1], col_body, th)
		draw_circle(l[0], th / 2.0, col_body)
		draw_circle(l[1], th / 2.0, col_body)

	draw_circle(head, 6.0, col_body)
	head.y -= 2.8

	var pts := PackedVector2Array()
	for i in range(13):
		var ang := PI + PI * i / 12.0
		pts.append(head + Vector2(cos(ang), sin(ang)) * 7.5 + Vector2(0, 0.5))
	draw_colored_polygon(pts, col_helmet)
	draw_line(head + Vector2(-8, 0.5), head + Vector2(11, 0.5), col_helmet, 2.5)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ik(root: Vector2, target: Vector2, a: float, b: float, bend: float) -> Vector2:
	var to_target := target - root
	var dist := clampf(to_target.length(), 0.001, a + b - 0.01)
	var along := to_target.normalized()
	var x := (dist * dist + a * a - b * b) / (2.0 * dist)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var side := Vector2(-along.y, along.x) * bend
	return root + along * x + side * h