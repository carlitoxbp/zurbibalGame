extends Node
# Genera árboles en el mundo usando assets de Quaternius.
# Los árboles se pueden destruir para obtener madera.

@export var max_trees: int = 90
@export var spawn_interval: float = 2.0
@export var min_distance: float = 6.0
@export var max_distance: float = 55.0

var _timer: float = 0.5

func _ready() -> void:
	_apply_settings()

func _apply_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	trees_enabled = bool(gs.trees_enabled)
	spawn_interval = float(gs.tree_spawn_interval)
	# Ajustar cantidad máxima según preset.
	if not trees_enabled:
		max_trees = 0
	elif spawn_interval >= 7.0:
		max_trees = 25
	elif spawn_interval <= 2.0:
		max_trees = 140
	else:
		max_trees = 90

var trees_enabled: bool = true

func _process(delta: float) -> void:
	_apply_settings()
	if not trees_enabled:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = spawn_interval

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return

	var trees := get_tree().get_nodes_in_group("tree_node")
	if trees.size() >= max_trees:
		return

	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	# En bosque/montana spawnear mas arboles por ciclo.
	var spawned := 0
	var target_spawn := 1
	var player_biome := gen.get_biome(int(floor(player.global_position.x)), int(floor(player.global_position.z)))
	if player_biome == WorldGenerator.Biome.BOSQUE or player_biome == WorldGenerator.Biome.MONTANA:
		target_spawn = 4

	for i in range(24):
		var angle := randf() * TAU
		var dist := randf_range(min_distance, max_distance)
		var wx := int(floor(player.global_position.x + cos(angle) * dist))
		var wz := int(floor(player.global_position.z + sin(angle) * dist))
		var surface_y: int = gen.get_height(wx, wz)
		var biome: int = gen.get_biome(wx, wz)

		# No poner arboles en agua/costa.
		if surface_y <= WorldGenerator.SEA_LEVEL + 1:
			continue

		var tree_type := _pick_tree_type(biome)
		if tree_type == "":
			continue

		var min_tree_dist := 4.0
		if biome == WorldGenerator.Biome.BOSQUE:
			min_tree_dist = 2.2
		elif biome == WorldGenerator.Biome.MONTANA:
			min_tree_dist = 2.8

		var pos := Vector3(float(wx) + 0.5, float(surface_y), float(wz) + 0.5)
		if _is_too_close(pos, min_tree_dist):
			continue

		_spawn_tree(tree_type, pos)
		spawned += 1
		if spawned >= target_spawn:
			return

# Elige tipo de árbol según bioma.
func _pick_tree_type(biome: int) -> String:
	match biome:
		WorldGenerator.Biome.BOSQUE:
			return "common" if randf() < 0.6 else "birch"
		WorldGenerator.Biome.PRADERA:
			return "common" if randf() < 0.7 else "birch"
		WorldGenerator.Biome.MONTANA:
			return "pine" if randf() < 0.7 else "dead"
		WorldGenerator.Biome.PLAYA:
			return "" if randf() < 0.7 else "dead"
		_:
			return "common"

# Evita amontonar árboles.
func _is_too_close(pos: Vector3, min_dist: float) -> bool:
	for t in get_tree().get_nodes_in_group("tree_node"):
		if t == null or not is_instance_valid(t):
			continue
		if t is Node3D and t.global_position.distance_to(pos) < min_dist:
			return true
	return false

# Crea un árbol.
func _spawn_tree(tree_type: String, pos: Vector3) -> void:
	var scene: PackedScene = load("res://scenes/TreeNode.tscn")
	if scene == null:
		return
	var tree := scene.instantiate()
	tree.set("tree_type", tree_type)
	tree.global_position = pos
	get_tree().current_scene.add_child(tree)
