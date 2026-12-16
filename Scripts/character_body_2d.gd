@tool
extends CharacterBody2D

const Level_Complete_Panel: PackedScene = preload("res://Scenes/LevelComplete.tscn")
const Palettes = preload("res://Scripts/palettes.gd")

var eerste_sprong: bool = false
var finish_marge: float = 105.0
var finish_punt: Vector2 = Vector2.ZERO
signal mooie_landing(flip: bool)
var rust_tijd: float = 0.0
var helm_tijd: float = 0.0
var draai_start: float = 0.0
var helm_wiebelt: bool = false
var kleuren: LevelKleuren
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
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")

# --- Speed & Movement ---
@export var move_speed: float = 500.0
@export var air_acceleration: float = 2000.0
@export var air_friction: float = 390.0
@export var ground_friction: float = 3200.0

# --- Jumping & Hopping ---
@export var min_jump_force: float = -300.0
@export var max_jump_force: float = -1000.0
@export var charge_rate: float = 1550.0
@export var auto_hop_force: float = -220.0

# --- Momentum, Small Platform Landing & Ledge ---
@export_group("Momentum & Landing Assist")
@export_range(0.0, 1.0, 0.05) var charge_momentum_keep: float = 0.85
@export var charge_momentum_buffer: float = 0.38
@export_range(0.0, 0.6, 0.05) var jump_momentum_bonus: float = 0.18
@export var air_steer_max_speed: float = 330.0
@export var max_air_horizontal_speed: float = 520.0
@export var air_release_brake: float = 2.2
@export_range(0.0, 0.95, 0.05) var landing_brake_strength: float = 0.65
@export var landing_grip_time: float = 0.16
@export var landing_edge_nudge_px: float = 14.0
@export var hop_charge_grace_dist: float = 40.0
@export var release_ground_grace_dist: float = 32.0
@export var coyote_time: float = 0.22
@export var jump_buffer_time: float = 0.12
@export var release_buffer_time: float = 0.16
@export var ledge_pullup_max_height: float = 48.0

# --- Flips, Air Lean & Ground Recovery ---
@export_group("Flips & Landing")
@export var aim_max_angle_deg: float = 38.0
@export var aim_turn_speed: float = 26.0
@export var air_max_lean_deg: float = 42.0
@export var air_lean_speed: float = 18.0
@export var flip_hold_delay: float = 0.3
@export var flip_spin_acceleration: float = 30.0
@export var max_flip_spin_speed: float = 7.2
@export var spin_damping: float = 18.0
@export var air_upright_speed: float = 13.0
@export var big_jump_air_control: float = 0.29
@export var land_tolerance_deg: float = 58.0
@export var bad_landing_kills: bool = false
@export var fallen_getup_speed: float = 5.2
@export var fallen_slide_speed: float = 160.0
@export var fallen_pop_force: float = -480.0

var current_jump_charge: float = 0.0
var is_charging: bool = false

# --- Gelanceerd door wreckingball ---
@export_group("Launch")
@export var launch_gravity_scale: float = 0.3
@export var launch_fly_time: float = 1.5
@export var wrecking_hitstop_time: float = 0.15
@export var launch_shake_strength: float = 7.0
@export var splat_hitstop_time: float = 0.1
@export var splat_shake_strength: float = 20.0
@export var splat_shake_duration: float = 0.5
var is_launched: bool = false
var launch_timer: float = 0.0

var _shake_time: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _is_shaking: bool = false
var _hitstop_token: int = 0

# --- Trampoline (Scripts/trampoline.gd) ---
@export_group("Trampoline")
@export var spring_gravity_scale: float = 1.6
@export var spring_air_speed: float = 0.4
@export var spring_air_control: float = 0.5
var is_springing: bool = false
var spring_timer: float = 0.0

# --- Hulp bij het landen op een rand ---
@export var rand_hulp_afstand: float = 15.0
@export var rand_hulp_duw: float = 11.0
@export var rand_hulp_demp: float = 0.35
@export var rand_hulp_settel: float = 0.24
var _settel: float = 0.0

# --- Rotation & Landing State ---
var angle: float = 0.0
var angular_vel: float = 0.0
var is_big_jump: bool = false
var is_flipping: bool = false
var was_on_floor: bool = false
var pivot_blend: float = 0.0
var tuck: float = 0.0
var just_released_charge: bool = false
var is_fallen: bool = false
var _air_hold_timer: float = 0.0
var _air_hold_dir: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _charged_release_buffer_timer: float = 0.0
var _buffered_jump_charge: float = 0.0
var _charge_momentum_timer: float = 0.0
var _landing_grip_timer: float = 0.0
var _landing_grip_dir: float = 0.0
var _terrain_radius_blend: float = 0.0
var _has_landing_shadow: bool = false
var _landing_shadow_world: Vector2 = Vector2.ZERO
var _landing_shadow_alpha: float = 0.0

# --- Ground Cracks ---
var active_cracks: Array = []

# --- Dynamic Drawing & Hitbox Variables ---
@export_group("Drawing & Hitboxes")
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
@export_range(0.4, 1.0, 0.05) var death_hitbox_scale: float = 0.68:
	set(v):
		death_hitbox_scale = v
		_update_all_collisions()
		queue_redraw()
@export_range(0.35, 1.0, 0.05) var pogo_death_scale: float = 0.55:
	set(v):
		pogo_death_scale = v
		_update_all_collisions()
		queue_redraw()
@export var show_landing_shadow: bool = true:
	set(v):
		show_landing_shadow = v
		queue_redraw()
@export var show_collision_guide: bool = true:
	set(v):
		show_collision_guide = v
		queue_redraw()

var is_facing_right: bool = true
var visual_stretch: float = 0.0
var squash: float = 0.0

# --- 1) Gladde terreincapsule (voor vloer, muren en plafonds) ---
var _terrain_shape: CollisionShape2D = null
var _terrain_capsule: CapsuleShape2D = null

# --- 2) Dodelijke hitbox van Pat zelf (7 onderdelen) ---
var _body_hitbox_area: Area2D = null
var _body_shapes: Array[CollisionShape2D] = []
var _body_capsules: Array[CapsuleShape2D] = []
const BODY_PART_COUNT := 7

# --- 3) Vergevende kern-hitbox van de pogostick (3 onderdelen; dop/stuur/voetsteun zijn veilig) ---
var _pogo_hitbox_area: Area2D = null
var _pogo_shapes: Array[CollisionShape2D] = []
var _pogo_capsules: Array[CapsuleShape2D] = []
const POGO_PART_COUNT := 3

# --- Camera ---
@export var camera_node: Camera2D

# --- Time ---
var level_timer: float = 0.0
signal respawned
@export var auto_next_delay: float = 2.0


func _ready():
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 8.0
	safe_margin = 0.2

	_setup_collisions()

	if Engine.is_editor_hint():
		queue_redraw()
		return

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


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _is_shaking:
		return
	if get_tree().paused or camera_node == null:
		if camera_node:
			camera_node.offset = Vector2.ZERO
		_is_shaking = false
		return

	var unscaled_delta: float = delta / maxf(Engine.time_scale, 0.001)
	_shake_time = maxf(0.0, _shake_time - unscaled_delta)

	if _shake_time > 0.0 and _shake_duration > 0.0:
		var progress: float = _shake_time / _shake_duration
		var current_amp: float = _shake_strength * progress * progress
		camera_node.offset = Vector2(
			randf_range(-current_amp, current_amp),
			randf_range(-current_amp, current_amp)
		)
	else:
		camera_node.offset = Vector2.ZERO
		_is_shaking = false


func _trigger_screen_shake(strength: float, duration: float) -> void:
	if camera_node == null or strength <= 0.0 or duration <= 0.0:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_time = duration
	_is_shaking = true


func _trigger_hitstop(duration: float, slow_scale: float = 0.04) -> void:
	if duration <= 0.0:
		return
	_hitstop_token += 1
	var token := _hitstop_token
	Engine.time_scale = slow_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	if token == _hitstop_token and is_inside_tree() and not get_tree().paused:
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	_hitstop_token += 1
	Engine.time_scale = 1.0


