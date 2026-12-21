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

# Video
var window_size_index: int = 1 # 0=854x480,1=960x540,2=1280x720,3=1600x900
var fullscreen_enabled: bool = false

# Mundo
var chunk_render_radius: int = 16

func _ready() -> void:
	load_settings()
	apply_video_settings()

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
	window_size_index = int(cfg.get_value("video", "window_size_index", window_size_index))
	fullscreen_enabled = bool(cfg.get_value("video", "fullscreen_enabled", fullscreen_enabled))
	chunk_render_radius = clampi(int(cfg.get_value("world", "chunk_render_radius", chunk_render_radius)), 4, 16)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("world", "tree_spawn_interval", tree_spawn_interval)
	cfg.set_value("world", "trees_enabled", trees_enabled)
	cfg.set_value("mobs", "max_enemies", max_enemies)
	cfg.set_value("mobs", "enemy_spawn_interval_day", enemy_spawn_interval_day)
	cfg.set_value("mobs", "enemy_spawn_interval_night", enemy_spawn_interval_night)
	cfg.set_value("mobs", "max_wild_animals", max_wild_animals)
	cfg.set_value("mobs", "animal_spawn_interval", animal_spawn_interval)
	cfg.set_value("video", "window_size_index", window_size_index)
	cfg.set_value("video", "fullscreen_enabled", fullscreen_enabled)
	cfg.set_value("world", "chunk_render_radius", chunk_render_radius)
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

func get_resolution_options() -> Array[Vector2i]:
	return [
		Vector2i(854, 480),
		Vector2i(960, 540),
		Vector2i(1280, 720),
		Vector2i(1600, 900),
	]

func get_resolution_label(index: int) -> String:
	var opts := get_resolution_options()
	var i := clampi(index, 0, opts.size() - 1)
	var v: Vector2i = opts[i]
	return "%dx%d" % [v.x, v.y]

func apply_video_settings() -> void:
	var opts := get_resolution_options()
	var idx := clampi(window_size_index, 0, opts.size() - 1)
	window_size_index = idx
	var size: Vector2i = opts[idx]
	if fullscreen_enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(size)
		# Centrar ventana.
		var screen := DisplayServer.window_get_current_screen()
		var screen_pos := DisplayServer.screen_get_position(screen)
		var screen_size := DisplayServer.screen_get_size(screen)
		var win_size := DisplayServer.window_get_size()
		@warning_ignore("integer_division")
		var pos := screen_pos + (screen_size - win_size) / 2
		DisplayServer.window_set_position(pos)

func set_window_size_index(index: int) -> void:
	window_size_index = clampi(index, 0, get_resolution_options().size() - 1)
	save_settings()
	apply_video_settings()

func set_fullscreen_enabled(enabled: bool) -> void:
	fullscreen_enabled = enabled
	save_settings()
	apply_video_settings()

func set_chunk_render_radius(value: int) -> void:
	chunk_render_radius = clampi(value, 4, 16)
	save_settings()
	apply_chunk_render_radius()

func apply_chunk_render_radius() -> void:
	var cm := get_tree().get_first_node_in_group("chunk_manager") if get_tree() != null else null
	if cm != null and "render_radius" in cm:
		cm.render_radius = chunk_render_radius
		# Forzar actualizacion si el manager tiene metodo.
		if cm.has_method("_update_chunks"):
			cm._update_chunks(true)