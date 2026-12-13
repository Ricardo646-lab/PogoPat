@tool
extends CharacterBody2D

const Level_Complete_Panel: PackedScene = preload("res://Scenes/LevelComplete.tscn")
const Palettes = preload("res://Scripts/palettes.gd")

var result_canvas: CanvasLayer = null
var result_popup: Control = null
var level_finished: bool = false

# --- Spawn / Checkpoint ---
@onready var spawn_position: Vector2 = global_position

# --- Game State ---
var has_started: bool = false
var is_dead: bool = false
var is_intro_playing: bool = false
var has_seen_intro: bool = false

# --- Charging Space Bar ---
signal charge_changed(ratio: float)

# --- Audio ---
@export var death_sounds: Array[AudioStream] = []

# --- Gravity ---
var gravity = ProjectSettings.get_setting("physics/2d/default_gravity")

# --- Speed & Movement ---
@export var move_speed = 500.0
@export var air_acceleration = 2000.0
@export var air_friction = 400.0
@export var ground_friction = 3000.0

# --- Jumping & Hopping ---
@export var min_jump_force = -300.0
@export var max_jump_force = -1000.0
@export var charge_rate = 1500.0
@export var auto_hop_force = -220.0

# --- Flips & Aim ---
@export_group("Flips")
@export var aim_max_angle_deg = 35.0
@export var spin_acceleration = 8.0
@export var max_spin_speed = 3.5
@export var spin_damping = 2.0
@export var big_jump_air_control = 0.3
@export var land_tolerance_deg = 55.0
@export var bad_landing_kills = false

var current_jump_charge = 0.0
var is_charging = false

# --- Gelanceerd door wreckingball ---
@export_group("Launch")
@export var launch_gravity_scale: float = 0.3
@export var launch_fly_time: float = 1.5
var is_launched: bool = false
var launch_timer: float = 0.0

# --- Rotation State ---
var angle: float = 0.0
var angular_vel: float = 0.0
var is_big_jump: bool = false
var was_on_floor: bool = false
var pivot_blend: float = 0.0
var tuck: float = 0.0
var just_released_charge: bool = false

# --- Ground Cracks ---
var active_cracks: Array = []

# --- Dynamic Drawing Variables ---
@export_group("Drawing")
@export var draw_scale: float = 4.0:
	set(v):
		draw_scale = v
		_update_all_collisions()
		queue_redraw()
@export var feet_y: float = 60.0:
	set(v):
		feet_y = v
		_update_all_collisions()
		queue_redraw()
@export_range(0.5, 1.0, 0.05) var hitbox_forgiveness: float = 0.78:
	set(v):
		hitbox_forgiveness = v
		_update_all_collisions()
		queue_redraw()
@export var show_collision_guide: bool = true:
	set(v):
		show_collision_guide = v
		queue_redraw()

var is_facing_right: bool = true
var visual_stretch: float = 0.0
var squash: float = 0.0

# --- 1) Gladde terreincapsule (geen haken achter randen, geen shape-jitter) ---
var _terrain_shape: CollisionShape2D = null
var _terrain_capsule: CapsuleShape2D = null

# --- 2) Exacte hitbox per getekend onderdeel (14 onderdelen) ---
var _hitbox_area: Area2D = null
var _hitbox_shapes: Array[CollisionShape2D] = []
var _hitbox_capsules: Array[CapsuleShape2D] = []
const HITBOX_PART_COUNT := 14

# --- Camera ---
@export var camera_node: Camera2D

# --- Time (alleen voor de klok in de HUD; sterren pak je op in het level) ---
var level_timer: float = 0.0
signal respawned   # level_generator zet dan de sterren terug
@export var auto_next_delay: float = 2.0    # Delay in seconds before auto-advancing after level completion


func _ready():
	_setup_collisions()

	if Engine.is_editor_hint():
		queue_redraw()
		return

	# Vloeiende weergave tussen physics-ticks zodat de speler scherp blijft tijdens bewegen
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	if camera_node:
		camera_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

	var detected := _get_scene_level_number()
	if detected != -1 and has_node("/root/GameManager"):
		var gm = get_node("/root/GameManager")
		if "current_level" in gm:
			gm.current_level = detected

	if has_node("/root/PokiSDK"):
		var poki = get_node("/root/PokiSDK")
		poki.call("gameLoadingFinished")

	PokiEvents.level_started(GameManager.current_level)


