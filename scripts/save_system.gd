extends Node
# Sistema de guardado simple.
# Guarda y carga mascotas domesticadas (y posición básica del jugador) en user://savegame.json.

const SAVE_PATH := "user://savegame.json"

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
	var data: Dictionary = {
		"version": 1,
		"pets": [],
		"player": {},
		"villages": [],
	}

	# Guardar mascotas.
	for pet in get_tree().get_nodes_in_group("pet"):
		if pet == null or not is_instance_valid(pet):
			continue
		if pet.has_method("get_save_data"):
			data["pets"].append(pet.get_save_data())

	# Guardar aldeas generadas.
	var vg := get_tree().get_first_node_in_group("village_generator")
	if vg != null and vg.has_method("get_save_data"):
		data["villages"] = vg.get_save_data()

	# Guardar jugador (posición e inventario básico).
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		var inv: Dictionary = {}
		if "inventory" in player:
			inv = (player.inventory as Dictionary).duplicate()
		data["player"] = {
			"pos_x": player.global_position.x,
			"pos_y": player.global_position.y,
			"pos_z": player.global_position.z,
			"health": float(player.get("health")) if "health" in player else 100.0,
			"hunger": float(player.get("hunger")) if "hunger" in player else 100.0,
			"stamina": float(player.get("stamina")) if "stamina" in player else 100.0,
			"inventory": inv,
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
	if "inventory" in player and typeof(p.get("inventory")) == TYPE_DICTIONARY:
		var inv: Dictionary = p.get("inventory")
		for k in inv.keys():
			player.inventory[String(k)] = clampi(int(inv[k]), 0, 99)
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
