extends Node

# UI & Menu Geluiden (WAV)
@onready var clicked_button_sound: AudioStreamPlayer = $ClickedButtonSound
@onready var hover_button_sound: AudioStreamPlayer = $HoverButtonSound
@onready var locked_button_sound: AudioStreamPlayer = $LockedButtonSound
@onready var woosh_out: AudioStreamPlayer = $WooshOut
@onready var woosh_back: AudioStreamPlayer = $WooshBack

# Gameplay Geluiden (WAV)
@onready var mini_jump_sound: AudioStreamPlayer = $MiniJumpSound
@onready var pogostick_sound: AudioStreamPlayer = $PogostickSound
@onready var charge_sound: AudioStreamPlayer = $ChargeSound
@onready var victory_sound: AudioStreamPlayer = $VictorySound
@onready var star_sound: AudioStreamPlayer = $StarSound
@onready var death_sound: AudioStreamPlayer = $DeathSound
@onready var trampoline_sound: AudioStreamPlayer = $TrampolineSound

# Muziek & Loops (OGG)
@onready var charge_loop_sound: AudioStreamPlayer = $ChargeLoopSound
@onready var level_background_music: AudioStreamPlayer = $LevelBackgroundMusic

@onready var master_bus_index := AudioServer.get_bus_index("Master")

# Standaard op 1.0 (100% volume). Pas aan als je een ConfigFile gebruikt.
var master_volume_linear: float = 1.0:
	set(value):
		master_volume_linear = clampf(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(master_bus_index, linear_to_db(master_volume_linear))
		AudioServer.set_bus_mute(master_bus_index, master_volume_linear <= 0.001)

func _ready() -> void:
	# Zorgt ervoor dat de audio blijft spelen als het spel pauzeert
	process_mode = Node.PROCESS_MODE_ALWAYS

# --- UI Functies ---
func play_click() -> void:
	clicked_button_sound.play()

func play_hover() -> void:
	hover_button_sound.play()

func play_locked() -> void:
	locked_button_sound.play()

func play_whoosh_out() -> void:
	woosh_out.play()

func play_whoosh_back() -> void:
	woosh_back.play()

# --- Gameplay Functies ---
func play_mini_jump() -> void:
	mini_jump_sound.play()

func play_bounce() -> void:
	pogostick_sound.play()

func play_victory() -> void:
	victory_sound.play()

func play_star() -> void:
	star_sound.play()

func play_trampoline() -> void:
	trampoline_sound.play()

# --- Oplaad & Loop Functies (WAV + OGG) ---
func play_charge() -> void:
	if not charge_sound.playing:
		charge_sound.play()

func stop_charge() -> void:
	charge_sound.stop()

func play_charge_loop() -> void:
	if not charge_loop_sound.playing:
		charge_loop_sound.play()

func stop_charge_loop() -> void:
	charge_loop_sound.stop()

# --- Achtergrondmuziek (OGG) ---
func play_music() -> void:
	if not level_background_music.playing:
		level_background_music.play()

func stop_music() -> void:
	level_background_music.stop()