func _setup_collisions() -> void:
	var old_pill := get_node_or_null("PlayerCollision")
	if old_pill:
		old_pill.queue_free()

	if is_instance_valid(_terrain_shape):
		_terrain_shape.queue_free()
	if is_instance_valid(_body_hitbox_area):
		_body_hitbox_area.queue_free()
	if is_instance_valid(_pogo_hitbox_area):
		_pogo_hitbox_area.queue_free()

	# 1. Gladde terreincapsule op CharacterBody2D
	_terrain_shape = CollisionShape2D.new()
	_terrain_shape.name = "TerrainCapsule"
	_terrain_capsule = CapsuleShape2D.new()
	_terrain_shape.shape = _terrain_capsule
	add_child(_terrain_shape)

	# 2. Dodelijke hitbox op Pat's lichaam (naam "BodyHitbox" blijft behouden voor StarPickup e.d.)
	_body_hitbox_area = Area2D.new()
	_body_hitbox_area.name = "BodyHitbox"
	_body_hitbox_area.collision_layer = 0
	_body_hitbox_area.collision_mask = collision_mask
	_body_hitbox_area.monitorable = false
	_body_hitbox_area.monitoring = true
	add_child(_body_hitbox_area)

	_body_shapes.clear()
	_body_capsules.clear()
	for i in range(BODY_PART_COUNT):
		var cs := CollisionShape2D.new()
		var cap := CapsuleShape2D.new()
		cs.shape = cap
		_body_hitbox_area.add_child(cs)
		_body_shapes.append(cs)
		_body_capsules.append(cap)

	# 3. Vergevende kern-hitbox van de pogostick (zonder rubberdop, stuur en voetsteun)
	_pogo_hitbox_area = Area2D.new()
	_pogo_hitbox_area.name = "PogoHitbox"
	_pogo_hitbox_area.collision_layer = 0
	_pogo_hitbox_area.collision_mask = collision_mask
	_pogo_hitbox_area.monitorable = false
	_pogo_hitbox_area.monitoring = true
	add_child(_pogo_hitbox_area)

	_pogo_shapes.clear()
	_pogo_capsules.clear()
	for i in range(POGO_PART_COUNT):
		var cs := CollisionShape2D.new()
		var cap := CapsuleShape2D.new()
		cs.shape = cap
		_pogo_hitbox_area.add_child(cs)
		_pogo_shapes.append(cs)
		_pogo_capsules.append(cap)

	if not Engine.is_editor_hint():
		_body_hitbox_area.area_entered.connect(_on_hazard_area_entered)
		_body_hitbox_area.body_shape_entered.connect(_on_hazard_body_shape_entered)
		_pogo_hitbox_area.area_entered.connect(_on_hazard_area_entered)
		_pogo_hitbox_area.body_shape_entered.connect(_on_hazard_body_shape_entered)

	_update_all_collisions()


func _on_hazard_area_entered(area: Area2D) -> void:
	if is_dead or level_finished or not has_started:
		return
	var obj := area.get_parent()
	if obj == null:
		return
	if "launch_power" in obj and obj.has_method("_on_ball_hit"):
		obj._on_ball_hit(self)
	elif "teeth" in obj or obj.has_method("_on_body_entered"):
		die()


func _on_hazard_body_shape_entered(body_rid: RID, body: Node2D, _body_shape_index: int, _local_shape_index: int) -> void:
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


func begin_rit() -> void:
	is_intro_playing = true
	has_started = false
	if camera_node:
		camera_node.pan_speed = 0.70
		camera_node.play_finish_preview(_klaar_voor_start)
	else:
		_klaar_voor_start()


func _klaar_voor_start() -> void:
	is_intro_playing = false
	has_seen_intro = true


func _start_gameplay() -> void:
	if has_started:
		return
	has_started = true
	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStart")


func _input(event):
	if level_finished or Engine.is_editor_hint():
		return

	if has_started and not is_dead and event.is_action_pressed("ui_cancel"):
		pause_game()
		return

	if kleuren and event is InputEventKey and event.keycode == KEY_C:
		return
	var is_key_press = event is InputEventKey and event.pressed and not event.echo
	var is_click = event is InputEventMouseButton and event.pressed
	var is_touch = event is InputEventScreenTouch and event.pressed

	if is_intro_playing and not is_dead and (is_key_press or is_click or is_touch):
		if event is InputEventKey and event.keycode == KEY_ESCAPE:
			return
		if camera_node and camera_node.has_method("sla_over"):
			camera_node.sla_over()
		_klaar_voor_start()
		_start_gameplay()
		return

	if not has_started and not is_dead and not is_intro_playing and (is_key_press or is_click or is_touch):
		if event is InputEventKey and event.keycode == KEY_ESCAPE:
			return

		if not has_seen_intro and camera_node and camera_node.has_method("play_finish_preview"):
			is_intro_playing = true
			camera_node.play_finish_preview(func():
				_klaar_voor_start()
				_start_gameplay()
			)
		else:
			_start_gameplay()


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


func _get_pogo_tip_local() -> Vector2:
	var feet = Vector2(0, feet_y)
	var pivot = Vector2(0, -36.0 * pivot_blend * draw_scale)
	return feet + pivot - pivot.rotated(angle)


func _update_max_jump_particles_transform() -> void:
	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.position = _get_pogo_tip_local()
		$MaxJumpParticles.rotation = angle


# Feest bij de finishvlag: drie wolkjes confetti vanaf de vlag.
func _vier_finish() -> void:
	if not has_node("/root/Spark"):
		return
	var vlag: Node2D = null
	if get_tree() and get_tree().current_scene:
		vlag = get_tree().current_scene.get_node_or_null("FinishFlag") as Node2D
	var plek: Vector2 = (vlag.global_position + Vector2(24.0, -110.0)) if vlag != null else global_position
	var confetti: Array = [Color(1.0, 0.85, 0.25), Color(0.30, 0.80, 1.0), Color(1.0, 0.45, 0.55)]
	for i in 3:
		get_node("/root/Spark").call("burst", plek + Vector2(randf_range(-45.0, 60.0), randf_range(-40.0, 20.0)), {
			"amount": 24,
			"color": confetti[i],
			"color2": Color(1, 1, 1, 0.0),
			"speed": 220.0,
			"lifetime": 1.1,
			"size": 6.0,
			"gravity": 320.0,
			"damping": 1.6,
			"spread": PI * 2.0,
			"direction": -PI / 2.0
		})


# Alleen true als echt de punt van de pogostick op de grond staat (voorkomt zweven bij auto-hop)
func _is_pogo_tip_on_floor() -> bool:
	if not is_on_floor() or is_fallen:
		return false
	if absf(wrapf(angle, -PI, PI)) > deg_to_rad(land_tolerance_deg):
		return false
	var tip_threshold_y: float = feet_y - 8.0 * draw_scale
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_normal().y < -0.55:
			var local_hit := to_local(col.get_position())
			if local_hit.y >= tip_threshold_y:
				return true
	return false


# Chargen mag altijd (ook naast een edge of mid-jump), behalve als je op je rug ligt
func _can_start_charge() -> bool:
	return not is_fallen


# Forgiving grond-check bij het loslaten van een sprong:
# - Staat op de grond (ook op hoeken/randjes waar is_on_floor() true is)
# - Of binnen coyote_time na het verlaten van een rand
# - Of heel vlak boven de vloer tijdens een lage loop-hop
func _can_release_jump() -> bool:
	if is_fallen:
		return false
	if absf(wrapf(angle, -PI, PI)) > deg_to_rad(land_tolerance_deg + 8.0):
		return false
	if is_on_floor() or _coyote_timer > 0.0:
		return true
	if not is_big_jump and release_ground_grace_dist > 0.0:
		return test_move(global_transform, Vector2(0.0, release_ground_grace_dist))
	return false


# Hoek van de terreincapsule: op de grond beperkt zodat mikken je nooit van een muur wegduwt
func _get_terrain_angle() -> float:
	if not is_fallen and is_on_floor() and not is_big_jump:
		return clampf(wrapf(angle, -PI, PI), -0.18, 0.18)
	return angle


# Laagste lokale Y-punt van de terreincapsule in zijn huidige stand
func _get_capsule_lowest_local_y() -> float:
	if _terrain_capsule == null or not is_instance_valid(_terrain_shape):
		return feet_y
	var r: float = _terrain_capsule.radius
	var half_span: float = maxf(0.0, _terrain_capsule.height * 0.5 - r)
	var t_angle: float = _get_terrain_angle()
	var center_y: float = _terrain_shape.position.y
	return center_y + absf(cos(t_angle)) * half_span + r


