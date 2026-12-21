extends Node
# Spawner simple de jefes.
# - Rey Slime: aparece al minar suficiente piedra.
# - Dragón: aparece de vez en cuando (uno a la vez).

@export var boss_scene_path: String = "res://scenes/Enemy.tscn"
@export var stone_to_spawn: int = 10
@export var dragon_spawn_seconds: float = 180.0

var _boss_spawned: bool = false
var _dragon_spawned: bool = false
var _dragon_timer: float = 120.0

func _process(delta: float) -> void:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm == null:
		return

	# Rey Slime por progreso de minería.
	var stone_mined := 0
	if "stone_mined" in gm:
		stone_mined = int(gm.stone_mined)
	if not _boss_spawned and stone_mined >= stone_to_spawn:
		if _is_player_in_cave():
			_spawn_boss("boss_slime", Vector3(0, 1.0, 0))
			_boss_spawned = true

	# Dragón: aparece de vez en cuando (solo uno).
	_dragon_timer -= delta
	if _dragon_timer <= 0.0:
		_dragon_timer = dragon_spawn_seconds
		if not _dragon_exists():
			_spawn_dragon_near_player()

func _is_player_in_cave() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return false
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return false
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return false
	return (player as Node3D).global_position.y < float(gen.surface_y - 2)

func _dragon_exists() -> bool:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != null and is_instance_valid(e) and e.get("enemy_type") == "dragon_boss":
			return true
	return false

func _spawn_boss(enemy_type: String, offset: Vector3) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var spawn_pos: Vector3 = (player as Node3D).global_position + offset
	var scene: PackedScene = load(boss_scene_path)
	if scene == null:
		return
	var boss := scene.instantiate()
	boss.set("enemy_type", enemy_type)
	boss.global_position = spawn_pos
	get_tree().current_scene.add_child(boss)

func _spawn_dragon_near_player() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var ppos: Vector3 = (player as Node3D).global_position

	# Solo spawnear si el jugador está en bioma de montaña.
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return
	var wx := int(floor(ppos.x))
	var wz := int(floor(ppos.z))
	var biome: int = gen.get_biome(wx, wz)
	if biome != WorldGenerator.Biome.MONTANA:
		return

	var surface_y: int = gen.get_height(wx + 10, wz + 10)
	var spawn_pos: Vector3 = Vector3(ppos.x + 10.0, float(surface_y + 20), ppos.z + 10.0)
	_spawn_boss("dragon_boss", spawn_pos - ppos)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message("¡Un dragón aparece en las montañas!", 4.0)