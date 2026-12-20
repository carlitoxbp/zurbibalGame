extends Node3D
# Anzuelo/boya de pesca.
# Se lanza con una velocidad inicial, cae por gravedad simple y detecta si entra en agua.

signal landed_in_water(world_pos: Vector3)
signal landed_on_ground(world_pos: Vector3)

# Velocidad actual del proyectil.
var velocity: Vector3 = Vector3.ZERO
# Gravedad simple para el arco del lanzamiento.
@export var gravity_force: float = 9.8
# Tiempo máximo de vida.
@export var max_lifetime: float = 5.0

var _lifetime: float = 0.0
var _active: bool = true
var _generator: WorldGenerator = null

func _ready() -> void:
	# Buscamos el generador para comprobar bloques (agua/sólido).
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager != null and chunk_manager.has_method("get_generator"):
		_generator = chunk_manager.get_generator()

func _process(delta: float) -> void:
	if not _active:
		return

	_lifetime += delta
	if _lifetime >= max_lifetime:
		# Si tarda demasiado, se considera fallido.
		_active = false
		landed_on_ground.emit(global_position)
		queue_free()
		return

	# Movimiento balístico simple.
	velocity.y -= gravity_force * delta
	global_position += velocity * delta

	# Comprobamos el bloque en la posición actual.
	var block_id := _get_block_at(global_position)
	if block_id == BlockTypes.AGUA:
		_active = false
		# Flotamos un poco sobre el agua.
		global_position.y = floor(global_position.y) + 0.8
		landed_in_water.emit(global_position)
		return

	# Si toca un bloque sólido, falla.
	if BlockTypes.is_solid(block_id):
		_active = false
		landed_on_ground.emit(global_position)
		queue_free()
		return

	# Si cae muy abajo, falla.
	if global_position.y < -10.0:
		_active = false
		landed_on_ground.emit(global_position)
		queue_free()

# Obtiene el tipo de bloque en una posición mundial.
func _get_block_at(world_pos: Vector3) -> int:
	if _generator == null:
		return BlockTypes.AIRE
	var wx: int = int(floor(world_pos.x))
	var wy: int = int(floor(world_pos.y))
	var wz: int = int(floor(world_pos.z))
	return _generator.get_block_world(wx, wy, wz)

# Lanza el anzuelo desde un origen en una dirección.
func launch(start_pos: Vector3, dir: Vector3, force: float = 8.0) -> void:
	global_position = start_pos
	velocity = dir.normalized() * force
	velocity.y += 3.0 # Arco hacia arriba.
	_active = true
	_lifetime = 0.0
