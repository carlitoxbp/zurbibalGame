extends Node
# Spawner simple de jefes.
# - Rey Slime: aparece al minar suficiente piedra.

@export var boss_scene_path: String = "res://scenes/Enemy.tscn"
@export var stone_to_spawn: int = 10

var _boss_spawned: bool = false

func _process(_delta: float) -> void:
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
