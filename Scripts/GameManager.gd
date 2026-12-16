extends Node

const LEVEL_COUNT = 100
const GAME_SCENE = "res://Scenes/Game.tscn"
const SELECTOR_SCENE = "res://Scenes/LevelSelector.tscn"
const SAVE_PATH = "user://save.cfg"

## Zet aan om tijdens testen alle levels te kunnen spelen
@export var unlock_all: bool = false
## Zet aan om de touch-besturing ook op de computer te zien (testen met muis: Project Settings >
## Input Devices > Pointing > Emulate Touch From Mouse aanzetten)
@export var touch_testen: bool = false

signal touch_status_gewijzigd(actief: bool)

var current_level: int = 1
var touch_actief: bool = false

# Scenes 1 keer laden en vasthouden: anders laadt Godot bij elk nieuw level alle geluiden en
# plaatjes opnieuw (~80 ms hapering per levelwissel).
var game_scene: PackedScene
var selector_scene: PackedScene
var level_stars = {}   # gehaald level -> beste aantal opgepakte sterren (0-3), bijv. {1: 3, 2: 0}
var level_secrets = {} # level -> true: de geheime blauwe ster (trampoline) is daar gevonden

func _ready() -> void:
	# Liggend: basis 1152x648. Staand: basis 648x1152. Zo zijn HUD, knoppen en tekst in beide
	# standen even groot en zie je in portret ~18 tiles breed.
	get_tree().root.size_changed.connect(_pas_orientatie_aan)
	_pas_orientatie_aan()
	touch_actief = _is_puur_mobiel() or DisplayServer.is_touchscreen_available()
	game_scene = load(GAME_SCENE)
	selector_scene = load(SELECTOR_SCENE)
	load_progress()
	current_level = highest_unlocked()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		if not touch_actief:
			touch_actief = true
			touch_status_gewijzigd.emit(true)
	elif event is InputEventKey and event.pressed:
		if touch_actief and not touch_testen and not _is_puur_mobiel():
			touch_actief = false
			touch_status_gewijzigd.emit(false)

func _pas_orientatie_aan() -> void:
	var root = get_tree().root
	var gewenst = Vector2i(1152, 648) if root.size.x >= root.size.y else Vector2i(648, 1152)
	if root.content_scale_size != gewenst:
		root.content_scale_size = gewenst

func _is_puur_mobiel() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("android") or OS.has_feature("ios")

# Telefoon, tablet of computer met touchscreen (ook in de browser)
func is_mobile() -> bool:
	return touch_actief or touch_testen

func save_level_stars(level: int, stars: int) -> void:
	level_stars[level] = max(level_stars.get(level, 0), stars)
	save_progress()

func get_stars(level: int) -> int:
	return level_stars.get(level, 0)

# De geheime ster (blauw) telt NIET mee voor de 3 sterren: hij staat apart in de HUD en wordt
# hier apart bewaard. Eenmaal gevonden = altijd gevonden (ook als je daarna doodgaat).
func save_level_secret(level: int) -> void:
	if has_secret(level):
		return
	level_secrets[level] = true
	save_progress()

func has_secret(level: int) -> bool:
	return level_secrets.has(level)

# Gehaald, ook met 0 sterren (sterren zijn optioneel: het volgende level gaat altijd open)
func is_completed(level: int) -> bool:
	return level_stars.has(level)

func is_unlocked(level: int) -> bool:
	return unlock_all or level == 1 or is_completed(level - 1)

func highest_unlocked() -> int:
	var level = 1
	while level < LEVEL_COUNT and is_unlocked(level + 1):
		level += 1
	return level

func play_level(level: int) -> void:
	current_level = clampi(level, 1, LEVEL_COUNT)
	if AudioManager.level_background_music.playing:
		AudioManager.level_background_music.stop()
	get_tree().change_scene_to_packed(game_scene)

func next_level() -> void:
	if current_level < LEVEL_COUNT:
		play_level(current_level + 1)
	else:
		open_selector()

func open_selector() -> void:
	get_tree().change_scene_to_packed(selector_scene)

# --- Opslaan op schijf (werkt ook in de browser) ---
func save_progress() -> void:
	var cfg = ConfigFile.new()
	for level in level_stars:
		cfg.set_value("stars", str(level), level_stars[level])
	for level in level_secrets:
		cfg.set_value("secrets", str(level), level_secrets[level])
	cfg.save(SAVE_PATH)

func load_progress() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK or not cfg.has_section("stars"):
		return
	for key in cfg.get_section_keys("stars"):
		level_stars[int(key)] = cfg.get_value("stars", key)
	if cfg.has_section("secrets"):
		for key in cfg.get_section_keys("secrets"):
			level_secrets[int(key)] = cfg.get_value("secrets", key)