func _setup_collisions() -> void:
	# Oude losse pil uit de scene opruimen
	var old_pill := get_node_or_null("PlayerCollision")
	if old_pill:
		old_pill.queue_free()

	if is_instance_valid(_terrain_shape):
		_terrain_shape.queue_free()
	if is_instance_valid(_hitbox_area):
		_hitbox_area.queue_free()

	# 1. Gladde terreincapsule op CharacterBody2D (blijft vaste maat -> geen jitter)
	_terrain_shape = CollisionShape2D.new()
	_terrain_shape.name = "TerrainCapsule"
	_terrain_capsule = CapsuleShape2D.new()
	_terrain_shape.shape = _terrain_capsule
	add_child(_terrain_shape)

	# 2. Area2D met 14 capsules exact op elk getekend onderdeel (voor zagen, kogels, spikes)
	_hitbox_area = Area2D.new()
	_hitbox_area.name = "BodyHitbox"
	_hitbox_area.collision_layer = 0
	_hitbox_area.collision_mask = collision_mask
	_hitbox_area.monitorable = false
	_hitbox_area.monitoring = true
	add_child(_hitbox_area)

	_hitbox_shapes.clear()
	_hitbox_capsules.clear()
	for i in range(HITBOX_PART_COUNT):
		var cs := CollisionShape2D.new()
		var cap := CapsuleShape2D.new()
		cs.shape = cap
		_hitbox_area.add_child(cs)
		_hitbox_shapes.append(cs)
		_hitbox_capsules.append(cap)

	if not Engine.is_editor_hint():
		_hitbox_area.area_entered.connect(_on_hitbox_area_entered)
		_hitbox_area.body_shape_entered.connect(_on_hitbox_body_shape_entered)

	_update_all_collisions()


func _on_hitbox_area_entered(area: Area2D) -> void:
	if is_dead or level_finished or not has_started:
		return
	var obj := area.get_parent()
	if obj == null:
		return
	if "launch_power" in obj and obj.has_method("_on_ball_hit"):
		obj._on_ball_hit(self)
	elif "teeth" in obj or obj.has_method("_on_body_entered"):
		die()


func _on_hitbox_body_shape_entered(body_rid: RID, body: Node2D, _body_shape_index: int, _local_shape_index: int) -> void:
	if is_dead or level_finished or not has_started:
		return
	if body is TileMapLayer and body.has_method("get_coords_for_body_rid"):
		var coords: Vector2i = body.get_coords_for_body_rid(body_rid)
		var tile_data: TileData = body.get_cell_tile_data(coords)
		if tile_data and tile_data.get_custom_data("is_trap") == true:
			die()


func _get_audio_manager() -> Node:
	if has_node("/root/AudioManager"):
		return get_node("/root/AudioManager")
	return null


func _get_player(prop_name: String) -> AudioStreamPlayer:
	var am := _get_audio_manager()
	if am and prop_name in am:
		var p = am.get(prop_name)
		if p is AudioStreamPlayer:
			return p
	return null


func _play_sound(prop_name: String, only_if_not_playing: bool = false) -> void:
	var p := _get_player(prop_name)
	if not p:
		return
	if only_if_not_playing and p.playing:
		return
	p.play()


func _stop_sound(prop_name: String) -> void:
	var p := _get_player(prop_name)
	if p and p.playing:
		p.stop()


func _is_sound_playing(prop_name: String) -> bool:
	var p := _get_player(prop_name)
	return p != null and p.playing


func _input(event):
	if level_finished or Engine.is_editor_hint():
		return

	if has_started and not is_dead and event.is_action_pressed("ui_cancel"):
		pause_game()
		return

	var is_key_press = event is InputEventKey and event.pressed and not event.echo
	var is_click = event is InputEventMouseButton and event.pressed
	var is_touch = event is InputEventScreenTouch and event.pressed

	if not has_started and not is_dead and not is_intro_playing and (is_key_press or is_click or is_touch):
		if event is InputEventKey and event.keycode == KEY_ESCAPE:
			return

		if not has_seen_intro and camera_node and camera_node.has_method("play_finish_preview"):
			is_intro_playing = true
			camera_node.play_finish_preview(func():
				has_seen_intro = true
				has_started = true
				is_intro_playing = false
				if has_node("/root/PokiSDK"):
					get_node("/root/PokiSDK").call("gameplayStart")
			)
		else:
			has_started = true
			if has_node("/root/PokiSDK"):
				get_node("/root/PokiSDK").call("gameplayStart")


