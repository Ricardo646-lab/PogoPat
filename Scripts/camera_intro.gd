extends Camera2D

@export var player: Node2D
@export var finish_target: Node2D
@export var pan_speed: float = 0.6     # Duration (in seconds) to pan to the finish and back
@export var hold_time: float = 0.1     # Time (in seconds) to hold camera focus on the finish

var rit: Tween
var volgstand: bool = true
var is_previewing: bool = false
var _on_complete_callbacks: Array[Callable] = []


func _ready() -> void:
	if player:
		global_position = player.global_position


func play_finish_preview(on_complete_callback: Callable = Callable()) -> void:
	if not player or not finish_target:
		if on_complete_callback.is_valid():
			on_complete_callback.call()
		return

	if on_complete_callback.is_valid():
		_on_complete_callbacks.append(on_complete_callback)

	if is_previewing:
		return

	is_previewing = true
	if "is_intro_playing" in player:
		player.set("is_intro_playing", true)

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
	tween.tween_callback(_finish_preview)


func _finish_preview() -> void:
	is_previewing = false
	position_smoothing_enabled = volgstand
	if player:
		if "is_intro_playing" in player:
			player.set("is_intro_playing", false)
		if "has_seen_intro" in player:
			player.set("has_seen_intro", true)

	var callbacks := _on_complete_callbacks.duplicate()
	_on_complete_callbacks.clear()
	for cb in callbacks:
		if cb.is_valid():
			cb.call()


func sla_over() -> void:
	if not is_previewing:
		return
	if rit and rit.is_valid():
		rit.kill()
	if player:
		global_position = player.global_position
	AudioManager.woosh_out.stop()
	AudioManager.woosh_back.stop()
	_finish_preview()
	reset_smoothing()


func _process(_delta: float) -> void:
	# Follow the player continuously when preview animation is not active
	if not is_previewing and player:
		global_position = player.global_position