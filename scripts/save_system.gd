extends Node
# Sistema de guardado simple.
# Guarda y carga mascotas domesticadas (y posición básica del jugador) en user://savegame.json.

const SAVE_PATH := "user://savegame.json"
const INV = preload("res://scripts/inventory_system.gd")
const BOAT_SCRIPT = preload("res://scripts/boat.gd")

@export var auto_save_seconds: float = 20.0
var _timer: float = 0.0
var _loaded: bool = false

func _ready() -> void:
	add_to_group("save_system")
	# Cargar después de que el mundo esté listo.
	call_deferred("_load_game")

func _process(delta: float) -> void:
	_timer += delta
	if _timer >= auto_save_seconds:
		_timer = 0.0
		save_game()

func _exit_tree() -> void:
	save_game()

# Guarda el estado de mascotas y jugador.
func save_game() -> void:
	# Obtener semilla del mundo (para regenerar el mismo mundo al cargar).
	var world_seed := 1337
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and "world_seed" in net:
		world_seed = int(net.world_seed)
	else:
		var tm := get_tree().get_first_node_in_group("chunk_manager")
		if tm != null and "world_seed" in tm:
			world_seed = int(tm.world_seed)

	var data: Dictionary = {
		"version": 5,
		"world_seed": world_seed,
		"pets": [],
		"boats": [],
		"player": {},
		"villages": [],
		"crops": [],
	}

	# Guardar mascotas (incluye caballos domesticados y su vínculo de montura).
	for pet in get_tree().get_nodes_in_group("pet"):
		if pet == null or not is_instance_valid(pet):
			continue
		if pet.has_method("get_save_data"):
			data["pets"].append(pet.get_save_data())

	# Guardar botes colocados (posición y vínculo de montura).
	for boat in get_tree().get_nodes_in_group("boat"):
		if boat == null or not is_instance_valid(boat):
			continue
		if boat.has_method("get_save_data"):
			data["boats"].append(boat.get_save_data())

	# Guardar aldeas generadas.
	var vg := get_tree().get_first_node_in_group("village_generator")
	if vg != null and vg.has_method("get_save_data"):
		data["villages"] = vg.get_save_data()

	# Guardar cultivos plantados.
	for crop in get_tree().get_nodes_in_group("crop"):
		if crop == null or not is_instance_valid(crop):
			continue
		if crop.has_method("get_save_data"):
			data["crops"].append(crop.get_save_data())

	# Guardar jugador (posición, 36 slots exactos y vista legacy).
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		var inv: Dictionary = {}
		if "inventory" in player:
			inv = (player.inventory as Dictionary).duplicate()
		var slots_data: Array = []
		if "inv_system" in player and player.inv_system != null:
			slots_data = player.inv_system.get_save_data()
		data["player"] = {
			"pos_x": player.global_position.x,
			"pos_y": player.global_position.y,
			"pos_z": player.global_position.z,
			"health": float(player.get("health")) if "health" in player else 100.0,
			"hunger": float(player.get("hunger")) if "hunger" in player else 100.0,
			"stamina": float(player.get("stamina")) if "stamina" in player else 100.0,
			"inventory": inv,
			"slots": slots_data,
			"selected_slot": int(player.get("selected_slot")) if "selected_slot" in player else 0,
		}

	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()

