extends Node2D

@export var enabled: bool = false:
	set(value):
		enabled = value
		if not enabled and is_node_ready():
			stop()

@export var speed_line_min_speed: float = 450.0

@onready var burst: CPUParticles2D = $MaxJumpBurst
@onready var trail: CPUParticles2D = $MaxJumpTrail
@onready var sparks: CPUParticles2D = $MaxJumpSparks
@onready var flash: CPUParticles2D = get_node_or_null("MaxJumpFlash")
@onready var rays: CPUParticles2D = get_node_or_null("MaxJumpRays")
@onready var speed_lines: CPUParticles2D = get_node_or_null("MaxJumpSpeedLines")
@onready var player: CharacterBody2D = get_parent() as CharacterBody2D

var is_active: bool = false


func _ready() -> void:
	if speed_lines:
		speed_lines.top_level = true


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or not is_active:
		return
	_update_speed_lines()


func _update_speed_lines() -> void:
	if not speed_lines or not player:
		return

	var speed := player.velocity.length()
	if speed < speed_line_min_speed:
		speed_lines.emitting = false
		return

	var center_offset := Vector2.ZERO
	if "feet_y" in player and "draw_scale" in player:
		center_offset = Vector2(0, player.feet_y - 36.0 * player.draw_scale)

	speed_lines.global_position = player.global_position + center_offset
	speed_lines.global_rotation = (-player.velocity).angle() - PI / 2.0
	speed_lines.emitting = true


func trigger() -> void:
	if not enabled:
		return
	is_active = true
	if flash:
		flash.restart()
		flash.emitting = true
	if rays:
		rays.restart()
		rays.emitting = true
	if burst:
		burst.restart()
		burst.emitting = true
	if trail:
		trail.emitting = true
	if sparks:
		sparks.emitting = true
	_update_speed_lines()


func stop_trail() -> void:
	is_active = false
	if trail:
		trail.emitting = false
	if sparks:
		sparks.emitting = false
	if speed_lines:
		speed_lines.emitting = false


func stop() -> void:
	stop_trail()
	if burst:
		burst.emitting = false
	if flash:
		flash.emitting = false
	if rays:
		rays.emitting = false