# Draait Pat op de grond zonder dat hij in de vloer zakt of na een val boven de grond zweeft
func _set_grounded_pose(new_angle: float, new_pivot: float) -> void:
	var old_world_bottom: float = global_position.y + _get_capsule_lowest_local_y()
	angle = new_angle
	pivot_blend = new_pivot
	_update_terrain_collision()

	var new_world_bottom: float = global_position.y + _get_capsule_lowest_local_y()
	var delta_y: float = old_world_bottom - new_world_bottom
	if delta_y < -0.01:
		var lift: float = -delta_y
		if lift > 4.0:
			var check_xform := global_transform.translated(Vector2(0.0, -4.0))
			if test_move(check_xform, Vector2(0.0, -(lift - 4.0))):
				return
		global_position.y += delta_y
	elif delta_y > 0.01:
		move_and_collide(Vector2(0.0, delta_y))


# Als Pat tijdens een grote sprong net op een paar pixels na de rand van een platform mist, trek hem erop
func _try_landing_edge_nudge(direction: float) -> void:
	if not is_big_jump or is_fallen or is_on_floor() or landing_edge_nudge_px <= 0.0:
		return
	if velocity.y < 80.0:
		return
	if absf(wrapf(angle, -PI, PI)) > deg_to_rad(land_tolerance_deg):
		return
	if test_move(global_transform, Vector2(0.0, 28.0)):
		return

	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return

	var dirs: Array[float] = []
	if direction > 0.0:
		dirs = [1.0]
	elif direction < 0.0:
		dirs = [-1.0]
	elif velocity.x >= 0.0:
		dirs = [1.0, -1.0]
	else:
		dirs = [-1.0, 1.0]

	var raised_xform := global_transform.translated(Vector2(0.0, -10.0))
	for d in dirs:
		var step: float = 6.0
		while step <= landing_edge_nudge_px:
			var offset := Vector2(d * step, 0.0)
			if not test_move(raised_xform, offset):
				var candidate_xform := raised_xform.translated(offset)
				if test_move(candidate_xform, Vector2(0.0, 16.0)):
					var ray_from := candidate_xform.origin + Vector2(0.0, feet_y - 6.0)
					var ray_to := ray_from + Vector2(0.0, 22.0)
					var query := PhysicsRayQueryParameters2D.create(ray_from, ray_to, collision_mask, [get_rid()])
					var hit := space_state.intersect_ray(query)
					if not hit.is_empty():
						var collider = hit.collider
						if collider is TileMapLayer:
							var tile_map: TileMapLayer = collider
							var tile_pos: Vector2i = tile_map.local_to_map(tile_map.to_local(hit.position + Vector2(0.0, 4.0)))
							var tile_data := tile_map.get_cell_tile_data(tile_pos)
							if tile_data and tile_data.get_custom_data("is_trap") == true:
								break
						move_and_collide(offset)
						velocity.x *= 0.35
						return
			step += 4.0


# Gecontroleerde Ledge Vault zodat Pat OP een smal platform landt i.p.v. eroverheen te schieten
func _try_pogo_ledge_pullup(direction: float) -> void:
	if is_fallen or ledge_pullup_max_height <= 0.0:
		return
	if absf(wrapf(angle, -PI, PI)) > deg_to_rad(68.0):
		return

	var push_dir: float = signf(direction) if direction != 0.0 else (signf(velocity.x) if absf(velocity.x) > 90.0 else 0.0)
	if push_dir == 0.0:
		return

	var hit_col: KinematicCollision2D = null
	var min_contact_y: float = feet_y - ledge_pullup_max_height - 4.0
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_normal().x * push_dir < -0.25:
			var local_hit := to_local(col.get_position())
			if local_hit.y >= min_contact_y:
				hit_col = col
				break

	var has_front_obstacle := hit_col != null
	if not has_front_obstacle and not is_on_floor() and velocity.y > -240.0:
		has_front_obstacle = test_move(global_transform, Vector2(push_dir * 8.0, 0.0))

	if not has_front_obstacle:
		return

	var found_height: float = -1.0
	var h: float = 8.0
	while h <= ledge_pullup_max_height:
		if not test_move(global_transform, Vector2(0.0, -h)):
			var raised_xform := global_transform.translated(Vector2(0.0, -h))
			if not test_move(raised_xform, Vector2(push_dir * 12.0, 0.0)):
				var landed_xform := raised_xform.translated(Vector2(push_dir * 12.0, 0.0))
				if test_move(landed_xform, Vector2(0.0, 16.0)):
					found_height = h
					break
		h += 4.0

	if found_height < 0.0:
		return

	# Trek de speler niet automatisch op een spike-tile
	if hit_col != null:
		var collider := hit_col.get_collider()
		if collider is TileMapLayer:
			var tile_map: TileMapLayer = collider
			var probe_world := hit_col.get_position() + Vector2(push_dir * 8.0, -found_height + 4.0)
			var tile_pos: Vector2i = tile_map.local_to_map(tile_map.to_local(probe_world))
			var tile_data := tile_map.get_cell_tile_data(tile_pos)
			if tile_data and tile_data.get_custom_data("is_trap") == true:
				return

	# Plaats Pat netjes op de rand met een klein hopje en landingsgrip zodat hij niet doorschiet
	move_and_collide(Vector2(0.0, -found_height))
	move_and_collide(Vector2(push_dir * 8.0, 0.0))

	is_big_jump = false
	is_flipping = false
	_air_hold_timer = 0.0
	angular_vel = 0.0
	_landing_grip_timer = landing_grip_time
	_landing_grip_dir = push_dir
	velocity.y = -110.0
	velocity.x = push_dir * 85.0
	visual_stretch = 0.25
	squash = -0.1

	_spawn_pogo_cloud({
		"amount": 6,
		"color": Color(1, 1, 1, 0.8),
		"color2": Color(1, 1, 1, 0),
		"speed": 65.0,
		"lifetime": 0.32,
		"size": 4.5,
		"gravity": 140.0,
		"damping": 4.0,
		"spread": PI * 0.7,
		"direction": PI / 2.0
	})


func _execute_charged_jump(charge_force: float) -> void:
	var jump_ratio = inverse_lerp(min_jump_force, max_jump_force, charge_force)

	var jump_vec := Vector2(0.0, charge_force).rotated(angle)
	var same_dir_bonus: float = 0.0
	if velocity.x != 0.0 and signf(velocity.x) == signf(jump_vec.x):
		same_dir_bonus = velocity.x * jump_momentum_bonus
	var launch_vx: float = clampf(jump_vec.x * 0.90 + same_dir_bonus, -max_air_horizontal_speed, max_air_horizontal_speed)

	velocity = Vector2(launch_vx, jump_vec.y)
	is_charging = false
	just_released_charge = true
	current_jump_charge = 0.0
	_buffered_jump_charge = 0.0
	_charged_release_buffer_timer = 0.0
	charge_changed.emit(0.0)
	visual_stretch = -0.4
	squash = -0.2
	draai_start = angle
	is_big_jump = true
	is_flipping = false
	_air_hold_timer = 0.0
	_air_hold_dir = 0.0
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

	if jump_ratio >= 0.99 and has_node("MaxJumpParticles"):
		_update_max_jump_particles_transform()
		$MaxJumpParticles.trigger()


func _update_landing_shadow() -> void:
	_has_landing_shadow = false
	if Engine.is_editor_hint() or is_dead or is_on_floor() or not show_landing_shadow:
		return
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return

	var feet_world := global_position + Vector2(0.0, feet_y)
	var max_dist := 650.0
	var query := PhysicsRayQueryParameters2D.create(feet_world, feet_world + Vector2(0.0, max_dist), collision_mask, [get_rid()])
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		var dist: float = feet_world.distance_to(hit.position)
		if dist > 32.0:
			_has_landing_shadow = true
			_landing_shadow_world = hit.position
			_landing_shadow_alpha = clampf(1.0 - (dist / max_dist), 0.12, 0.45)