func pause_game():
	has_started = false
	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStop")


func _get_scene_level_number() -> int:
	var scene_path := ""
	if get_tree() and get_tree().current_scene:
		scene_path = get_tree().current_scene.scene_file_path

	var regex := RegEx.new()
	regex.compile("(\\d+)(?!.*\\d)")
	var match_result := regex.search(scene_path.get_file().get_basename())
	if match_result:
		return match_result.get_string().to_int()
	return -1


func _spawn_pogo_cloud(burst_config: Dictionary) -> void:
	if not has_node("/root/Spark"):
		return
	var feet_pos := global_position + Vector2(0, feet_y)
	get_node("/root/Spark").call("burst", feet_pos, burst_config)


# Alleen true als echt de punt van de pogostick op de grond staat (voorkomt zweven aan randen)
func _is_pogo_tip_on_floor() -> bool:
	if not is_on_floor():
		return false
	var tip_threshold_y := feet_y - 7.0 * draw_scale
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_normal().y < -0.7:
			var local_hit := to_local(col.get_position())
			if local_hit.y >= tip_threshold_y:
				return true
	return false


func _physics_process(delta):
	if has_started and not is_dead:
		level_timer += delta

	var needs_redraw := false
	for i in range(active_cracks.size() - 1, -1, -1):
		active_cracks[i].life -= delta * 0.8
		needs_redraw = true
		if active_cracks[i].life <= 0.0:
			active_cracks.remove_at(i)

	if needs_redraw:
		queue_redraw()

	if Engine.is_editor_hint():
		return
	if not has_started or is_dead or level_finished:
		return

	if is_launched:
		_launched_physics(delta)
		return

	if Input.is_action_just_released("charge_jump") and is_charging:
		just_released_charge = true

	var direction = Input.get_axis("move_left", "move_right")
	var tip_on_floor := _is_pogo_tip_on_floor()
	var wants_charge = Input.is_action_pressed("charge_jump") and (is_charging or tip_on_floor)

	# 1. Gravity
	if not is_on_floor():
		velocity.y += gravity * delta

	# 2. Automatic small hop (alleen als de punt van de pogostick op de vloer staat)
	if tip_on_floor and velocity.y >= 0 and not wants_charge:
		if just_released_charge:
			just_released_charge = false
		elif direction != 0:
			velocity.y = auto_hop_force
			visual_stretch = 0.3
			squash = -0.12

			_spawn_pogo_cloud({
				"amount": 8,
				"color": Color(1, 1, 1, 0.85),
				"color2": Color(1, 1, 1, 0),
				"speed": 70.0,
				"lifetime": 0.4,
				"size": 5.0,
				"gravity": 120.0,
				"damping": 4.0,
				"spread": PI * 0.8,
				"direction": PI / 2.0
			})

			_play_sound("mini_jump_sound", true)

	# 3. Horizontal movement
	if wants_charge:
		velocity.x = move_toward(velocity.x, 0, ground_friction * delta)
		if direction != 0:
			is_facing_right = direction > 0
	elif is_big_jump:
		if direction != 0:
			velocity.x = move_toward(velocity.x, direction * move_speed, air_acceleration * big_jump_air_control * delta)
		else:
			velocity.x = move_toward(velocity.x, 0, air_friction * delta)
	elif direction != 0:
		velocity.x = move_toward(velocity.x, direction * move_speed, air_acceleration * delta)
		is_facing_right = direction > 0
	else:
		var friction = ground_friction if is_on_floor() else air_friction
		velocity.x = move_toward(velocity.x, 0, friction * delta)

	# 4. Rotation
	if is_big_jump:
		if direction != 0:
			angular_vel = move_toward(angular_vel, direction * max_spin_speed, spin_acceleration * delta)
		else:
			angular_vel = move_toward(angular_vel, 0.0, spin_damping * delta)
		angle += angular_vel * delta
	else:
		var target = 0.0
		if wants_charge:
			target = direction * deg_to_rad(aim_max_angle_deg)
		else:
			target = clamp(velocity.x / move_speed, -1.0, 1.0) * 0.18
		angle = lerp_angle(angle, target, 1.0 - exp(-14.0 * delta))

	# 5. Jump charging and launch
	if wants_charge:
		if not is_charging:
			is_charging = true
			current_jump_charge = min_jump_force

			if not _is_sound_playing("charge_sound") and not _is_sound_playing("charge_loop_sound"):
				_play_sound("charge_sound")
		else:
			current_jump_charge -= charge_rate * delta
			current_jump_charge = max(current_jump_charge, max_jump_force)

		var ratio = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)
		charge_changed.emit(ratio)

		if ratio >= 0.99:
			_stop_sound("charge_sound")
			_play_sound("charge_loop_sound", true)

	elif is_charging:
		_stop_sound("charge_sound")
		_stop_sound("charge_loop_sound")

		velocity = Vector2(0, current_jump_charge).rotated(angle)
		is_charging = false
		current_jump_charge = 0.0
		charge_changed.emit(0.0)
		visual_stretch = -0.4
		squash = -0.2
		is_big_jump = true
		angular_vel = 0.0

		active_cracks.append({
			"world_pos": global_position + Vector2(0, feet_y),
			"life": 1.5,
			"segments": [
				[Vector2(0, 0), Vector2(-16, 2)], [Vector2(-16, 2), Vector2(-28, 7)],
				[Vector2(0, 0), Vector2(14, 3)], [Vector2(14, 3), Vector2(26, 6)],
				[Vector2(-16, 2), Vector2(-22, 11)],
				[Vector2(14, 3), Vector2(20, 10)]
			]
		})

		_spawn_pogo_cloud({
			"amount": 18,
			"color": Color(1.0, 1.0, 1.0, 0.95),
			"color2": Color(0.85, 0.85, 0.95, 0),
			"speed": 180.0,
			"lifetime": 0.45,
			"size": 6.5,
			"gravity": 220.0,
			"damping": 4.0,
			"spread": PI * 0.9,
			"direction": PI / 2.0
		})

		_play_sound("pogostick_sound")

	visual_stretch = move_toward(visual_stretch, 0.0, 8.0 * delta)
	squash = move_toward(squash, 0.0, 3.0 * delta)
	tuck = move_toward(tuck, 1.0 if is_big_jump else 0.0, 6.0 * delta)

	_update_terrain_collision()
	move_and_slide()

	var on_floor_now = is_on_floor()
	if on_floor_now and not was_on_floor:
		_on_land()
	was_on_floor = on_floor_now

	var pivot_target = 0.0 if (on_floor_now or is_charging) else 1.0
	pivot_blend = move_toward(pivot_blend, pivot_target, 10.0 * delta)

	_update_all_collisions()
	check_trap_collision()
	queue_redraw()


