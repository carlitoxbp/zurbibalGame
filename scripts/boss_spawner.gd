extends Node
# Spawner simple de jefes.
# - Rey Slime: aparece al minar suficiente piedra.
# - Dragon: solo aparece en bioma montana.

@export var boss_scene_path: String = "res://scenes/Enemy.tscn"
@export var stone_to_spawn: int = 10

var _boss_spawned: bool = false
var _dragon_timer: float = 20.0

func _process(delta: float) -> void:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm == null:
		return

	# Rey Slime por progreso de mineria.
	var stone_mined := 0
	if "stone_mined" in gm:
		stone_mined = int(gm.stone_mined)
	if not _boss_spawned and stone_mined >= stone_to_spawn:
		if _is_player_in_cave():
			_spawn_boss("boss_slime", Vector3(0, 1.0, 0))
			_boss_spawned = true

	# Dragon: solo en montana, raro.
	_dragon_timer -= delta
	if _dragon_timer <= 0.0:
		_dragon_timer = 25.0
		_try_spawn_dragon()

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

func _try_spawn_dragon() -> void:
	# Solo 1 dragon activo a la vez.
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != null and "enemy_type" in e and String(e.enemy_type) == "dragon_boss":
			return

	var player := get_tree().get_first_node_in_group("player")
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or cm == null or not cm.has_method("get_generator"):
		return
	var gen: WorldGenerator = cm.get_generator()
	if gen == null:
		return
	var ppos := (player as Node3D).global_position
	var biome = gen.get_biome(int(floor(ppos.x)), int(floor(ppos.z)))
	# Solo en montana.
	if int(biome) != int(WorldGenerator.Biome.MONTANA):
		return

	var spawn_pos := ppos + Vector3(randf_range(-20.0, 20.0), 8.0, randf_range(-20.0, 20.0))
	_spawn_boss("dragon_boss", spawn_pos - ppos)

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
