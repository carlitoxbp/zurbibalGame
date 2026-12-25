extends Node
# Spawnea NPCs de crafteo cerca del punto inicial.
# Se desactivan al alejarse y reaparecen al acercarse.

@export var spawn_radius: float = 6.0
const NPC_DESPAWN_DISTANCE := 25.0

var _pending: Array[Dictionary] = []
var _defs_ready := false

func _ready() -> void:
	add_to_group("npc_spawner")
	call_deferred("_init_defs")

func _init_defs() -> void:
	# Esperar un poco a que el terreno/jugador existan.
	await get_tree().create_timer(1.0).timeout

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var base := Vector3(8, 0, 8)
	if player != null:
		base = player.global_position

	_pending = [
		{"name": "Herrero", "role": "herrero", "model_path": "res://assets/NPC/Worker by Quaternius - Yg2bQZO6Hj/Worker.fbx", "pos": base + Vector3(3, 0, 2)},
		{"name": "Carpintero", "role": "carpintero", "model_path": "res://assets/NPC/Hooded Adventurer by Quaternius - y9KWOVG21R/Medieval.fbx", "pos": base + Vector3(-3, 0, 2)},
		{"name": "Granjero", "role": "granjero", "model_path": "res://assets/NPC/Farmer by Quaternius - 7pn3R6hPvE/Farmer.fbx", "pos": base + Vector3(0, 0, -4)},
	]
	# Ajustar Y al terreno conocido.
	for i in range(_pending.size()):
		var p: Vector3 = _pending[i]["pos"]
		p.y = _get_ground_y(p) + 0.1
		_pending[i]["pos"] = p
	_defs_ready = true

func _process(_delta: float) -> void:
	if not _defs_ready:
		return
	_process_pending_spawns()
	_cleanup_far_npcs()

func _process_pending_spawns() -> void:
	if _pending.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	var remaining: Array[Dictionary] = []
	for item in _pending:
		var pos: Vector3 = item.get("pos", Vector3.ZERO)
		if player.global_position.distance_to(pos) > NPC_DESPAWN_DISTANCE:
			remaining.append(item)
			continue
		# Esperar a que el chunk este cargado.
		if cm != null and cm.has_method("is_chunk_loaded_at_world"):
			if not cm.is_chunk_loaded_at_world(pos):
				remaining.append(item)
				continue
		if _npc_already_exists(String(item.get("role", "")), pos):
			continue
		_spawn_npc(item)
	_pending = remaining

func _spawn_npc(item: Dictionary) -> void:
	var npc_name := String(item.get("name", "NPC"))
	var role := String(item.get("role", "aldeano"))
	var model_path := String(item.get("model_path", ""))
	var pos: Vector3 = item.get("pos", Vector3.ZERO)
	var npc := CharacterBody3D.new()
	npc.set_script(load("res://scripts/npc.gd"))
	npc.name = "NPC_%s" % role
	npc.npc_name = npc_name
	npc.npc_role = role
	npc.model_path = model_path
	# Marcar def para poder reaparecer al acercarse (solo este spawner).
	npc.set_meta("npc_spawner_owned", true)
	npc.set_meta("npc_spawner_def", item.duplicate(true))
	get_tree().current_scene.add_child(npc)
	var y := _get_ground_y(pos)
	npc.global_position = Vector3(pos.x, y + 0.1, pos.z)

# Retira NPCs de crafteo lejos y los vuelve a encolar para reaparecer.
func _cleanup_far_npcs() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var far: Array = []
	for n in get_tree().get_nodes_in_group("npc"):
		if n == null or not (n is CharacterBody3D):
			continue
		var npc: CharacterBody3D = n
		if not npc.has_meta("npc_spawner_owned"):
			continue
		if player.global_position.distance_to(npc.global_position) > NPC_DESPAWN_DISTANCE:
			far.append(npc)
	for npc in far:
		var def: Dictionary = {}
		if npc.has_meta("npc_spawner_def"):
			def = npc.get_meta("npc_spawner_def")
		if def.is_empty():
			def = {
				"name": npc.npc_name,
				"role": String(npc.get_role()) if npc.has_method("get_role") else npc.npc_role,
				"model_path": npc.model_path,
				"pos": npc.global_position,
			}
		npc.queue_free()
		npc.remove_from_group("npc")
		if not _has_pending_role(String(def.get("role", ""))):
			_pending.append(def)

func _has_pending_role(role: String) -> bool:
	for item in _pending:
		if String(item.get("role", "")) == role:
			return true
	return false

func _npc_already_exists(role: String, pos: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("npc"):
		if n == null or not (n is Node3D):
			continue
		var n3 := n as Node3D
		if role != "" and n.has_method("get_role") and String(n.get_role()) == role:
			return true
		if n3.global_position.distance_to(pos) < 1.5:
			return true
	return false

# API usada por VillageGenerator.
func spawn_npc_at(npc_name: String, role: String, model_path: String, pos: Vector3) -> Node:
	# Evitar duplicado por rol.
	for n in get_tree().get_nodes_in_group("npc"):
		if n != null and n.has_method("get_role") and String(n.get_role()) == role:
			return n
	var item := {"name": npc_name, "role": role, "model_path": model_path, "pos": pos}
	_spawn_npc(item)
	var npcs := get_tree().get_nodes_in_group("npc")
	return npcs[npcs.size() - 1] if not npcs.is_empty() else null

func _get_ground_y(pos: Vector3) -> float:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen: WorldGenerator = cm.get_generator()
		if gen != null:
			return float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
	return pos.y