# Wordt aangeroepen door de wreckingball
func launch(launch_velocity: Vector2) -> void:
	if is_dead or level_finished or is_launched:
		return
	is_launched = true
	launch_timer = 0.0
	is_charging = false
	current_jump_charge = 0.0
	charge_changed.emit(0.0)
	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")
	velocity = launch_velocity
	is_facing_right = launch_velocity.x > 0
	_play_sound("pogostick_sound")


func _launched_physics(delta: float) -> void:
	launch_timer += delta
	velocity.y += gravity * launch_gravity_scale * delta
	angle += sign(velocity.x) * 15.0 * delta
	pivot_blend = 1.0
	tuck = 1.0
	_update_terrain_collision()
	move_and_slide()
	_update_all_collisions()

	if is_on_wall():
		die(get_wall_normal())
		return

	if launch_timer > launch_fly_time:
		die()
		return

	queue_redraw()


func _on_land() -> void:
	squash = 0.25 if is_big_jump else 0.15
	var world_feet_pos := global_position + Vector2(0, feet_y)

	if is_big_jump:
		active_cracks.append({
			"world_pos": world_feet_pos,
			"life": 1.2,
			"segments": [
				[Vector2(0, 0), Vector2(-12, 1)], [Vector2(-12, 1), Vector2(-20, 5)],
				[Vector2(0, 0), Vector2(10, 2)], [Vector2(10, 2), Vector2(18, 4)]
			]
		})

	_spawn_pogo_cloud({
		"amount": 16 if is_big_jump else 12,
		"color": Color(1.0, 1.0, 1.0, 0.9),
		"color2": Color(0.85, 0.85, 0.95, 0),
		"speed": 170.0 if is_big_jump else 110.0,
		"lifetime": 0.42,
		"size": 6.0 if is_big_jump else 5.0,
		"gravity": 260.0,
		"damping": 5.0,
		"spread": PI * 0.9,
		"direction": PI / 2.0
	})

	if not is_big_jump:
		return

	is_big_jump = false
	angular_vel = 0.0
	angle = wrapf(angle, -PI, PI)

	if abs(angle) > deg_to_rad(land_tolerance_deg):
		if bad_landing_kills:
			die()
			return
		velocity.x *= 0.2
		visual_stretch = 0.6