func _physics_process(delta):
	if not Engine.is_editor_hint() and kleuren and not is_dead and not level_finished:
		if is_intro_playing and (Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right") or Input.is_action_pressed("charge_jump")):
			if camera_node and camera_node.has_method("sla_over"):
				camera_node.sla_over()
			_klaar_voor_start()
			_start_gameplay()
		helm_tijd = maxf(0.0, helm_tijd - delta)
		if is_intro_playing or not has_started or (has_started and is_on_floor() and absf(velocity.x) < 1 and not is_charging):
			rust_tijd += delta
			queue_redraw()
		else:
			rust_tijd = 0.0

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

	if _settel > 0.0:
		_settel = maxf(0.0, _settel - delta)

	if Engine.is_editor_hint():
		return
	if not has_started or is_dead or level_finished:
		return

	if is_launched:
		_launched_physics(delta)
		return

	var direction: float = Input.get_axis("move_left", "move_right")
	var charge_pressed: bool = Input.is_action_pressed("charge_jump")

	if Input.is_action_just_pressed("charge_jump"):
		_jump_buffer_timer = jump_buffer_time
		_charged_release_buffer_timer = 0.0
		_buffered_jump_charge = 0.0
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	if _charged_release_buffer_timer > 0.0:
		_charged_release_buffer_timer = maxf(0.0, _charged_release_buffer_timer - delta)
		if _charged_release_buffer_timer <= 0.0:
			_buffered_jump_charge = 0.0

	if not charge_pressed:
		just_released_charge = false

	# Landingsgrip: houdt Pat heel even stabiel op een smal platform als A/D nog van de sprong werd vastgehouden
	if _landing_grip_timer > 0.0:
		_landing_grip_timer = maxf(0.0, _landing_grip_timer - delta)
		if direction == 0.0 or signf(direction) != _landing_grip_dir or charge_pressed:
			_landing_grip_timer = 0.0

	var target_radius_blend: float = 1.0 if is_fallen else 0.0
	_terrain_radius_blend = move_toward(_terrain_radius_blend, target_radius_blend, 8.0 * delta)

	# --- Op je rug / zij gevallen ---
	if is_fallen:
		floor_snap_length = 8.0
		_fallen_physics(delta, direction, charge_pressed)
		return

	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	var tip_on_floor := _is_pogo_tip_on_floor()
	var charge_held: bool = charge_pressed or _jump_buffer_timer > 0.0
	var wants_charge: bool = charge_held and not just_released_charge and (is_charging or _can_start_charge())

	# 1. Gravity (extra zwaar tijdens een trampolinesprong)
	if not is_on_floor():
		var grav_mult: float = spring_gravity_scale if is_springing else (1.55 if (wants_charge and not is_big_jump and velocity.y > -120.0) else 1.0)
		velocity.y += gravity * grav_mult * delta

	# 2. Automatic small hop tijdens lopen (wacht tijdens landingsgrip/settel op smalle platforms)
	if tip_on_floor and velocity.y >= 0.0 and not wants_charge and direction != 0.0 and _landing_grip_timer <= 0.0 and _settel <= 0.0:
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
	if _landing_grip_timer > 0.0 and not wants_charge:
		velocity.x = move_toward(velocity.x, 0.0, ground_friction * 1.1 * delta)
	elif wants_charge and not is_big_jump:
		if direction != 0.0:
			is_facing_right = direction > 0.0

		var keeping_momentum: bool = (
			_charge_momentum_timer > 0.0
			and direction != 0.0
			and velocity.x != 0.0
			and signf(direction) == signf(velocity.x)
		)

		if keeping_momentum:
			_charge_momentum_timer = maxf(0.0, _charge_momentum_timer - delta)
			var glide_drag: float = (ground_friction * 0.14) if is_on_floor() else (air_friction * 0.6)
			velocity.x = move_toward(velocity.x, 0.0, glide_drag * delta)
		else:
			_charge_momentum_timer = 0.0
			var brake_rate: float = (ground_friction * 0.95) if is_on_floor() else (air_friction * 1.5)
			if direction != 0.0 and velocity.x != 0.0 and signf(direction) != signf(velocity.x):
				brake_rate *= 1.4
			velocity.x = move_toward(velocity.x, 0.0, brake_rate * delta)
	elif is_springing:
		# Trampolinesprong: recht omhoog met een beetje bijsturen
		if direction != 0.0:
			velocity.x = move_toward(velocity.x, direction * move_speed * spring_air_speed, air_acceleration * spring_air_control * delta)
			is_facing_right = direction > 0.0
		else:
			velocity.x = move_toward(velocity.x, 0.0, air_friction * delta)
	elif is_big_jump:
		if direction != 0.0:
			is_facing_right = direction > 0.0
			var steer_cap: float = air_steer_max_speed
			if signf(direction) == signf(velocity.x) and absf(velocity.x) > steer_cap:
				steer_cap = minf(absf(velocity.x), max_air_horizontal_speed)
			var target_air_vx: float = direction * steer_cap
			velocity.x = move_toward(velocity.x, target_air_vx, air_acceleration * big_jump_air_control * delta)
		else:
			# Sterkere luchtrem zodra je A/D loslaat om precies op een smal platform te landen
			velocity.x = move_toward(velocity.x, 0.0, air_friction * air_release_brake * delta)
	elif direction != 0.0:
		var max_spd: float = move_speed if is_on_floor() else (move_speed * 0.90)
		var accel: float = air_acceleration if is_on_floor() else (air_acceleration * 0.80)
		velocity.x = move_toward(velocity.x, direction * max_spd, accel * delta)
		is_facing_right = direction > 0.0
	else:
		var friction: float = ground_friction if is_on_floor() else (air_friction * air_release_brake)
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	# 4. Rotation (in de eerste les mag je rechts vasthouden zonder over de kop te gaan)
	if is_big_jump and eerste_sprong:
		_air_hold_timer = 0.0
		_air_hold_dir = 0.0
		is_flipping = false
		angular_vel = 0.0
		angle = lerp_angle(angle, direction * 0.10, 1.0 - exp(-air_lean_speed * delta))
	elif is_big_jump:
		if direction != 0.0:
			var dir_sign: float = signf(direction)
			if dir_sign != _air_hold_dir and not is_flipping:
				_air_hold_timer = 0.0
			_air_hold_dir = dir_sign
			_air_hold_timer += delta

			if _air_hold_timer >= flip_hold_delay:
				is_flipping = true

			if is_flipping:
				angular_vel = move_toward(angular_vel, direction * max_flip_spin_speed, flip_spin_acceleration * delta)
				angle = wrapf(angle + angular_vel * delta, -PI, PI)
			else:
				angular_vel = 0.0
				var target_lean: float = direction * deg_to_rad(air_max_lean_deg)
				angle = lerp_angle(angle, target_lean, 1.0 - exp(-air_lean_speed * delta))
		else:
			_air_hold_timer = 0.0
			_air_hold_dir = 0.0
			angular_vel = move_toward(angular_vel, 0.0, spin_damping * delta)
			angle = wrapf(angle + angular_vel * delta, -PI, PI)

			if absf(angle) <= deg_to_rad(land_tolerance_deg):
				is_flipping = false
				angle = lerp_angle(angle, 0.0, 1.0 - exp(-air_upright_speed * delta))
	else:
		_air_hold_timer = 0.0
		_air_hold_dir = 0.0
		is_flipping = false
		var target_ground: float = 0.0
		if wants_charge:
			target_ground = direction * deg_to_rad(24.0 if eerste_sprong else aim_max_angle_deg)
		else:
			target_ground = clampf(velocity.x / move_speed, -1.0, 1.0) * 0.18
		var next_angle := lerp_angle(angle, target_ground, 1.0 - exp(-aim_turn_speed * delta))
		if is_on_floor():
			_set_grounded_pose(next_angle, pivot_blend)
		else:
			angle = next_angle

	# 5. Jump charging and launch
	if wants_charge:
		_jump_buffer_timer = 0.0
		_landing_grip_timer = 0.0
		if not is_charging:
			is_charging = true
			current_jump_charge = min_jump_force
			if absf(velocity.x) > 40.0:
				var max_keep_vx: float = move_speed * charge_momentum_keep
				velocity.x = clampf(velocity.x, -max_keep_vx, max_keep_vx)
				_charge_momentum_timer = charge_momentum_buffer
			else:
				_charge_momentum_timer = 0.0

			if not _is_sound_playing("charge_sound") and not _is_sound_playing("charge_loop_sound"):
				_play_sound("charge_sound")
		else:
			current_jump_charge = maxf(current_jump_charge - charge_rate * delta, max_jump_force)

		var ratio: float = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)
		charge_changed.emit(ratio)

		if ratio >= 0.99:
			_stop_sound("charge_sound")
			_play_sound("charge_loop_sound", true)

	elif is_charging:
		_stop_sound("charge_sound")
		_stop_sound("charge_loop_sound")
		_charge_momentum_timer = 0.0

		if _can_release_jump():
			_execute_charged_jump(current_jump_charge)
		else:
			# Vlak vóór landing losgelaten? Onthoud de charge heel even tot de grond geraakt wordt
			if velocity.y > 0.0 and release_buffer_time > 0.0:
				_buffered_jump_charge = current_jump_charge
				_charged_release_buffer_timer = release_buffer_time
			is_charging = false
			just_released_charge = true
			current_jump_charge = 0.0
			charge_changed.emit(0.0)

	visual_stretch = move_toward(visual_stretch, 0.0, 8.0 * delta)
	squash = move_toward(squash, 0.0, 3.0 * delta)
	var target_tuck: float = 1.0 if is_flipping else (0.35 if is_big_jump else 0.0)
	tuck = move_toward(tuck, target_tuck, 8.0 * delta)

	floor_snap_length = 0.0 if (is_big_jump or velocity.y < 0.0) else 8.0

	_update_terrain_collision()
	_try_landing_edge_nudge(direction)
	move_and_slide()
	check_trap_collision()
	if is_dead:
		return

	if has_node("MaxJumpParticles") and $MaxJumpParticles.is_active and velocity.y >= 0.0:
		$MaxJumpParticles.stop_trail()

	if kleuren and _landt_op_finish():
		_voltooi_level()
		return

	_try_pogo_ledge_pullup(direction)

	# Trampolinesprong voorbij zodra je weer staat (vangnet: na 5 s hoe dan ook)
	if is_springing:
		spring_timer += delta
		if (is_on_floor() and velocity.y >= 0.0) or spring_timer > 5.0:
			is_springing = false

	var on_floor_now := is_on_floor()
	if on_floor_now and not was_on_floor:
		_on_land()
	was_on_floor = on_floor_now

	if _charged_release_buffer_timer > 0.0 and not is_fallen and not is_dead:
		if _can_release_jump():
			_execute_charged_jump(_buffered_jump_charge)

	if not is_fallen:
		var pivot_target: float = 0.0 if (on_floor_now or (is_charging and not is_big_jump)) else 1.0
		var next_pivot: float = move_toward(pivot_blend, pivot_target, 12.0 * delta)
		if on_floor_now:
			_set_grounded_pose(angle, next_pivot)
		else:
			pivot_blend = next_pivot

	_update_max_jump_particles_transform()
	_update_all_collisions()
	_update_landing_shadow()
	queue_redraw()


