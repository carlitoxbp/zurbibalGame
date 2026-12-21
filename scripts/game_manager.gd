extends Node
# Gestor global del juego (single-player).
# Guarda estado compartido: punto de spawn, desbloqueos de jefes y utilidades.
# También registra antorchas para evitar spawns cercanos.

# Punto de respawn del jugador.
var spawn_position: Vector3 = Vector3(8, -20, 8)

# Desbloqueos por jefe derrotado (ej: "hierro" tras Rey Slime).
var unlocked_resources: Dictionary = {
	"hierro": false,
}

# Lista de posiciones de antorchas activas (para bloquear spawn de enemigos).
var torch_positions: Array[Vector3] = []
var campfire_positions: Array[Vector3] = []

# Radio en el que una antorcha evita spawns.
@export var torch_safe_radius: float = 10.0
@export var campfire_safe_radius: float = 30.0

func _ready() -> void:
	add_to_group("game_manager")

# Marca un recurso como desbloqueado.
func unlock_resource(resource_name: String) -> void:
	unlocked_resources[resource_name] = true

# Consulta si un recurso está desbloqueado.
func is_resource_unlocked(resource_name: String) -> bool:
	return bool(unlocked_resources.get(resource_name, false))

# Registra una antorcha colocada.
func register_torch(world_pos: Vector3) -> void:
	# Evitamos duplicados.
	for p in torch_positions:
		if p.distance_to(world_pos) < 0.5:
			return
	torch_positions.append(world_pos)

# Elimina una antorcha registrada (si se destruye).
func unregister_torch(world_pos: Vector3) -> void:
	for i in range(torch_positions.size() - 1, -1, -1):
		if torch_positions[i].distance_to(world_pos) < 0.5:
			torch_positions.remove_at(i)
			return

# Comprueba si una posición está dentro del radio seguro de alguna antorcha.
# Registra una fogata (radio grande para evitar spawns).
func register_campfire(world_pos: Vector3) -> void:
	for p in campfire_positions:
		if p.distance_to(world_pos) < 0.5:
			return
	campfire_positions.append(world_pos)

func unregister_campfire(world_pos: Vector3) -> void:
	for i in range(campfire_positions.size() - 1, -1, -1):
		if campfire_positions[i].distance_to(world_pos) < 0.5:
			campfire_positions.remove_at(i)
			return

# Comprueba si una posicion esta dentro del radio seguro de alguna antorcha/fogata.
func is_near_torch(world_pos: Vector3, radius: float = -1.0) -> bool:
	var r: float = radius
	if r < 0.0:
		r = torch_safe_radius
	for p in torch_positions:
		if p.distance_to(world_pos) <= r:
			return true
	for p in campfire_positions:
		if p.distance_to(world_pos) <= maxf(r, campfire_safe_radius):
			return true
	return false

func get_day_night() -> Node:
	return get_tree().get_first_node_in_group("day_night")

# Indica si es de noche actualmente.
func is_night() -> bool:
	var dn := get_day_night()
	if dn != null and dn.has_method("get"):
		return bool(dn.get("is_night"))
	return false