func _get_pose_data() -> Dictionary:
	var S := draw_scale
	var charge_ratio := 0.0
	if is_charging:
		charge_ratio = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)

	var comp := clampf(charge_ratio * 12.0 + visual_stretch * 6.0, -4.0, 12.0)
	var stretch_air := 0.0
	if not is_on_floor() and velocity.y < 0:
		stretch_air = clampf(absf(velocity.y) / absf(max_jump_force), 0.0, 1.0) * 8.0

	var dir := 1.0 if is_facing_right else -1.0
	var feet := Vector2(0, feet_y)
	var pivot := Vector2(0, -36.0 * pivot_blend * S)
	var origin := feet + pivot - pivot.rotated(angle)
	var scl := Vector2(dir * S * (1.0 + squash), S * (1.0 - squash))

	var spring_bot := Vector2(0, -16 - stretch_air)
	var spring_top := Vector2(0, -40 + comp - stretch_air)
	var handle := Vector2(0, spring_top.y - 7)
	var footrest := Vector2(0, spring_bot.y - 2)

	var lean := 0.35 + charge_ratio * 0.3
	var crouch := clampf(comp * 0.9 + tuck * 4.0, -3.0, 11.0)

	var foot := footrest + Vector2(0, -1)
	var hip := foot + Vector2(-9, -21 + crouch)
	var torso_dir := Vector2(sin(lean), -cos(lean))
	var shoulder := hip + torso_dir * 17.0
	var head := shoulder + torso_dir * 9.5
	var hand := handle

	var knee := _ik(hip, foot, 13.0, 13.0, -1.0)
	var elbow := _ik(shoulder, hand, 11.0, 11.0, 1.0)

	return {
		"S": S,
		"origin": origin,
		"scl": scl,
		"spring_bot": spring_bot,
		"spring_top": spring_top,
		"handle": handle,
		"footrest": footrest,
		"foot": foot,
		"hip": hip,
		"shoulder": shoulder,
		"head": head,
		"hand": hand,
		"knee": knee,
		"elbow": elbow,
	}


func _update_terrain_collision() -> void:
	if not is_instance_valid(_terrain_shape) or _terrain_capsule == null:
		return
	var S := draw_scale
	var feet := Vector2(0, feet_y)
	var pivot := Vector2(0, -36.0 * pivot_blend * S)
	var origin := feet + pivot - pivot.rotated(angle)

	# Smalle, gladde capsule ruim binnen het silhouet (voorkomt schamp-hits op randen)
	var r := 2.4 * S * hitbox_forgiveness
	var total_h := 68.0 * S
	_terrain_capsule.radius = r
	_terrain_capsule.height = maxf(total_h, r * 2.0)
	_terrain_shape.position = origin + Vector2(0, -total_h * 0.5).rotated(angle)
	_terrain_shape.rotation = angle


func _set_capsule_segment(idx: int, p1: Vector2, p2: Vector2, radius: float, origin: Vector2, rot: float, scl: Vector2) -> void:
	if idx >= _hitbox_shapes.size():
		return
	var a := origin + (p1 * scl).rotated(rot)
	var b := origin + (p2 * scl).rotated(rot)
	var diff := b - a
	var dist := diff.length()
	var cs := _hitbox_shapes[idx]
	var cap := _hitbox_capsules[idx]
	cs.position = (a + b) * 0.5
	cs.rotation = (diff.angle() + PI * 0.5) if dist > 0.001 else rot
	cap.radius = radius
	cap.height = dist + radius * 2.0


