extends Node2D

@export var enabled: bool = false:
	set(value):
		enabled = value
		if not enabled and is_node_ready():
			stop()

@onready var burst: CPUParticles2D = $MaxJumpBurst
@onready var trail: CPUParticles2D = $MaxJumpTrail
@onready var sparks: CPUParticles2D = $MaxJumpSparks

var is_active: bool = false


func trigger() -> void:
	if not enabled:
		return
	is_active = true
	if burst:
		burst.restart()
		burst.emitting = true
	if trail:
		trail.emitting = true
	if sparks:
		sparks.emitting = true


func stop_trail() -> void:
	is_active = false
	if trail:
		trail.emitting = false
	if sparks:
		sparks.emitting = false


func stop() -> void:
	stop_trail()
	if burst:
		burst.emitting = false