# --- Op je rug / zij geland: blijft liggen totdat de speler zelf overeind kantelt of omhoog popt ---
func _fallen_physics(delta: float, direction: float, charge_pressed: bool) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	visual_stretch = move_toward(visual_stretch, 0.0, 8.0 * delta)
	squash = move_toward(squash, 0.0, 4.0 * delta)
	tuck = move_toward(tuck, 0.25, 6.0 * delta)

	if direction != 0.0:
		is_facing_right = direction > 0.0
		var next_angle: float = move_toward(wrapf(angle, -PI, PI), 0.0, fallen_getup_speed * delta)
		var upright_progress: float = clampf(1.0 - (absf(next_angle) / (PI * 0.5)), 0.0, 1.0)
		var next_pivot: float = lerpf(1.0, 0.0, upright_progress)
		_set_grounded_pose(next_angle, next_pivot)
		velocity.x = move_toward(velocity.x, direction * fallen_slide_speed, ground_friction * 0.5 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, ground_friction * 0.7 * delta)

	var wants_pop: bool = charge_pressed and not just_released_charge
	if wants_pop:
		if not is_charging:
			is_charging = true
			current_jump_charge = min_jump_force
			if not _is_sound_playing("charge_sound") and not _is_sound_playing("charge_loop_sound"):
				_play_sound("charge_sound")
		else:
			current_jump_charge = maxf(current_jump_charge - charge_rate * delta, max_jump_force)
		var ratio: float = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)
		charge_changed.emit(ratio)
	elif is_charging:
		_stop_sound("charge_sound")
		_stop_sound("charge_loop_sound")
		var ratio: float = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)
		var pop_up: float = lerpf(fallen_pop_force, fallen_pop_force * 1.4, ratio)
		var pop_side: float = direction * 215.0 - signf(angle) * 115.0

		is_fallen = false
		is_charging = false
		just_released_charge = true
		current_jump_charge = 0.0
		charge_changed.emit(0.0)
		draai_start = angle
		is_big_jump = true
		is_flipping = false
		_air_hold_timer = 0.0
		pivot_blend = 1.0
		angular_vel = -signf(angle) * 3.2
		velocity = Vector2(pop_side, pop_up)
		visual_stretch = -0.35
		squash = -0.15

		_spawn_pogo_cloud({
			"amount": 14,
			"color": Color(1.0, 1.0, 1.0, 0.9),
			"color2": Color(0.85, 0.85, 0.95, 0),
			"speed": 140.0,
			"lifetime": 0.4,
			"size": 5.5,
			"gravity": 220.0,
			"damping": 4.0,
			"spread": PI * 0.9,
			"direction": PI / 2.0
		})
		_play_sound("pogostick_sound")

	_update_terrain_collision()
	move_and_slide()
	check_trap_collision()
	_update_all_collisions()
	_update_landing_shadow()
	queue_redraw()

	if is_dead:
		return

	if kleuren and _landt_op_finish():
		_voltooi_level()
		return

	if is_fallen and absf(wrapf(angle, -PI, PI)) <= deg_to_rad(land_tolerance_deg):
		is_fallen = false
		_set_grounded_pose(wrapf(angle, -PI, PI), 0.0)
		was_on_floor = is_on_floor()


# Alleen de echte pogodop op de gemarkeerde vloer onder de paal telt.
func _landt_op_finish() -> bool:
	if not is_on_floor() or is_launched or is_springing or not has_started:
		return false
	var punt: Vector2 = to_global(_get_pose_data().origin)
	return absf(punt.x - finish_punt.x) <= finish_marge and absf(punt.y - finish_punt.y) <= 5.0 and _is_pogo_tip_on_floor()


# Wordt aangeroepen door de wreckingball
func launch(launch_velocity: Vector2) -> void:
	if is_dead or level_finished or is_launched:
		return
	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.stop_trail()
	is_launched = true
	launch_timer = 0.0
	is_springing = false
	is_charging = false
	just_released_charge = false
	is_fallen = false
	is_flipping = false
	_charged_release_buffer_timer = 0.0
	_buffered_jump_charge = 0.0
	_charge_momentum_timer = 0.0
	_landing_grip_timer = 0.0
	_air_hold_timer = 0.0
	current_jump_charge = 0.0
	charge_changed.emit(0.0)
	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")
	velocity = launch_velocity
	is_facing_right = launch_velocity.x > 0.0
	visual_stretch = -0.65
	squash = -0.25
	_play_sound("pogostick_sound")

	_spawn_pogo_cloud({
		"amount": 16,
		"color": Color(1.0, 0.92, 0.55, 0.95),
		"color2": Color(1.0, 0.45, 0.2, 0.0),
		"speed": 210.0,
		"lifetime": 0.35,
		"size": 6.0,
		"gravity": 180.0,
		"damping": 4.5,
		"spread": PI * 2.0,
		"direction": launch_velocity.angle()
	})

	_trigger_screen_shake(launch_shake_strength, 0.14)
	_trigger_hitstop(wrecking_hitstop_time)