func _update_part_hitboxes() -> void:
	if _hitbox_shapes.size() < HITBOX_PART_COUNT:
		return
	var p := _get_pose_data()
	var S: float = p.S
	var f := hitbox_forgiveness
	var o: Vector2 = p.origin
	var scl: Vector2 = p.scl

	# 0: Rubberen dop onderaan
	_set_capsule_segment(0, Vector2(0, -3.5), Vector2(0, -0.5), 3.1 * S * f, o, angle, scl)
	# 1: Onderste metalen stang
	_set_capsule_segment(1, Vector2(0, -4), p.spring_bot, 1.5 * S * f, o, angle, scl)
	# 2: Rode veer-behuizing
	_set_capsule_segment(2, p.spring_bot, p.spring_top, 3.4 * S * f, o, angle, scl)
	# 3: Bovenste metalen stang
	_set_capsule_segment(3, p.spring_top, p.handle, 1.5 * S * f, o, angle, scl)
	# 4: Stuur (uiteinden iets ingekort zodat schampen niet direct doodt)
	_set_capsule_segment(4, p.handle + Vector2(-5.5, 0), p.handle + Vector2(5.0, 0), 1.5 * S * f, o, angle, scl)
	# 5: Voetsteun (uiteinden iets ingekort)
	_set_capsule_segment(5, p.footrest + Vector2(-4.5, 0), p.footrest + Vector2(4.5, 0), 1.4 * S * f, o, angle, scl)
	# 6: Romp
	_set_capsule_segment(6, p.shoulder, p.hip, 2.2 * S * f, o, angle, scl)
	# 7: Bovenbeen
	_set_capsule_segment(7, p.hip, p.knee, 2.1 * S * f, o, angle, scl)
	# 8: Onderbeen
	_set_capsule_segment(8, p.knee, p.foot, 2.1 * S * f, o, angle, scl)
	# 9: Bovenarm
	_set_capsule_segment(9, p.shoulder, p.elbow, 2.0 * S * f, o, angle, scl)
	# 10: Onderarm
	_set_capsule_segment(10, p.elbow, p.hand, 2.0 * S * f, o, angle, scl)
	# 11: Hoofd
	_set_capsule_segment(11, p.head, p.head, 5.6 * S * f, o, angle, scl)
	# 12: Gele helm-koepel
	_set_capsule_segment(12, p.head + Vector2(-2.0, -3.0), p.head + Vector2(2.0, -3.0), 4.3 * S * f, o, angle, scl)
	# 13: Gele helmklep (voorste puntje vergevend ingekort)
	_set_capsule_segment(13, p.head + Vector2(-5.5, 0.5), p.head + Vector2(7.5, 0.5), 1.1 * S * f, o, angle, scl)


func _update_all_collisions() -> void:
	_update_terrain_collision()
	_update_part_hitboxes()


