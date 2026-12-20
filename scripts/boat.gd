extends Node3D
# Bote simple para navegar en el agua.

@export var move_speed: float = 6.0
@export var turn_speed: float = 2.2

var _mounted_player: Node3D = null
var _yaw: float = 0.0

func _ready() -> void:
	add_to_group("boat")
	_load_model()
	_yaw = rotation.y

func _load_model() -> void:
	# Quitar placeholder visual si existe.
	var path := "res://assets/FreshwaterAngler_LowPoly_v1.0/exports/glb/SM_Boat_FlatBottom.glb"
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "BoatModel"
	add_child(model)
	# Ajuste básico de escala/orientación.
	model.scale = Vector3(1.0, 1.0, 1.0)

func _physics_process(delta: float) -> void:
	# Mantener el bote flotando en el nivel del agua.
	var pos := global_position
	pos.y = float(WorldGenerator.SEA_LEVEL) - 0.2
	global_position = pos

	if _mounted_player == null or not is_instance_valid(_mounted_player):
		_mounted_player = null
		return
	if not _mounted_player.is_in_group("player"):
		_mounted_player = null
		return
	# Solo controlar si es el jugador local.
	if _mounted_player.get("is_local_player") == false:
		return

	# Entrada de movimiento.
	var input_dir := 0.0
	if Input.is_key_pressed(KEY_W):
		input_dir += 1.0
	if Input.is_key_pressed(KEY_S):
		input_dir -= 1.0
	var turn_dir := 0.0
	if Input.is_key_pressed(KEY_A):
		turn_dir += 1.0
	if Input.is_key_pressed(KEY_D):
		turn_dir -= 1.0

	_yaw += turn_dir * turn_speed * delta
	rotation.y = _yaw

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length() > 0.01:
		forward = forward.normalized()
	global_position += forward * input_dir * move_speed * delta
	global_position.y = float(WorldGenerator.SEA_LEVEL) - 0.2

	# Sentar al jugador en el bote.
	_mounted_player.global_position = global_position + Vector3(0, 1.0, 0)
	if "velocity" in _mounted_player:
		_mounted_player.velocity = Vector3.ZERO

func try_mount(player: Node3D) -> bool:
	if player == null:
		return false
	if _mounted_player != null and is_instance_valid(_mounted_player):
		return false
	_mounted_player = player
	if player.has_method("set_mounted_boat"):
		player.set_mounted_boat(self)
	return true

func dismount() -> void:
	if _mounted_player != null and is_instance_valid(_mounted_player):
		if _mounted_player.has_method("set_mounted_boat"):
			_mounted_player.set_mounted_boat(null)
		# Bajar al lado del bote.
		_mounted_player.global_position = global_position + Vector3(1.5, 1.0, 0)
	_mounted_player = null

func is_mounted() -> bool:
	return _mounted_player != null and is_instance_valid(_mounted_player)

func get_mount_player() -> Node3D:
	return _mounted_player
