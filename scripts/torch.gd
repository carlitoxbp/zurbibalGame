extends Node3D
# Antorcha colocable.
# Emite luz y sirve para evitar spawns de enemigos en un radio.

@export var light_energy: float = 2.0
@export var light_range: float = 12.0

var _removed: bool = false

func _ready() -> void:
	# A??adimos al grupo de antorchas.
	add_to_group("torch")
	# Si la luz existe, aplicamos par?metros.
	var light := get_node_or_null("OmniLight3D")
	if light is OmniLight3D:
		light.light_energy = light_energy
		light.omni_range = light_range
		light.shadow_enabled = true
	# Registramos la antorcha en el GameManager (para bloquear spawns).
	call_deferred("_register_torch")

# Registra la antorcha en el GameManager.
func _register_torch() -> void:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("register_torch"):
		gm.register_torch(global_position)

# Permite quitar la antorcha golpeandola (clic izq).
func take_damage(_amount: float, attacker: Node = null) -> void:
	remove_torch(attacker)

func remove_torch(attacker: Node = null) -> void:
	if _removed:
		return
	_removed = true
	# Devolver antorcha al jugador si hay espacio.
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("add_item"):
		attacker.add_item("antorcha", 1)
		if attacker.has_method("_show_message"):
			attacker._show_message("Antorcha recogida")
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("unregister_torch"):
		gm.unregister_torch(global_position)
	queue_free()

func _exit_tree() -> void:
	# Al quitarse, desregistramos la antorcha del GameManager.
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("unregister_torch"):
		gm.unregister_torch(global_position)