func _draw():
	for crack in active_cracks:
		var alpha = clamp(crack.life, 0.0, 1.0)
		var local_origin = to_local(crack.world_pos)
		for seg in crack.segments:
			draw_line(local_origin + seg[0], local_origin + seg[1], Color(0.1, 0.1, 0.12, alpha), 2.5)

	if is_dead:
		return

	var p := _get_pose_data()
	var S: float = p.S
	var col_black = Color(0.05, 0.05, 0.05)
	var col_metal = Color(0.72, 0.72, 0.78)
	var col_dark = Color(0.25, 0.05, 0.05)
	var col_spring = Color(0.85, 0.15, 0.15)
	var col_helmet = Color(1.0, 0.85, 0.0)

	draw_set_transform(p.origin, angle, p.scl)

	var spring_bot: Vector2 = p.spring_bot
	var spring_top: Vector2 = p.spring_top
	var handle: Vector2 = p.handle
	var footrest: Vector2 = p.footrest

	draw_line(Vector2(0, -4), spring_bot, col_metal, 3.0)
	draw_rect(Rect2(-3.5, -4, 7, 4), col_black)
	draw_line(handle, spring_top, col_metal, 3.0)

	var spring_h = spring_bot.y - spring_top.y
	draw_rect(Rect2(-4, spring_top.y, 8, spring_h), col_dark)

	var coils = 9
	for i in range(coils):
		var y0 = spring_top.y + spring_h * (float(i) / coils)
		var y1 = y0 + spring_h / coils * 0.7
		draw_line(Vector2(-3.5, y1), Vector2(3.5, y0), col_spring, 2.0)

	draw_line(handle + Vector2(-7, 0), handle + Vector2(6, 0), col_metal, 3.0)
	draw_circle(handle + Vector2(-7, 0), 1.8, col_black)
	draw_circle(handle + Vector2(6, 0), 1.8, col_black)
	draw_line(footrest + Vector2(-6, 0), footrest + Vector2(6, 0), col_metal, 3.0)

	var t = 4.5
	var limbs = [
		[p.shoulder, p.hip],
		[p.hip, p.knee],
		[p.knee, p.foot],
		[p.shoulder, p.elbow],
		[p.elbow, p.hand],
	]

	for l in limbs:
		draw_line(l[0], l[1], col_black, t)
		draw_circle(l[0], t / 2.0, col_black)
		draw_circle(l[1], t / 2.0, col_black)

	var head: Vector2 = p.head
	draw_circle(head, 6.0, col_black)

	var pts = PackedVector2Array()
	for i in range(13):
		var a = PI + PI * i / 12.0
		pts.append(head + Vector2(cos(a), sin(a)) * 7.5 + Vector2(0, 0.5))

	draw_colored_polygon(pts, col_helmet)
	draw_line(head + Vector2(-8, 0.5), head + Vector2(11, 0.5), col_helmet, 2.5)

	if Engine.is_editor_hint() and show_collision_guide:
		for i in range(_hitbox_shapes.size()):
			var cs := _hitbox_shapes[i]
			var cap := _hitbox_capsules[i]
			_draw_capsule_outline(cs.position, cs.rotation, cap.radius, cap.height, Color(0, 1, 0, 0.85))
		if is_instance_valid(_terrain_shape) and _terrain_capsule != null:
			_draw_capsule_outline(_terrain_shape.position, _terrain_shape.rotation, _terrain_capsule.radius, _terrain_capsule.height, Color(0.2, 0.9, 1.0, 0.7))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(Vector2(-14.0 * S, feet_y), Vector2(14.0 * S, feet_y), Color(1, 0.3, 0.3, 0.9), 2.0)


func _draw_capsule_outline(pos: Vector2, rot: float, radius: float, height: float, color: Color) -> void:
	draw_set_transform(pos, rot, Vector2.ONE)
	var half_h := maxf(0.0, height * 0.5 - radius)
	draw_arc(Vector2(0, -half_h), radius, PI, TAU, 16, color, 2.0)
	draw_arc(Vector2(0, half_h), radius, 0.0, PI, 16, color, 2.0)
	draw_line(Vector2(-radius, -half_h), Vector2(-radius, half_h), color, 2.0)
	draw_line(Vector2(radius, -half_h), Vector2(radius, half_h), color, 2.0)


func _ik(root: Vector2, target: Vector2, a: float, b: float, bend: float) -> Vector2:
	var to_target = target - root
	var dist = clamp(to_target.length(), 0.001, a + b - 0.01)
	var along = to_target.normalized()
	var x = (dist * dist + a * a - b * b) / (2.0 * dist)
	var h = sqrt(max(a * a - x * x, 0.0))
	var side = Vector2(-along.y, along.x) * bend
	return root + along * x + side * h


func check_trap_collision() -> void:
	if not has_started or is_dead or level_finished:
		return

	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()

		if collider is TileMapLayer:
			var tile_map: TileMapLayer = collider
			var collision_point = collision.get_position() - (collision.get_normal() * 4.0)
			var tile_pos: Vector2i = tile_map.local_to_map(tile_map.to_local(collision_point))
			var tile_data = tile_map.get_cell_tile_data(tile_pos)

			if tile_data and tile_data.get_custom_data("is_trap") == true:
				die()
				break


