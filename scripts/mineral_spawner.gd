extends Node
# Genera nodos de mineral en el mundo usando assets de KayKit.
# Coloca minerales bajo tierra para que el jugador deba cavar/picar para encontrarlos.

@export var max_minerals: int = 18
@export var spawn_interval: float = 8.0
@export var min_distance: float = 8.0
@export var max_distance: float = 40.0

var _timer: float = 1.0

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = spawn_interval

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	var gm := get_tree().get_first_node_in_group("game_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return

	# Limitar cantidad total.
	var current := get_tree().get_nodes_in_group("mineral_node")
	if current.size() >= max_minerals:
		return

	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	for i in range(8):
		var angle := randf() * TAU
		var dist := randf_range(min_distance, max_distance)
		var wx := int(floor(player.global_position.x + cos(angle) * dist))
		var wz := int(floor(player.global_position.z + sin(angle) * dist))
		var surface_y: int = gen.get_height(wx, wz)
		var biome: int = gen.get_biome(wx, wz)

		# Evitar agua.
		if surface_y <= WorldGenerator.SEA_LEVEL:
			continue

		var mineral_type := _pick_mineral_for_biome(biome, surface_y, gm)
		if mineral_type == "":
			continue

		# Spawnear bajo tierra (no en superficie).
		var depth := randf_range(2.0, 6.0)
		var underground_y := float(surface_y) - depth
		if underground_y < 2.0:
			continue
		var pos := Vector3(float(wx) + 0.5, underground_y, float(wz) + 0.5)
		_spawn_mineral(mineral_type, pos)
		return

# Elige mineral según bioma/altura.
func _pick_mineral_for_biome(biome: int, surface_y: int, gm: Node) -> String:
	# Hierro: requiere desbloqueo del jefe (Rey Slime) o aparece en montaña.
	var iron_unlocked := true
	if gm != null and gm.has_method("is_resource_unlocked"):
		# Si quieres mantener bloqueo estricto, usa solo en montaña hasta desbloquear.
		iron_unlocked = gm.is_resource_unlocked("hierro")

	var roll := randf()
	match biome:
		WorldGenerator.Biome.MONTANA:
			if roll < 0.35:
				return "hierro"
			elif roll < 0.55:
				return "oro"
			elif roll < 0.70:
				return "cobre"
			elif roll < 0.80:
				return "diamante"
			return "hierro"
		WorldGenerator.Biome.PRADERA:
			if roll < 0.45 and iron_unlocked:
				return "hierro"
			elif roll < 0.65:
				return "cobre"
			return "hierro" if iron_unlocked else "cobre"
		WorldGenerator.Biome.BOSQUE:
			if roll < 0.40 and iron_unlocked:
				return "hierro"
			elif roll < 0.65:
				return "cobre"
			return "cobre"
		WorldGenerator.Biome.PLAYA:
			if roll < 0.60:
				return "cobre"
			return "oro" if surface_y > WorldGenerator.SEA_LEVEL + 1 else ""
		_:
			return "cobre"

# Crea un nodo de mineral.
func _spawn_mineral(mineral_type: String, pos: Vector3) -> void:
	var scene: PackedScene = load("res://scenes/MineralNode.tscn")
	if scene == null:
		return
	var node := scene.instantiate()
	node.global_position = pos
	node.set("mineral_type", mineral_type)
	get_tree().current_scene.add_child(node)
