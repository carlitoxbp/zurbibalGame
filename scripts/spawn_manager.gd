extends Node
# Gestor de aparición de enemigos (single-player).
# - Noche: aparecen zombis y esqueletos en superficie alrededor del jugador.
# - Día: aparecen slimes débiles en cuevas (zonas subterráneas con aire).
# Evita spawns cerca de antorchas y limita la cantidad total.

@export var max_enemies: int = 10
@export var spawn_interval_night: float = 5.0
@export var spawn_interval_day: float = 10.0
@export var min_spawn_distance: float = 12.0
@export var max_spawn_distance: float = 28.0

var _timer: float = 0.0

func _apply_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	max_enemies = int(gs.max_enemies)
	spawn_interval_day = float(gs.enemy_spawn_interval_day)
	spawn_interval_night = float(gs.enemy_spawn_interval_night)

func _process(delta: float) -> void:
	_apply_settings()
	# Limpieza ocasional de enemigos muy lejanos.
	_cleanup_far_enemies()

	_timer -= delta
	if _timer > 0.0:
		return

	var gm := get_tree().get_first_node_in_group("game_manager")
	var night: bool = false
	if gm != null and gm.has_method("is_night"):
		night = gm.is_night()

	_timer = spawn_interval_night if night else spawn_interval_day

	# Limitar cantidad de enemigos vivos.
	var enemies := get_tree().get_nodes_in_group("enemy")
	# No contamos al jefe como parte del límite normal de spawns pequeños.
	var normal_count: int = 0
	for e in enemies:
		if e != null and is_instance_valid(e):
			if e.get("enemy_type") != "boss_slime":
				normal_count += 1
	if normal_count >= max_enemies:
		return

	# Spawnear según momento del día.
	if night:
		_spawn_night_wave()
	else:
		_spawn_day_cave_slime()

# Spawnea enemigos de noche en superficie (tensión nocturna).
func _spawn_night_wave() -> void:
	# En cada tick nocturno intentamos crear 1-2 enemigos.
	var count := 1 + (randi() % 2)
	for i in range(count):
		var enemy_type := "zombie"
		# Mezcla de zombis y esqueletos.
		if randf() < 0.35:
			enemy_type = "skeleton"
		_spawn_enemy_on_surface(enemy_type)

# Spawnea un slime débil en una cueva durante el día.
func _spawn_day_cave_slime() -> void:
	# Pocos intentos para no gastar CPU.
	for i in range(4):
		if _try_spawn_slime_in_cave():
			return

# Intenta spawnear un enemigo en superficie cerca del jugador.
func _spawn_enemy_on_surface(enemy_type: String) -> void:
	var player := _get_player()
	var gm := get_tree().get_first_node_in_group("game_manager")
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	for attempt in range(8):
		var pos := _random_position_around_player(player.global_position)
		# Evitar spawns cerca de antorchas.
		if gm != null and gm.has_method("is_near_torch") and gm.is_near_torch(pos):
			continue

		var wx: int = int(floor(pos.x))
		var wz: int = int(floor(pos.z))
		var surface_y: int = gen.get_height(wx, wz)
		# No spawnear bajo el agua.
		if surface_y <= WorldGenerator.SEA_LEVEL:
			continue
		var spawn_pos := Vector3(float(wx) + 0.5, float(surface_y + 1), float(wz) + 0.5)

		# Evitar spawnear demasiado cerca del jugador en línea recta.
		if spawn_pos.distance_to(player.global_position) < min_spawn_distance:
			continue

		_spawn_enemy(enemy_type, spawn_pos)
		return

# Intenta spawnear un slime en una cueva (aire bajo superficie).
func _try_spawn_slime_in_cave() -> bool:
	var player := _get_player()
	var gm := get_tree().get_first_node_in_group("game_manager")
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return false
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return false

	for attempt in range(6):
		var pos := _random_position_around_player(player.global_position)
		if gm != null and gm.has_method("is_near_torch") and gm.is_near_torch(pos):
			continue

		var wx: int = int(floor(pos.x))
		var wz: int = int(floor(pos.z))
		var surface_y: int = gen.get_height(wx, wz)

		# Buscamos una posición de aire bajo la superficie (cueva simple).
		var found_y: int = -999
		for y in range(surface_y - 3, 2, -1):
			var b: int = gen.get_block_world(wx, y, wz)
			var below: int = gen.get_block_world(wx, y - 1, wz)
			if b == BlockTypes.AIRE and BlockTypes.is_solid(below):
				found_y = y
				break

		if found_y < 0:
			continue

		var spawn_pos := Vector3(float(wx) + 0.5, float(found_y + 0.1), float(wz) + 0.5)
		# Solo si está razonablemente cerca pero no encima del jugador.
		var dist := spawn_pos.distance_to(player.global_position)
		if dist < 8.0 or dist > max_spawn_distance:
			continue

		_spawn_enemy("slime", spawn_pos)
		return true

	return false

# Crea una instancia de enemigo.
func _spawn_enemy(enemy_type: String, spawn_pos: Vector3) -> void:
	var scene: PackedScene = load("res://scenes/Enemy.tscn")
	if scene == null:
		return
	var enemy := scene.instantiate()
	enemy.set("enemy_type", enemy_type)
	enemy.global_position = spawn_pos
	get_tree().current_scene.add_child(enemy)

# Genera una posición aleatoria alrededor del jugador.
func _random_position_around_player(player_pos: Vector3) -> Vector3:
	var angle: float = randf() * TAU
	var dist: float = randf_range(min_spawn_distance, max_spawn_distance)
	return Vector3(player_pos.x + cos(angle) * dist, player_pos.y, player_pos.z + sin(angle) * dist)

# Obtiene el jugador.
func _get_player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D

# Elimina enemigos demasiado lejos para mantener rendimiento.
func _cleanup_far_enemies() -> void:
	var player := _get_player()
	if player == null:
		return
	# Solo limpiamos de vez en cuando usando un umbral simple.
	if randf() > 0.05:
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == null or not is_instance_valid(e):
			continue
		if not (e is Node3D):
			continue
		# No eliminamos al jefe para no romper la progresi?n.
		if e.get("enemy_type") == "boss_slime":
			continue
		if e.global_position.distance_to(player.global_position) > 70.0:
			e.queue_free()