# Wordt door de trampoline aangeroepen (Scripts/trampoline.gd)
func spring(hoogte_px: float) -> void:
	if is_dead or level_finished or not has_started:
		return

	var zwaarte: float = gravity * spring_gravity_scale
	if kleuren:
		velocity.x = clampf(velocity.x, -move_speed * spring_air_speed, move_speed * spring_air_speed)
	velocity.y = -sqrt(2.0 * zwaarte * maxf(hoogte_px, 70.0))
	is_springing = true
	spring_timer = 0.0
	is_launched = false
	is_fallen = false

	is_charging = false
	just_released_charge = false
	_charged_release_buffer_timer = 0.0
	_buffered_jump_charge = 0.0
	_charge_momentum_timer = 0.0
	current_jump_charge = 0.0
	charge_changed.emit(0.0)
	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")
	draai_start = angle
	is_big_jump = true
	is_flipping = false
	_air_hold_timer = 0.0
	angular_vel = 0.0
	visual_stretch = -0.5
	squash = -0.3

	_spawn_pogo_cloud({
		"amount": 14,
		"color": Color(1.0, 1.0, 1.0, 0.9),
		"color2": Color(0.9, 0.85, 0.75, 0),
		"speed": 150.0,
		"lifetime": 0.4,
		"size": 6.0,
		"gravity": 260.0,
		"damping": 5.0,
		"spread": PI * 0.9,
		"direction": PI / 2.0
	})


# Kijkt of er links en rechts van je voeten grond is. Is het er maar aan één kant, dan sta je op de
# rand van een platform: een zetje die kant op zet je stevig neer. Alleen bij het landen.
func _hulp_op_rand() -> void:
	var grond_y := 0.0
	var gevonden := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_normal().y < -0.7:
			grond_y = col.get_position().y
			gevonden = true
			break
	if not gevonden:
		return
	var links := _grond_onder(Vector2(global_position.x - rand_hulp_afstand, grond_y + 4.0))
	var rechts := _grond_onder(Vector2(global_position.x + rand_hulp_afstand, grond_y + 4.0))
	if links == rechts:
		return
	global_position.x += rand_hulp_duw if rechts else -rand_hulp_duw
	velocity.x *= rand_hulp_demp
	_settel = rand_hulp_settel
	reset_physics_interpolation()


func _grond_onder(punt: Vector2) -> bool:
	var vraag := PhysicsPointQueryParameters2D.new()
	vraag.position = punt
	vraag.collision_mask = collision_mask
	vraag.collide_with_areas = false
	vraag.collide_with_bodies = true
	return not get_world_2d().direct_space_state.intersect_point(vraag, 1).is_empty()


# Wordt door een checkpoint aangeroepen (Scripts/checkpoint.gd)
func zet_checkpoint(punt: Vector2) -> void:
	spawn_position = punt


func _launched_physics(delta: float) -> void:
	launch_timer += delta
	velocity.y += gravity * (1.0 if kleuren and launch_timer > launch_fly_time else launch_gravity_scale) * delta
	angle += signf(velocity.x) * 15.0 * delta
	pivot_blend = 1.0
	tuck = 1.0
	floor_snap_length = 0.0
	_update_terrain_collision()
	move_and_slide()
	_update_all_collisions()

	if is_on_wall():
		die(get_wall_normal())
		return

	if kleuren and is_on_floor():
		die(Vector2.UP)
		return
	if not kleuren and launch_timer > launch_fly_time:
		die()
		return

	queue_redraw()


func _on_land() -> void:
	var was_big := is_big_jump
	if helm_wiebelt:
		helm_tijd = 0.36
	if kleuren and was_big and absf(wrapf(angle, -PI, PI)) <= deg_to_rad(15.0) and _is_pogo_tip_on_floor():
		mooie_landing.emit(absf(angle - draai_start) >= TAU - deg_to_rad(20.0))

	squash = 0.25 if was_big else 0.15
	var world_feet_pos := global_position + Vector2(0, feet_y)

	if was_big:
		active_cracks.append({
			"world_pos": world_feet_pos,
			"life": 1.2,
			"segments": [
				[Vector2(0, 0), Vector2(-12, 1)], [Vector2(-12, 1), Vector2(-20, 5)],
				[Vector2(0, 0), Vector2(10, 2)], [Vector2(10, 2), Vector2(18, 4)]
			]
		})

	_spawn_pogo_cloud({
		"amount": 16 if was_big else 12,
		"color": Color(1.0, 1.0, 1.0, 0.9),
		"color2": Color(0.85, 0.85, 0.95, 0),
		"speed": 170.0 if was_big else 110.0,
		"lifetime": 0.42,
		"size": 6.0 if was_big else 5.0,
		"gravity": 260.0,
		"damping": 5.0,
		"spread": PI * 0.9,
		"direction": PI / 2.0
	})

	var wrapped_angle: float = wrapf(angle, -PI, PI)
	is_big_jump = false
	is_flipping = false
	_air_hold_timer = 0.0
	_air_hold_dir = 0.0
	angular_vel = 0.0
	angle = wrapped_angle

	# Niet op de onderkant van de pogostick geland -> op je rug/zij liggen zonder terug te veren
	if absf(angle) > deg_to_rad(land_tolerance_deg):
		if bad_landing_kills:
			die()
			return

		is_fallen = true
		is_charging = false
		_charged_release_buffer_timer = 0.0
		_buffered_jump_charge = 0.0
		_charge_momentum_timer = 0.0
		_landing_grip_timer = 0.0
		current_jump_charge = 0.0
		charge_changed.emit(0.0)
		_stop_sound("charge_sound")
		_stop_sound("charge_loop_sound")
		var side_angle: float = (PI * 0.5) if angle >= 0.0 else (-PI * 0.5)
		_set_grounded_pose(side_angle, 1.0)
		velocity.y = 0.0
		velocity.x *= 0.45
		visual_stretch = 0.35
		return

	_hulp_op_rand()

	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.stop_trail()

	# Rem horizontale vaart af na een grote sprong zodat je op kleine platforms blijft staan
	if was_big:
		velocity.x *= (1.0 - landing_brake_strength)
		var held_dir: float = signf(Input.get_axis("move_left", "move_right"))
		if held_dir != 0.0:
			_landing_grip_timer = landing_grip_time
			_landing_grip_dir = held_dir


func _get_pose_data() -> Dictionary:
	var S: float = draw_scale
	var charge_ratio: float = 0.0
	if is_charging:
		charge_ratio = inverse_lerp(min_jump_force, max_jump_force, current_jump_charge)

	var comp: float = clampf(charge_ratio * 12.0 + visual_stretch * 6.0, -4.0, 12.0)
	var stretch_air: float = 0.0
	if not is_on_floor() and velocity.y < 0.0:
		stretch_air = clampf(absf(velocity.y) / absf(max_jump_force), 0.0, 1.0) * 8.0

	var dir: float = 1.0 if is_facing_right else -1.0
	var feet := Vector2(0.0, feet_y)
	var pivot := Vector2(0.0, -36.0 * pivot_blend * S)
	var origin := feet + pivot - pivot.rotated(angle)
	var scl := Vector2(dir * S * (1.0 + squash), S * (1.0 - squash))

	var spring_bot := Vector2(0.0, -16.0 - stretch_air)
	var spring_top := Vector2(0.0, -40.0 + comp - stretch_air)
	var handle := Vector2(0.0, spring_top.y - 7.0)
	var footrest := Vector2(0.0, spring_bot.y - 2.0)

	var lean: float = 0.35 + charge_ratio * 0.3
	var crouch: float = clampf(comp * 0.9 + tuck * 4.0, -3.0, 11.0)

	var foot := footrest + Vector2(0.0, -1.0)
	var hip := foot + Vector2(-9.0, -21.0 + crouch)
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
	var S: float = draw_scale
	var feet := Vector2(0.0, feet_y)
	var pivot := Vector2(0.0, -36.0 * pivot_blend * S)
	var origin := feet + pivot - pivot.rotated(angle)
	var t_angle: float = _get_terrain_angle()

	var base_r: float = lerpf(2.5, 5.0, _terrain_radius_blend)
	var r: float = base_r * S * 0.85
	var total_h: float = 68.0 * S
	var body_shift_x: float = lerpf(0.0, -1.8 * S, _terrain_radius_blend)
	_terrain_capsule.radius = r
	_terrain_capsule.height = maxf(total_h, r * 2.0)
	_terrain_shape.position = origin + Vector2(body_shift_x, -total_h * 0.5).rotated(t_angle)
	_terrain_shape.rotation = t_angle