# Carga el estado guardado.
func _load_game() -> void:
	if _loaded:
		return
	_loaded = true

	# Solo cargar si el menu indico "Cargar Partida".
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and "load_saved_game" in net and not bool(net.load_saved_game):
		return

	if not FileAccess.file_exists(SAVE_PATH):
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	# Restaurar semilla del mundo (por seguridad; el menu ya la setea antes de cargar escena).
	if data.has("world_seed"):
		var saved_seed := int(data.get("world_seed", 1337))
		var net2 := get_node_or_null("/root/NetworkManager")
		if net2 != null and "world_seed" in net2:
			net2.world_seed = saved_seed
			net2.manual_seed = saved_seed
		var tm := get_tree().get_first_node_in_group("chunk_manager")
		if tm != null and tm.has_method("set_world_seed"):
			tm.set_world_seed(saved_seed)

	# Cargar aldeas guardadas (antes de que el generador cree otras distintas).
	var villages: Array = data.get("villages", [])
	var vg := get_tree().get_first_node_in_group("village_generator")
	if vg != null and vg.has_method("load_from_save_data"):
		vg.load_from_save_data(villages)

	# Cargar mascotas.
	var pets: Array = data.get("pets", [])
	for pet_data in pets:
		if typeof(pet_data) != TYPE_DICTIONARY:
			continue
		_spawn_saved_pet(pet_data)

	# Cargar botes guardados.
	var boats: Array = data.get("boats", [])
	for boat_data in boats:
		if typeof(boat_data) != TYPE_DICTIONARY:
			continue
		_spawn_saved_boat(boat_data)

	# Cargar cultivos guardados.
	var crops: Array = data.get("crops", [])
	for crop_data in crops:
		if typeof(crop_data) != TYPE_DICTIONARY:
			continue
		_spawn_saved_crop(crop_data)

	# Cargar jugador.
	var p: Dictionary = data.get("player", {})
	var player := get_tree().get_first_node_in_group("player")
	if player != null and not p.is_empty():
		# Esperar a que el spawn inicial termine, luego aplicar.
		call_deferred("_apply_player_save", p, 0)

# Aplica datos guardados al jugador (deferido).
func _apply_player_save(p: Dictionary, retry: int = 0) -> void:
	if not is_inside_tree():
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	# Solo aplicar si ya hizo spawn.
	if player.get("_spawned") != true:
		# Reintentar en el siguiente frame (con límite para evitar loops infinitos).
		if retry < 600:
			call_deferred("_apply_player_save", p, retry + 1)
		return

	player.global_position = Vector3(
		float(p.get("pos_x", player.global_position.x)),
		float(p.get("pos_y", player.global_position.y)),
		float(p.get("pos_z", player.global_position.z))
	)
	if "health" in player:
		player.health = float(p.get("health", 100.0))
	if "hunger" in player:
		player.hunger = float(p.get("hunger", 100.0))
	if "stamina" in player:
		player.stamina = float(p.get("stamina", 100.0))
	# Restaurar 36 slots exactos (item_id, cantidad y metadata/durabilidad).
	if "inv_system" in player and player.inv_system != null:
		if p.has("slots") and typeof(p["slots"]) == TYPE_ARRAY and (p["slots"] as Array).size() == INV.SLOT_COUNT:
			player.inv_system.load_from_save_data(p["slots"])
		elif typeof(p.get("inventory")) == TYPE_DICTIONARY:
			# Compatibilidad con guardados anteriores (dict id -> cantidad).
			player.inv_system.load_from_save_data(p["inventory"])
		if player.has_method("_sync_legacy_inventory"):
			player._sync_legacy_inventory()
	elif "inventory" in player and typeof(p.get("inventory")) == TYPE_DICTIONARY:
		var inv: Dictionary = p.get("inventory")
		for k in inv.keys():
			player.inventory[String(k)] = clampi(int(inv[k]), 0, 99)
	if "selected_slot" in player:
		player.selected_slot = clampi(int(p.get("selected_slot", 0)), 0, 8)
	if player.has_method("_update_hud"):
		player._update_hud()

# Crea una mascota guardada.
func _spawn_saved_pet(pet_data: Dictionary) -> void:
	var scene: PackedScene = load("res://scenes/Animal.tscn")
	if scene == null:
		return
	var pet := scene.instantiate()
	get_tree().current_scene.add_child(pet)
	if pet.has_method("load_save_data"):
		pet.load_save_data(pet_data)

# Crea un bote guardado.
func _spawn_saved_boat(boat_data: Dictionary) -> void:
	var boat := Node3D.new()
	boat.set_script(BOAT_SCRIPT)
	get_tree().current_scene.add_child(boat)
	if boat.has_method("load_save_data"):
		boat.load_save_data(boat_data)

# Crea un cultivo guardado.
func _spawn_saved_crop(crop_data: Dictionary) -> void:
	var scene: PackedScene = load("res://scenes/Crop.tscn")
	if scene == null:
		return
	var crop := scene.instantiate()
	var pos_arr: Array = crop_data.get("pos", [0, 0, 0])
	if pos_arr.size() >= 3:
		(crop as Node3D).global_position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	get_tree().current_scene.add_child(crop)
	if crop.has_method("load_from_data"):
		crop.load_from_data(crop_data)
