extends Node
# Configuración global simple (opciones).
# Se guarda en user://settings.cfg.

const SETTINGS_PATH := "user://settings.cfg"

# Árboles / naturaleza
var tree_spawn_interval: float = 3.0
var trees_enabled: bool = true

# Mobs
var max_enemies: int = 10
var enemy_spawn_interval_day: float = 10.0
var enemy_spawn_interval_night: float = 5.0
var max_wild_animals: int = 7
var animal_spawn_interval: float = 10.0

func _ready() -> void:
	load_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err != OK:
		return
	tree_spawn_interval = float(cfg.get_value("world", "tree_spawn_interval", tree_spawn_interval))
	trees_enabled = bool(cfg.get_value("world", "trees_enabled", trees_enabled))
	max_enemies = int(cfg.get_value("mobs", "max_enemies", max_enemies))
	enemy_spawn_interval_day = float(cfg.get_value("mobs", "enemy_spawn_interval_day", enemy_spawn_interval_day))
	enemy_spawn_interval_night = float(cfg.get_value("mobs", "enemy_spawn_interval_night", enemy_spawn_interval_night))
	max_wild_animals = int(cfg.get_value("mobs", "max_wild_animals", max_wild_animals))
	animal_spawn_interval = float(cfg.get_value("mobs", "animal_spawn_interval", animal_spawn_interval))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("world", "tree_spawn_interval", tree_spawn_interval)
	cfg.set_value("world", "trees_enabled", trees_enabled)
	cfg.set_value("mobs", "max_enemies", max_enemies)
	cfg.set_value("mobs", "enemy_spawn_interval_day", enemy_spawn_interval_day)
	cfg.set_value("mobs", "enemy_spawn_interval_night", enemy_spawn_interval_night)
	cfg.set_value("mobs", "max_wild_animals", max_wild_animals)
	cfg.set_value("mobs", "animal_spawn_interval", animal_spawn_interval)
	cfg.save(SETTINGS_PATH)

func apply_tree_preset(level: int) -> void:
	# 0=bajo,1=medio,2=alto,3=apagado
	match level:
		0:
			trees_enabled = true
			tree_spawn_interval = 8.0
		1:
			trees_enabled = true
			tree_spawn_interval = 3.0
		2:
			trees_enabled = true
			tree_spawn_interval = 1.5
		_:
			trees_enabled = false
			tree_spawn_interval = 9999.0
	save_settings()

func apply_mob_preset(level: int) -> void:
	# 0=bajo,1=medio,2=alto
	match level:
		0:
			max_enemies = 4
			max_wild_animals = 3
			enemy_spawn_interval_day = 18.0
			enemy_spawn_interval_night = 10.0
			animal_spawn_interval = 16.0
		2:
			max_enemies = 18
			max_wild_animals = 12
			enemy_spawn_interval_day = 6.0
			enemy_spawn_interval_night = 3.0
			animal_spawn_interval = 6.0
		_:
			max_enemies = 10
			max_wild_animals = 7
			enemy_spawn_interval_day = 10.0
			enemy_spawn_interval_night = 5.0
			animal_spawn_interval = 10.0
	save_settings()

func get_tree_preset_index() -> int:
	if not trees_enabled:
		return 3
	if tree_spawn_interval >= 7.0:
		return 0
	if tree_spawn_interval <= 2.0:
		return 2
	return 1

func get_mob_preset_index() -> int:
	if max_enemies <= 5:
		return 0
	if max_enemies >= 15:
		return 2
	return 1