func _set_capsule_segment(shapes: Array[CollisionShape2D], capsules: Array[CapsuleShape2D], idx: int, p1: Vector2, p2: Vector2, radius: float, origin: Vector2, rot: float, scl: Vector2) -> void:
	if idx >= shapes.size():
		return
	var a := origin + (p1 * scl).rotated(rot)
	var b := origin + (p2 * scl).rotated(rot)
	var diff := b - a
	var dist := diff.length()
	var cs := shapes[idx]
	var cap := capsules[idx]
	cs.position = (a + b) * 0.5
	cs.rotation = (diff.angle() + PI * 0.5) if dist > 0.001 else rot
	cap.radius = radius
	cap.height = dist + radius * 2.0


func _update_part_hitboxes() -> void:
	if _body_shapes.size() < BODY_PART_COUNT or _pogo_shapes.size() < POGO_PART_COUNT:
		return
	var p := _get_pose_data()
	var S: float = p.S
	var fb: float = death_hitbox_scale
	var fp: float = pogo_death_scale
	var o: Vector2 = p.origin
	var scl: Vector2 = p.scl
	var helm_offset := Vector2(0.0, -2.8 if kleuren else 0.0)

	# --- 1. Vergevende kern-hitbox van de pogostick (zonder rubberdop, stuur en voetsteun) ---
	_set_capsule_segment(_pogo_shapes, _pogo_capsules, 0, Vector2(0, -7.0), p.spring_bot, 1.3 * S * fp, o, angle, scl)
	_set_capsule_segment(_pogo_shapes, _pogo_capsules, 1, p.spring_bot, p.spring_top, 2.8 * S * fp, o, angle, scl)
	_set_capsule_segment(_pogo_shapes, _pogo_capsules, 2, p.spring_top, p.handle, 1.3 * S * fp, o, angle, scl)

	# --- 2. Dodelijke hitbox van Pat zelf ---
	_set_capsule_segment(_body_shapes, _body_capsules, 0, p.shoulder, p.hip, 2.1 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 1, p.hip, p.knee, 1.9 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 2, p.knee, p.foot, 1.9 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 3, p.shoulder, p.elbow, 1.8 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 4, p.elbow, p.hand, 1.8 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 5, p.head, p.head, 5.2 * S * fb, o, angle, scl)
	_set_capsule_segment(_body_shapes, _body_capsules, 6, p.head + helm_offset + Vector2(-1.8, -2.6), p.head + helm_offset + Vector2(1.8, -2.6), 3.9 * S * fb, o, angle, scl)


func _update_all_collisions() -> void:
	_update_terrain_collision()
	_update_part_hitboxes()


# Pat wordt elk frame getekend. Alle vormen gaan in een lijst driehoeken (Scripts/gebakken_vormen.gd),
# zodat Pat 1-2 draw calls kost in plaats van ~80 (elke antialiased lijn/cirkel was er een).
var _tekenlijst := GebakkenVormenScript.Driehoeken.new()
const GebakkenVormenScript = preload("res://Scripts/gebakken_vormen.gd")

func _draw():
	var d := _tekenlijst
	for crack in active_cracks:
		var alpha: float = clampf(crack.life, 0.0, 1.0)
		var local_origin := to_local(crack.world_pos)
		for seg in crack.segments:
			d.lijn(local_origin + seg[0], local_origin + seg[1], Color(0.1, 0.1, 0.12, alpha), 2.5)

	if is_dead:
		d.teken(get_canvas_item())
		return

	# Subtiele landings-schaduw recht onder Pat zodat je op smalle platforms kunt mikken
	if _has_landing_shadow and show_landing_shadow:
		var shadow_local := to_local(_landing_shadow_world)
		var half_w: float = lerpf(8.0, 18.0, _landing_shadow_alpha)
		d.lijn(shadow_local + Vector2(-half_w, -1.0), shadow_local + Vector2(half_w, -1.0), Color(0.05, 0.08, 0.12, _landing_shadow_alpha), 3.5)
	# Scheurtjes en schaduw staan in wereldhoeken: eerst tekenen, dan pas Pat zelf draaien
	d.teken(get_canvas_item())

	var p := _get_pose_data()
	var S: float = p.S
	var col_black: Color = kleuren.body if kleuren else Color("171932")
	var col_metal: Color = kleuren.metal if kleuren else Color("426087")
	var col_dark: Color = kleuren.casing if kleuren else Color("942C59")
	var col_spring: Color = kleuren.spring if kleuren else Color("FF5162")
	var col_helmet: Color = kleuren.helmet if kleuren else Color("FFCB20")

	# Visueel stuiteren: de echte dop blijft beschikbaar voor opladen en checkpoints.
	var veer: float = sin(rust_tijd * 5.2)
	var sprong: float = 18.0 * veer * veer
	draw_set_transform(p.origin - Vector2(0, sprong), angle, p.scl)

	var spring_bot: Vector2 = p.spring_bot
	var spring_top: Vector2 = p.spring_top
	var handle: Vector2 = p.handle
	var footrest: Vector2 = p.footrest

	# Een lichte silhouetrand achter de hele houding; de botsvlakken blijven gelijk.
	var outline_col: Color = kleuren.outline if kleuren else Color.WHITE
	for deel in [[p.shoulder, p.hip], [p.hip, p.knee], [p.knee, p.foot], [p.shoulder, p.elbow], [p.elbow, p.hand], [handle, Vector2(0, -4)], [handle + Vector2(-7, 0), handle + Vector2(6, 0)]]:
		d.lijn(deel[0], deel[1], outline_col, 7.2, true)
		for punt in deel:
			d.cirkel(punt, 3.6, outline_col, true)
	d.lijn(spring_bot, spring_top, outline_col, 10.0, true)
	d.cirkel(p.head + Vector2(0, -1.7 if kleuren else 0.0), 8.8, outline_col, true)
	d.lijn(Vector2(0, -4), spring_bot, col_metal, 3.6, true)
	d.rect(Rect2(-3.5, -4, 7, 4), col_black)
	d.lijn(handle, spring_top, col_metal, 3.0)

	var spring_h: float = spring_bot.y - spring_top.y
	d.rect(Rect2(-4, spring_top.y, 8, spring_h), col_dark)

	var coils := 9
	for i in range(coils):
		var y0: float = spring_top.y + spring_h * (float(i) / coils)
		var y1: float = y0 + spring_h / coils * 0.7
		d.lijn(Vector2(-3.5, y1), Vector2(3.5, y0), col_spring, 2.0)

	d.lijn(handle + Vector2(-7, 0), handle + Vector2(6, 0), col_metal, 3.0)
	d.cirkel(handle + Vector2(-7, 0), 1.8, col_black)
	d.cirkel(handle + Vector2(6, 0), 1.8, col_black)
	d.lijn(footrest + Vector2(-6, 0), footrest + Vector2(6, 0), col_metal, 3.0)

	var t: float = 5.4
	var limbs = [
		[p.shoulder, p.hip],
		[p.hip, p.knee],
		[p.knee, p.foot],
		[p.shoulder, p.elbow],
		[p.elbow, p.hand],
	]

	for l in limbs:
		d.lijn(l[0], l[1], col_black, t, true)
		d.cirkel(l[0], t / 2.0, col_black, true)
		d.cirkel(l[1], t / 2.0, col_black, true)

	var head: Vector2 = p.head
	d.cirkel(head, 6.8, col_black, true)

	if kleuren:
		head.y -= 2.8
	if helm_wiebelt:
		var wiebel: float = sin(helm_tijd * 33.0) * helm_tijd
		head.y -= absf(wiebel) * 4.0
		head.x += wiebel * 2.0
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(13):
		var a: float = PI + PI * i / 12.0
		pts.append(head + Vector2(cos(a), sin(a)) * 7.5 + Vector2(0, 0.5))

	d.polylijn(pts, Color("DE7519"), 1.8, true)
	d.poly(pts, col_helmet)
	d.boog(head, 5.4, 3.75, 4.56, 10, Color("FFF6AF"), 1.7, true)
	d.lijn(head + Vector2(-8, 0.5), head + Vector2(11, 0.5), col_helmet, 2.8, true)
	d.teken(get_canvas_item())

	if Engine.is_editor_hint() and show_collision_guide:
		for i in range(_pogo_shapes.size()):
			var cs := _pogo_shapes[i]
			var cap := _pogo_capsules[i]
			_draw_capsule_outline(cs.position, cs.rotation, cap.radius, cap.height, Color(0.15, 0.95, 0.35, 0.85))
		for i in range(_body_shapes.size()):
			var cs := _body_shapes[i]
			var cap := _body_capsules[i]
			_draw_capsule_outline(cs.position, cs.rotation, cap.radius, cap.height, Color(1.0, 0.25, 0.25, 0.9))
		if is_instance_valid(_terrain_shape) and _terrain_capsule != null:
			_draw_capsule_outline(_terrain_shape.position, _terrain_shape.rotation, _terrain_capsule.radius, _terrain_capsule.height, Color(0.2, 0.9, 1.0, 0.7))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(Vector2(-14.0 * S, feet_y), Vector2(14.0 * S, feet_y), Color(1, 0.3, 0.3, 0.9), 2.0)


