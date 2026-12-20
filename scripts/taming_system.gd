extends Node
# Sistema de domesticación.
# Mantén clic derecho con el alimento correcto mirando a un animal para llenar confianza.

@export var tame_range: float = 4.0
@export var trust_per_second: float = 25.0 # 4s para llenar 100

var _active_animal: Node = null
var _is_taming: bool = false

func _ready() -> void:
	add_to_group("taming_system")

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_stop_taming()
		return

	# Solo domesticar si el jugador mantiene clic derecho.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_stop_taming()
		return

	# No domesticar si el mouse no está capturado (UI abierta).
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_stop_taming()
		return

	# Necesitamos un item de comida válido seleccionado.
	if not ("hotbar_slots" in player) or not ("selected_slot" in player):
		_stop_taming()
		return

	var item_id: String = String(player.hotbar_slots[player.selected_slot])
	if not _is_tame_food(item_id):
		_stop_taming()
		return

	# Buscar animal objetivo.
	var animal := _get_target_animal(player)
	if animal == null:
		_stop_taming()
		return

	# Lobo agresivo: no se puede domesticar.
	if bool(animal.get("is_aggressive")) == true:
		_show_hint("Este lobo es agresivo y no se puede domesticar.")
		_stop_taming()
		return

	# Comprobar alimento correcto para ese animal.
	var required: String = String(animal.get("tame_food"))
	if item_id != required:
		# Mensaje suave ocasional.
		_show_hint("Ese animal necesita: %s" % required)
		_stop_taming()
		return

	if not player.has_method("get_item_count") or player.get_item_count(item_id) <= 0:
		_show_hint("No tienes %s" % item_id)
		_stop_taming()
		return

	# Iniciar/continuar domesticación.
	_active_animal = animal
	_is_taming = true

	var done: bool = false
	if animal.has_method("add_trust"):
		done = animal.add_trust(trust_per_second * delta)

	# Consumir comida poco a poco (cada ~1 segundo de tame).
	_consume_food_tick(player, item_id, delta)

	_update_hud(animal)

	# Si se completó, notificar y parar.
	if done:
		if player.has_method("_show_message"):
			player._show_message("¡Animal domesticado!")
		_stop_taming()

# Consume comida gradualmente durante el tame.
var _food_consume_accum: float = 0.0
func _consume_food_tick(player: Node, item_id: String, delta: float) -> void:
	_food_consume_accum += delta
	if _food_consume_accum < 1.2:
		return
	_food_consume_accum = 0.0
	if player.has_method("get_item_count") and player.get_item_count(item_id) > 0:
		if player.has_method("add_item"):
			player.add_item(item_id, -1)

# Devuelve el animal salvaje al que apunta el jugador.
func _get_target_animal(player: Node) -> Node:
	var camera := player.get_node_or_null("Camera3D")
	if camera == null:
		return null
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var end: Vector3 = origin + dir * tame_range

	# Primero raycast.
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [player]
	var result: Dictionary = space.intersect_ray(query)
	if not result.is_empty():
		var collider: Object = result.get("collider")
		if collider != null and collider is Node and collider.is_in_group("animal"):
			if not bool(collider.get("is_tamed")):
				return collider

	# Fallback por cercanía (más cómodo).
	var best: Node = null
	var best_dist := tame_range
	for a in get_tree().get_nodes_in_group("animal"):
		if a == null or not is_instance_valid(a):
			continue
		if not (a is Node3D):
			continue
		if bool(a.get("is_tamed")):
			continue
		var d: float = player.global_position.distance_to(a.global_position)
		if d < best_dist:
			best_dist = d
			best = a
	return best

# Indica si un item sirve para domesticar.
func _is_tame_food(item_id: String) -> bool:
	return item_id == "hueso" or item_id == "trigo" or item_id == "zanahoria"

# Actualiza barra de confianza en HUD.
func _update_hud(animal: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	var trust: float = float(animal.get("trust"))
	var trust_max: float = float(animal.get("trust_max"))
	var pct: int = int((trust / maxf(trust_max, 1.0)) * 100.0)
	var aname: String = String(animal.get("pet_name"))
	var atype: String = String(animal.get("animal_type"))
	if hud.has_method("show_message"):
		hud.show_message("Domesticando %s (%s): %d%% (mantén clic der)" % [aname, atype, pct], 0.2)
	if hud.has_method("update_taming_bar"):
		hud.update_taming_bar(true, pct, aname)

# Muestra pista ocasional.
var _hint_timer: float = 0.0
func _show_hint(text: String) -> void:
	_hint_timer -= get_process_delta_time()
	if _hint_timer > 0.0:
		return
	_hint_timer = 1.0
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message(text, 0.8)

# Detiene estado de domesticación.
func _stop_taming() -> void:
	_is_taming = false
	_active_animal = null
	_food_consume_accum = 0.0
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("update_taming_bar"):
		hud.update_taming_bar(false, 0, "")

# Indica si hay domesticación activa.
func is_taming() -> bool:
	return _is_taming
