extends Camera2D

@export var player: Node2D
@export var finish_target: Node2D
@export var pan_speed: float = 0.6     # Duration (in seconds) to pan to the finish and back
@export var hold_time: float = 0.1     # Time (in seconds) to hold camera focus on the finish

var rit: Tween
var volgstand: bool = true
var is_previewing: bool = false

func _ready() -> void:
	if player:
		global_position = player.global_position

func play_finish_preview(on_complete_callback: Callable) -> void:
	if is_previewing or not player or not finish_target:
		on_complete_callback.call()
		return

	is_previewing = true

	# Temporarily disable position smoothing during manual tween pan
	volgstand = position_smoothing_enabled
	position_smoothing_enabled = false

	var tween: Tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	
	# 1. Pan camera to the finish target position
	rit = tween
	if player.get("kleuren") != null:
		tween.tween_interval(0.5)
	tween.tween_callback(func(): AudioManager.woosh_out.play())
	tween.tween_property(self, "global_position", finish_target.global_position, pan_speed)

	# 2. Pause at the finish
	tween.tween_interval(hold_time)

	# 3. Pan camera back to the player
	tween.tween_callback(func(): AudioManager.woosh_back.play())
	tween.tween_property(self, "global_position", player.global_position, pan_speed)

	# 4. Finish preview and restore camera settings
	tween.tween_callback(func():
		is_previewing = false
		position_smoothing_enabled = volgstand
		on_complete_callback.call()
	)

func sla_over() -> void:
	if not is_previewing:
		return
	if rit and rit.is_valid():
		rit.kill()
	is_previewing = false
	global_position = player.global_position
	position_smoothing_enabled = volgstand
	reset_smoothing()
	AudioManager.woosh_out.stop()
	AudioManager.woosh_back.stop()

func _process(_delta: float) -> void:
	# Follow the player continuously when preview animation is not active
	if not is_previewing and player:
		global_position = player.global_position
