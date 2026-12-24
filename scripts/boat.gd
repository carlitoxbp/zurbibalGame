extends Node3D
# Bote simple para navegar en el agua (montura estilo Minecraft).
# Expone el mismo interfaz que el caballo: nodo "Seat", is_mounted, rider,
# is_mountable(), set_mounted() y mount_id para sincronización por red.

@export var move_speed: float = 6.0
@export var turn_speed: float = 2.2
# Ajuste manual del asiento dentro del bote.
@export var seat_offset: Vector3 = Vector3(0.0, 0.55, 0.0)

var is_mounted: bool = false
var rider: Node3D = null
var mount_id: int = 0
var _saved_mount_link: int = 0

var _yaw: float = 0.0
var _bob_time: float = 0.0
var _row_sound_timer: float = 0.0
var _boat_model: Node3D = null
var _seat_base_y: float = 0.55

func _ready() -> void:
	add_to_group("boat")
	_yaw = rotation.y
	_load_model()
	_setup_seat()

func _load_model() -> void:
	# Quitar modelo previo si existe.
	var old := get_node_or_null("BoatModel")
	if old != null:
		old.queue_free()
	var path := "res://assets/FreshwaterAngler_LowPoly_v1.0/exports/glb/SM_Boat_FlatBottom.glb"
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	_boat_model = scene.instantiate()
	_boat_model.name = "BoatModel"
	add_child(_boat_model)
	# Ajuste básico de escala/orientación.
	_boat_model.scale = Vector3(1.0, 1.0, 1.0)

# Nodo Marker3D donde se sienta el jugador (dentro del bote).
func _setup_seat() -> void:
	var seat := get_node_or_null("Seat") as Marker3D
	if seat == null:
		seat = Marker3D.new()
		seat.name = "Seat"
		add_child(seat)
	_seat_base_y = seat_offset.y
	seat.position = seat_offset

func get_seat() -> Marker3D:
	return get_node_or_null("Seat") as Marker3D

func _physics_process(delta: float) -> void:
	# Mantener el bote flotando en el nivel del agua con balanceo suave.
	_bob_time += delta
	var bob := sin(_bob_time * 2.2) * 0.045
	var roll := sin(_bob_time * 1.5) * 0.03
	var pos := global_position
	pos.y = float(WorldGenerator.SEA_LEVEL) - 0.2
	global_position = pos
	var seat := get_seat()
	if seat != null:
		seat.position.y = _seat_base_y + bob
	if _boat_model != null and is_instance_valid(_boat_model):
		_boat_model.position.y = bob
		_boat_model.rotation.z = roll

	if not is_mounted or rider == null or not is_instance_valid(rider):
		if rider != null and not is_instance_valid(rider):
			_set_rider(null)
		return
	if not (rider.is_in_group("player") or rider.is_in_group("remote_player")):
		_set_rider(null)
		return
	# Solo controlar si es el jugador local.
	if bool(rider.get("is_local_player")) == false:
		return

	# Entrada de movimiento: W/S avanza/retrocede, A/D gira.
	var throttle := Input.get_axis("move_backward", "move_forward")
	var turn_dir := Input.get_axis("move_right", "move_left")
	_yaw += turn_dir * turn_speed * delta
	rotation.y = _yaw

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length() > 0.01:
		forward = forward.normalized()
	var target := global_position + forward * throttle * move_speed * delta
	# El bote solo se mueve sobre agua: si la siguiente posición toca tierra, se frena.
	if _is_water_at(target.x, target.z):
		target.y = float(WorldGenerator.SEA_LEVEL) - 0.2
		global_position = target
		_row_sound_timer -= delta
		if absf(throttle) > 0.1 and _row_sound_timer <= 0.0:
			_row_sound_timer = 0.55
			var ms := _mount_system()
			if ms != null:
				ms.play_sound("row")

# Comprueba si la columna de terreno está bajo el nivel del mar.
func _is_water_at(x: float, z: float) -> bool:
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen: WorldGenerator = cm.get_generator()
		if gen != null:
			return float(gen.get_height(int(floor(x)), int(floor(z)))) < sea_y - 0.5
	# Sin generador disponible, asumimos agua mientras el bote esté en el mar.
	return global_position.y <= sea_y + 0.5

func is_mountable() -> bool:
	return not is_mounted and rider == null and _is_water_at(global_position.x, global_position.z)

# Interfaz de montura usada por MountSystem.
func set_mounted(mounted: bool, rider_node: Node3D = null) -> void:
	_set_rider(rider_node if mounted else null)

func _set_rider(node: Node3D) -> void:
	rider = node
	is_mounted = rider != null

# Métodos heredados (compatibilidad con llamadas antiguas).
func try_mount(player: Node3D) -> bool:
	var ms := _mount_system()
	if ms == null or player == null:
		return false
	return ms.try_mount(player, self)

func dismount() -> void:
	var ms := _mount_system()
	if ms != null and rider != null and is_instance_valid(rider):
		ms.dismount(rider)
	else:
		_set_rider(null)

func get_mount_player() -> Node3D:
	return rider

func get_mount_id() -> int:
	return mount_id

func _mount_system() -> Node:
	return get_node_or_null("/root/MountSystem")

# Datos de guardado (posición + vínculo de jinete, sin montura en vivo).
func get_save_data() -> Dictionary:
	return {
		"pos_x": global_position.x,
		"pos_y": global_position.y,
		"pos_z": global_position.z,
		"rotation_y": rotation.y,
		"mount_link": int(rider.get("peer_id")) if rider != null and is_instance_valid(rider) else _saved_mount_link,
	}

func load_save_data(data: Dictionary) -> void:
	_saved_mount_link = int(data.get("mount_link", 0))
	global_position = Vector3(
		float(data.get("pos_x", global_position.x)),
		float(data.get("pos_y", global_position.y)),
		float(data.get("pos_z", global_position.z))
	)
	_yaw = float(data.get("rotation_y", rotation.y))
	rotation.y = _yaw
	_set_rider(null)