# splat_normal = richting van de muur waar je tegenaan knalt (leeg = gewone explosie)
func die(splat_normal: Vector2 = Vector2.ZERO):
	if is_dead or level_finished:
		return

	is_dead = true
	is_charging = false
	is_big_jump = false
	is_launched = false
	PokiEvents.player_died()

	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")

	queue_redraw()
	velocity = Vector2.ZERO

	var ds_player := _get_player("death_sound")
	if death_sounds.size() > 0 and ds_player:
		var random_index = randi() % death_sounds.size()
		ds_player.stream = death_sounds[random_index]
		ds_player.play()

	if has_node("DeathEffect"):
		if splat_normal != Vector2.ZERO:
			$DeathEffect.trigger_splat(splat_normal)
		else:
			$DeathEffect.trigger()

	await get_tree().create_timer(1.5).timeout
	respawn()


func respawn() -> void:
	is_dead = false

	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")

	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStop")

	global_position = spawn_position
	velocity = Vector2.ZERO
	is_charging = false
	is_big_jump = false
	is_launched = false
	current_jump_charge = 0.0
	angle = 0.0
	angular_vel = 0.0
	pivot_blend = 0.0
	tuck = 0.0
	was_on_floor = false
	visual_stretch = 0.0
	squash = 0.0
	charge_changed.emit(0.0)
	_update_all_collisions()
	reset_physics_interpolation()

	if has_node("DeathEffect"):
		$DeathEffect.hide_effect()

	has_started = false
	queue_redraw()
	respawned.emit()


func _on_finish_button_body_entered(body: Node2D) -> void:
	if body != self and not body is CharacterBody2D or level_finished:
		return

	level_finished = true
	_play_sound("victory_sound")

	has_started = false
	velocity = Vector2.ZERO
	is_charging = false
	current_jump_charge = 0.0
	charge_changed.emit(0.0)

	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStop")

	# --- 1. Sterren = aantal opgepakte sterren deze poging (0-3) ---
	var earned_stars = 0
	var star_display = get_tree().current_scene.find_child("StarDisplay", true, false)
	if star_display and star_display.has_method("get_collected"):
		earned_stars = star_display.get_collected()

	# --- 2. Save Score ---
	PokiEvents.level_completed(earned_stars)
	GameManager.save_level_stars(GameManager.current_level, earned_stars)

	print("Level completed in ", snapped(level_timer, 0.01), "s! Stars: ", earned_stars)

	# --- 3. Show Result Panel & Advance ---
	show_level_complete_popup(earned_stars)


func show_level_complete_popup(earned_stars: int) -> void:
	result_canvas = CanvasLayer.new()
	result_canvas.name = "ResultCanvas"
	result_canvas.layer = 100
	result_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene.add_child(result_canvas)

	var dim_overlay = ColorRect.new()
	dim_overlay.name = "DimOverlay"
	dim_overlay.color = Color(0, 0, 0, 0)
	dim_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_canvas.add_child(dim_overlay)

	var bg_tween = create_tween()
	bg_tween.tween_property(dim_overlay, "color:a", 0.45, 0.4).set_ease(Tween.EASE_OUT)

	result_popup = Level_Complete_Panel.instantiate()
	result_popup.process_mode = Node.PROCESS_MODE_ALWAYS
	result_canvas.add_child(result_popup)
	Palettes.kleur_popup(result_popup, Palettes.voor_level(GameManager.current_level))

	await get_tree().process_frame
	await get_tree().process_frame
	result_popup.call("show_results", earned_stars >= 1, earned_stars >= 2, earned_stars >= 3)

	get_tree().paused = true
	await get_tree().create_timer(1.8 + (earned_stars * 0.4)).timeout
	get_tree().paused = false
	go_to_next_level()


func go_to_next_level() -> void:
	var detected := _get_scene_level_number()
	if detected != -1:
		var next_path := "res://Scenes/Level" + str(detected + 1) + ".tscn"
		if ResourceLoader.exists(next_path):
			if has_node("/root/GameManager"):
				var gm = get_node("/root/GameManager")
				if "current_level" in gm:
					gm.current_level = detected + 1
			get_tree().call_deferred("change_scene_to_file", next_path)
			return

	if has_node("/root/GameManager"):
		var gm = get_node("/root/GameManager")
		if gm.has_method("next_level"):
			gm.call_deferred("next_level")