func _draw_capsule_outline(pos: Vector2, rot: float, radius: float, height: float, color: Color) -> void:
	draw_set_transform(pos, rot, Vector2.ONE)
	var half_h: float = maxf(0.0, height * 0.5 - radius)
	draw_arc(Vector2(0, -half_h), radius, PI, TAU, 16, color, 2.0)
	draw_arc(Vector2(0, half_h), radius, 0.0, PI, 16, color, 2.0)
	draw_line(Vector2(-radius, -half_h), Vector2(-radius, half_h), color, 2.0)
	draw_line(Vector2(radius, -half_h), Vector2(radius, half_h), color, 2.0)


func _ik(root: Vector2, target: Vector2, a: float, b: float, bend: float) -> Vector2:
	var to_target := target - root
	var dist: float = clampf(to_target.length(), 0.001, a + b - 0.01)
	var along := to_target.normalized()
	var x: float = (dist * dist + a * a - b * b) / (2.0 * dist)
	var h: float = sqrt(maxf(a * a - x * x, 0.0))
	var side := Vector2(-along.y, along.x) * bend
	return root + along * x + side * h


func check_trap_collision() -> void:
	if not has_started or is_dead or level_finished:
		return

	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()

		if collider is TileMapLayer:
			var tile_map: TileMapLayer = collider
			var normal := collision.get_normal()
			if absf(normal.x) > 0.92 and normal.y > -0.2:
				continue
			var collision_point := collision.get_position() - (normal * 6.0)
			var tile_pos: Vector2i = tile_map.local_to_map(tile_map.to_local(collision_point))
			var tile_data := tile_map.get_cell_tile_data(tile_pos)

			if tile_data and tile_data.get_custom_data("is_trap") == true:
				die()
				break


func die(splat_normal: Vector2 = Vector2.ZERO):
	if is_dead or level_finished:
		return

	is_dead = true
	is_charging = false
	just_released_charge = false
	is_big_jump = false
	is_flipping = false
	is_launched = false
	is_springing = false
	is_fallen = false
	_has_landing_shadow = false
	_charged_release_buffer_timer = 0.0
	_buffered_jump_charge = 0.0
	_charge_momentum_timer = 0.0
	_landing_grip_timer = 0.0
	_air_hold_timer = 0.0
	_air_hold_dir = 0.0
	PokiEvents.player_died()

	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.stop()

	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")

	queue_redraw()
	velocity = Vector2.ZERO

	var ds_player := _get_player("death_sound")
	if death_sounds.size() > 0 and ds_player:
		var random_index := randi() % death_sounds.size()
		ds_player.stream = death_sounds[random_index]
		ds_player.play()

	if has_node("DeathEffect"):
		if splat_normal != Vector2.ZERO:
			$DeathEffect.trigger_splat(splat_normal)
			_trigger_screen_shake(splat_shake_strength, splat_shake_duration)
			_trigger_hitstop(splat_hitstop_time)
		else:
			$DeathEffect.trigger()

	await get_tree().create_timer(1.5).timeout
	respawn()


func respawn() -> void:
	is_dead = false
	_hitstop_token += 1
	Engine.time_scale = 1.0
	_is_shaking = false
	_shake_time = 0.0
	if camera_node:
		camera_node.offset = Vector2.ZERO

	_stop_sound("charge_sound")
	_stop_sound("charge_loop_sound")

	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStop")

	global_position = spawn_position
	velocity = Vector2.ZERO
	is_charging = false
	just_released_charge = false
	is_big_jump = false
	is_flipping = false
	is_launched = false
	is_springing = false
	is_fallen = false
	_has_landing_shadow = false
	_charged_release_buffer_timer = 0.0
	_buffered_jump_charge = 0.0
	_charge_momentum_timer = 0.0
	_landing_grip_timer = 0.0
	_terrain_radius_blend = 0.0
	_air_hold_timer = 0.0
	_air_hold_dir = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	spring_timer = 0.0
	current_jump_charge = 0.0
	angle = 0.0
	angular_vel = 0.0
	pivot_blend = 0.0
	tuck = 0.0
	was_on_floor = false
	_settel = 0.0
	visual_stretch = 0.0
	squash = 0.0
	charge_changed.emit(0.0)
	_update_max_jump_particles_transform()

	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.stop()
	_update_all_collisions()
	reset_physics_interpolation()

	if has_node("DeathEffect"):
		$DeathEffect.hide_effect()

	has_started = false
	queue_redraw()
	respawned.emit()


func _on_finish_button_body_entered(body: Node2D) -> void:
	if kleuren or (body != self and not body is CharacterBody2D) or level_finished:
		return
	_voltooi_level()


func _voltooi_level() -> void:
	if level_finished or is_dead:
		return

	level_finished = true
	_play_sound("victory_sound")
	_vier_finish()

	has_started = false
	velocity = Vector2.ZERO
	is_charging = false
	_charged_release_buffer_timer = 0.0
	_buffered_jump_charge = 0.0
	_charge_momentum_timer = 0.0
	current_jump_charge = 0.0
	charge_changed.emit(0.0)

	if has_node("MaxJumpParticles"):
		$MaxJumpParticles.stop()

	if has_node("/root/PokiSDK"):
		get_node("/root/PokiSDK").call("gameplayStop")

	var earned_stars := 0
	var star_display := get_tree().current_scene.find_child("StarDisplay", true, false)
	if star_display and star_display.has_method("get_collected"):
		earned_stars = star_display.get_collected()

	PokiEvents.level_completed(earned_stars)
	GameManager.save_level_stars(GameManager.current_level, earned_stars)

	print("Level completed in ", snapped(level_timer, 0.01), "s! Stars: ", earned_stars)

	show_level_complete_popup(earned_stars)


func show_level_complete_popup(earned_stars: int) -> void:
	result_canvas = CanvasLayer.new()
	result_canvas.name = "ResultCanvas"
	result_canvas.layer = 100
	result_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene.add_child(result_canvas)

	var dim_overlay := ColorRect.new()
	dim_overlay.name = "DimOverlay"
	dim_overlay.color = Color(0, 0, 0, 0)
	dim_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_canvas.add_child(dim_overlay)

	var bg_tween := create_tween()
	bg_tween.set_ignore_time_scale(true)
	bg_tween.tween_property(dim_overlay, "color:a", 0.45, 0.2).set_ease(Tween.EASE_OUT)

	result_popup = Level_Complete_Panel.instantiate()
	result_popup.process_mode = Node.PROCESS_MODE_ALWAYS
	result_canvas.add_child(result_popup)
	Palettes.kleur_popup(result_popup, kleuren.ui() if kleuren else Palettes.voor_level(GameManager.current_level))

	await get_tree().process_frame
	get_tree().paused = true
	result_popup.call("show_results", earned_stars >= 1, earned_stars >= 2, earned_stars >= 3)

	if result_popup.has_signal("results_finished"):
		await result_popup.results_finished
	else:
		await get_tree().create_timer(1.55, true, false, true).timeout

	get_tree().paused = false
	go_to_next_level()


func go_to_next_level() -> void:
	var detected := _get_scene_level_number()
	if detected != -1:
		var next_path := "res://Scenes/Level" + str(detected + 1) + ".tscn"
		if ResourceLoader.exists(next_path):
			if has_node("/root/GameManager"):
				var gm := get_node("/root/GameManager")
				if "current_level" in gm:
					gm.current_level = detected + 1
			get_tree().call_deferred("change_scene_to_file", next_path)
			return

	if has_node("/root/GameManager"):
		var gm := get_node("/root/GameManager")
		if gm.has_method("next_level"):
			gm.call_deferred("next_level")