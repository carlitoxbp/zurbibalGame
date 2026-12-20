extends Node
# Spawnea NPCs de crafteo cerca del punto inicial.

@export var spawn_radius: float = 6.0

func _ready() -> void:
	add_to_group("npc_spawner")
	call_deferred("_spawn_npcs")

func _spawn_npcs() -> void:
	# Esperar un poco a que el terreno exista.
	await get_tree().create_timer(1.0).timeout

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var base := Vector3(8, 0, 8)
	if player != null:
		base = player.global_position

	_spawn_npc("Herrero", "herrero", "res://assets/NPC/Worker by Quaternius - Yg2bQZO6Hj/Worker.fbx", base + Vector3(3, 0, 2))
	_spawn_npc("Carpintero", "carpintero", "res://assets/NPC/Hooded Adventurer by Quaternius - y9KWOVG21R/Medieval.fbx", base + Vector3(-3, 0, 2))
	_spawn_npc("Granjero", "granjero", "res://assets/NPC/Farmer by Quaternius - 7pn3R6hPvE/Farmer.fbx", base + Vector3(0, 0, -4))

func _spawn_npc(npc_name: String, role: String, model_path: String, pos: Vector3) -> void:
	var npc := CharacterBody3D.new()
	npc.set_script(load("res://scripts/npc.gd"))
	npc.name = "NPC_%s" % role
	npc.npc_name = npc_name
	npc.npc_role = role
	npc.model_path = model_path
	get_tree().current_scene.add_child(npc)

	# Ajustar a altura de terreno.
	var y := _get_ground_y(pos)
	npc.global_position = Vector3(pos.x, y + 0.1, pos.z)

# API usada por VillageGenerator.
func spawn_npc_at(npc_name: String, role: String, model_path: String, pos: Vector3) -> Node:
	# Evitar duplicado por rol.
	for n in get_tree().get_nodes_in_group("npc"):
		if n != null and n.has_method("get_role") and String(n.get_role()) == role:
			return n
	_spawn_npc(npc_name, role, model_path, pos)
	# Devolver el último NPC creado (aprox).
	var npcs := get_tree().get_nodes_in_group("npc")
	return npcs[npcs.size() - 1] if not npcs.is_empty() else null

func _get_ground_y(pos: Vector3) -> float:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen: WorldGenerator = cm.get_generator()
		if gen != null:
			return float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
	return pos.y
