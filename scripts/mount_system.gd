extends Node
# Gestor central de monturas (caballos domesticados y botes).
# Separa la lógica de validación, sincronización por RPC y montar/desmontar:
# el CharacterBody3D del jugador NO se reparenta (así no se rompe la replicación
# multiplayer ni las colisiones); se reparenta su modelo visual al nodo "Seat"
# y el cuerpo se sincroniza cada frame con la posición de dicho asiento.

signal mount_state_changed(mount: Node3D, rider: Node3D, mounted: bool)

# Distancia máxima para montar/desmontar (en metros, medida en horizontal).
const INTERACT_DISTANCE: float = 2.5

# El jugador recibe daño antes o después que la montura (por defecto, la montura).
@export var damage_mount_first: bool = true
# Daño leve al ser desmontado por muerte de la montura.
@export var dismount_fall_damage: float = 8.0
# Permitir disparar el arco montado (desactivado por defecto).
@export var allow_bow_while_mounted: bool = false

# Sonidos generados por código (sin depender de archivos de audio externos).
var _sound_cache: Dictionary = {}
var _sound_player: AudioStreamPlayer = null

func _ready() -> void:
	add_to_group("mount_system")
	_sound_player = AudioStreamPlayer.new()
	_sound_player.name = "MountSoundPlayer"
	_sound_player.volume_db = -8.0
	add_child(_sound_player)

# Devuelve el nodo Marker3D "Seat" de una montura, si existe.
func get_seat(mount: Node3D) -> Marker3D:
	if mount == null or not is_instance_valid(mount):
		return null
	return mount.get_node_or_null("Seat") as Marker3D

# Identificador estable de la montura para RPC (los animales/botes se generan
# localmente en cada cliente, por eso no se puede usar NodePath entre peers).
func get_mount_id(mount: Node3D) -> int:
	if mount == null or not is_instance_valid(mount):
		return 0
	var existing: int = int(mount.get("mount_id")) if "mount_id" in mount else 0
	if existing != 0:
		return existing
	var seed_text := ""
	if mount.is_in_group("boat"):
		seed_text = "boat:%d:%d" % [int(round(mount.global_position.x)), int(round(mount.global_position.z))]
	else:
		var aname := String(mount.get("pet_name")) if "pet_name" in mount else "animal"
		var atype := String(mount.get("animal_type")) if "animal_type" in mount else "desconocido"
		seed_text = "animal:%s:%s:%d:%d" % [atype, aname, int(round(mount.global_position.x)), int(round(mount.global_position.z))]
	# El bit alto distingue botes de animales para poder hacer emparejamiento
	# aproximado entre peers si el spawn procedural no coincide exactamente.
	var computed: int = (abs(hash(seed_text)) % 1000000000) + (1000000000 if mount.is_in_group("boat") else 0)
	if "mount_id" in mount:
		mount.set("mount_id", computed)
	return computed

func _find_mount_by_id(mount_id: int, hint_player: Node3D = null) -> Node3D:
	if mount_id == 0:
		return null
	var want_boat := mount_id >= 1000000000
	var seen: Array[int] = []
	var fallback: Node3D = null
	var fallback_dist: float = 10.0
	for group_name in ["pet", "animal", "boat"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			var mount := node as Node3D
			var id := get_mount_id(mount)
			if id in seen:
				continue
			seen.append(id)
			if id == mount_id:
				return mount
			# Emparejamiento por cercanía y tipo si el ID no coincide en este peer.
			if hint_player != null and mount.is_in_group("boat") == want_boat:
				if hint_player.get("mounted_on") == mount:
					return mount
				var d := Vector2(hint_player.global_position.x - mount.global_position.x, hint_player.global_position.z - mount.global_position.z).length()
				if d < fallback_dist and (not bool(mount.get("is_mounted"))):
					fallback_dist = d
					fallback = mount
	return fallback

func _find_player_by_peer(peer_id: int) -> Node3D:
	for group_name in ["player", "remote_player"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node is Node3D and is_instance_valid(node) and int(node.get("peer_id")) == peer_id:
				return node as Node3D
	var np := get_node_or_null("/root/Main/NetworkPlayers")
	if np != null:
		return np.get_node_or_null(str(peer_id)) as Node3D
	return null

# Indica si la entidad puede actuar como montura (sin importar la distancia).
func is_valid_mount(mount: Node3D) -> bool:
	if mount == null or not is_instance_valid(mount):
		return false
	if get_seat(mount) == null:
		return false
	if not mount.has_method("is_mountable"):
		return false
	return bool(mount.is_mountable())

# Validaciones completas antes de montar.
func can_mount(player: Node3D, mount: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if bool(player.get("is_dead")):
		return false
	if player.get("mounted_on") != null:
		return false
	if not is_valid_mount(mount):
		return false
	# No permitir que dos jugadores monten la misma entidad.
	var current_rider: Node3D = mount.get("rider") as Node3D
	if current_rider != null and is_instance_valid(current_rider):
		return false
	var dp := Vector2(player.global_position.x - mount.global_position.x, player.global_position.z - mount.global_position.z)
	if dp.length() > INTERACT_DISTANCE:
		return false
	if absf(player.global_position.y - mount.global_position.y) > 2.5:
		return false
	return true

# Busca la montura válida más cercana al jugador.
func find_nearby_mount(player: Node3D, max_dist: float = INTERACT_DISTANCE) -> Node3D:
	if player == null or not is_instance_valid(player):
		return null
	var best: Node3D = null
	var best_dist: float = max_dist
	var candidates: Array = []
	for group_name in ["pet", "animal", "boat"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			if not (node in candidates):
				candidates.append(node)
	for node in candidates:
		var mount := node as Node3D
		if not is_valid_mount(mount):
			continue
		var dp := Vector2(player.global_position.x - mount.global_position.x, player.global_position.z - mount.global_position.z)
		var d := dp.length()
		if d <= best_dist and absf(player.global_position.y - mount.global_position.y) <= 2.5:
			best_dist = d
			best = mount
	return best

# Texto del prompt contextual para el HUD.
func get_prompt(player: Node3D) -> String:
	if player == null or not is_instance_valid(player) or bool(player.get("is_dead")):
		return ""
	var mounted: Node3D = player.get("mounted_on") as Node3D
	if mounted != null and is_instance_valid(mounted):
		if mounted.is_in_group("boat"):
			return "E / Clic der: desmontar del bote"
		return "E / Clic der: desmontar | WASD: dirigir | Shift: galopar | Espacio: saltar"
	var mount := find_nearby_mount(player)
	if mount == null:
		return ""
	if mount.is_in_group("boat"):
		return "E / Clic der: montar bote"
	var label := String(mount.get("pet_name")) if "pet_name" in mount else "caballo"
	return "E / Clic der: montar a %s" % label

# Intenta montar la montura válida más cercana.
func try_mount_nearest(player: Node3D) -> bool:
	var mount := find_nearby_mount(player)
	if mount == null:
		return false
	return try_mount(player, mount, true)

# Solicita montar una entidad concreta (con validación y sincronización de red).
func try_mount(player: Node3D, mount: Node3D, notify_fail: bool = false) -> bool:
	if not can_mount(player, mount):
		if notify_fail:
			_explain_mount_failure(player, mount)
		return false
	_apply_mount_request(player, mount, true)
	return true

# Solicita desmontar (con sincronización de red).
func dismount(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var mount: Node3D = player.get("mounted_on") as Node3D
	if mount == null or not is_instance_valid(mount):
		return false
	_apply_mount_request(player, mount, false)
	return true

# Desmonta al jinete de una montura (por ejemplo, si la montura muere o se libera).
func force_dismount_rider(mount: Node3D) -> void:
	if mount == null or not is_instance_valid(mount):
		return
	var rider: Node3D = mount.get("rider") as Node3D
	if rider == null or not is_instance_valid(rider):
		return
	if rider.get("mounted_on") == mount:
		dismount(rider)
	else:
		mount.set("rider", null)
		mount.set("is_mounted", false)

func _explain_mount_failure(player: Node3D, mount: Node3D) -> void:
	if player == null or mount == null:
		return
	if mount.is_in_group("boat"):
		if bool(mount.get("is_mounted")):
			_show_message(player, "El bote ya tiene ocupante.")
		else:
			_show_message(player, "Acércate más al bote o colócalo en el agua.")
		return
	if not bool(mount.get("is_tamed")):
		_show_message(player, "Primero tendrás que domesticar a este animal.")
	elif is_instance_valid(mount.get("rider")):
		_show_message(player, "Ya hay alguien montado.")
	else:
		_show_message(player, "Acércate más a la montura.")

# Enruta el daño del jugador a la montura si está configurado así.
# Devuelve el daño que aún debe recibir el jugador.
func redirect_player_damage(player: Node3D, amount: float) -> float:
	if amount <= 0.0 or not damage_mount_first:
		return amount
	var mount: Node3D = player.get("mounted_on") as Node3D
	if mount == null or not is_instance_valid(mount):
		return amount
	if mount.has_method("take_damage"):
		mount.take_damage(amount)
	# Si la montura cayó (o fue liberada), el jugador baja y recibe daño leve.
	if float(mount.get("health")) <= 0.0 or not is_instance_valid(mount.get("rider")):
		dismount(player)
		return dismount_fall_damage
	return 0.0

# ---------- Red (ENet) ----------

func _apply_mount_request(player: Node3D, mount: Node3D, mounted: bool) -> void:
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_apply_mount(player, mount, mounted)
			apply_mount_state.rpc(get_mount_id(mount), int(player.get("peer_id")), mounted)
		else:
			request_mount_state.rpc_id(1, get_mount_id(mount), int(player.get("peer_id")), mounted)
	else:
		_apply_mount(player, mount, mounted)

@rpc("any_peer", "reliable")
func request_mount_state(mount_id: int, peer_id: int, mounted: bool) -> void:
	if not multiplayer.is_server():
		return
	# Solo el dueño de ese jugador puede pedir montar/desmontar.
	if int(multiplayer.get_remote_sender_id()) != peer_id:
		return
	var player := _find_player_by_peer(peer_id)
	var mount := _find_mount_by_id(mount_id, player)
	if player == null or mount == null:
		return
	if mounted:
		if not can_mount(player, mount):
			return
	else:
		if player.get("mounted_on") != mount:
			return
	_apply_mount(player, mount, mounted)
	apply_mount_state.rpc(mount_id, peer_id, mounted)

@rpc("authority", "call_remote", "reliable")
func apply_mount_state(mount_id: int, peer_id: int, mounted: bool) -> void:
	var player := _find_player_by_peer(peer_id)
	var mount := _find_mount_by_id(mount_id, player)
	if player == null or mount == null:
		return
	_apply_mount(player, mount, mounted)

# ---------- Aplicación local del estado ----------

func _apply_mount(player: Node3D, mount: Node3D, mounted: bool) -> void:
	if player == null or not is_instance_valid(player) or mount == null or not is_instance_valid(mount):
		return
	var seat := get_seat(mount)
	if seat == null:
		return
	var model: Node3D = player.get("_player_model") as Node3D
	var col: CollisionShape3D = player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cam: Camera3D = player.get_node_or_null("Camera3D") as Camera3D

	if mounted:
		if player.get("mounted_on") == mount:
			return
		if bool(mount.get("is_mounted")):
			return
		# Referencias cruzadas y estado de la montura.
		mount.set("rider", player)
		mount.set("is_mounted", true)
		if mount.has_method("set_mounted"):
			mount.set_mounted(true, player)
		player.set("mounted_on", mount)
		if mount.is_in_group("boat"):
			player.set("mounted_boat", mount)
		else:
			player.set("mounted_animal", mount)

		# Desactivar movimiento/colisión propios del jugador.
		player.velocity = Vector3.ZERO
		if col != null:
			col.disabled = true
		if player.has_method("cancel_bow_charge"):
			player.cancel_bow_charge()

		# Reparentar solo el modelo visual al nodo Seat (el CharacterBody3D
		# permanece en la escena raíz para no romper la replicación).
		if model != null:
			player.set("_mount_saved_model_parent", model.get_parent())
			player.set("_mount_saved_model_transform", model.transform)
			player.set("_mount_saved_model_visible", model.visible)
			model.reparent(seat, false)
			model.transform = Transform3D(Basis().rotated(Vector3.UP, PI), Vector3(0.0, 0.0, 0.0))
			model.rotation_degrees.x = -6.0
			if player.has_method("_play_player_anim"):
				player._play_player_anim(["Sit", "Sitting", "Seated", "Idle", "idle"])

		# Ocultar arma/caña en mano mientras se monta.
		var weapon: Node3D = player.get("_held_weapon_model") as Node3D
		if weapon != null:
			player.set("_mount_saved_held_weapon_visible", weapon.visible)
			weapon.visible = false
		var rod: Node3D = player.get("_held_rod_model") as Node3D
		if rod != null:
			player.set("_mount_saved_held_rod_visible", rod.visible)
			rod.visible = false

		# Cámara en tercera persona siguiendo a la montura, con giro libre de ratón.
		if cam != null:
			player.set("_mount_saved_third_person", bool(player.get("_third_person")))
			player.set("_mount_saved_camera_pos", cam.position)
			player.set("_mount_saved_camera_rot_x", cam.rotation.x)
			player.set("_third_person", true)
			player.set("_mount_camera_yaw", 0.0)
			cam.position = Vector3(0.0, 1.65, 3.4)
			cam.rotation.x = deg_to_rad(-10.0)
		player.global_position = seat.global_position
		player.rotation.y = _mount_yaw(mount)
		if player.is_local_player:
			# Sin sonido al montar (el jugador decide los sonidos de la montura).
			_show_message(player, "Montaste a %s (E / clic der para bajar)" % _mount_display_name(mount))
		mount_state_changed.emit(mount, player, true)
		return

	# --- Desmontar ---
	if player.get("mounted_on") != mount:
		return
	var safe_pos := _find_safe_dismount_position(player, mount)

	# Devolver el modelo visual al jugador y restaurar su pose.
	if model != null:
		var old_parent: Node = player.get("_mount_saved_model_parent") as Node
		if old_parent != null and is_instance_valid(old_parent):
			model.reparent(old_parent, false)
			var saved_transform: Variant = player.get("_mount_saved_model_transform")
			if saved_transform is Transform3D:
				model.transform = saved_transform
			if player.get("_mount_saved_model_visible") != null:
				model.visible = bool(player.get("_mount_saved_model_visible"))
		model.rotation_degrees.x = 0.0
		if player.has_method("_play_player_anim"):
			player._play_player_anim(["Idle", "idle"])

	# Restaurar arma/caña en mano.
	var weapon: Node3D = player.get("_held_weapon_model") as Node3D
	if weapon != null:
		weapon.visible = bool(player.get("_mount_saved_held_weapon_visible"))
	var rod: Node3D = player.get("_held_rod_model") as Node3D
	if rod != null:
		rod.visible = bool(player.get("_mount_saved_held_rod_visible"))

	# Limpiar referencias y restaurar colisión/cámara.
	mount.set("rider", null)
	mount.set("is_mounted", false)
	if mount.has_method("set_mounted"):
		mount.set_mounted(false, null)
	player.set("mounted_on", null)
	player.set("mounted_animal", null)
	player.set("mounted_boat", null)
	player.set("_mount_camera_yaw", 0.0)
	if col != null:
		col.disabled = false
	if cam != null:
		if player.get("_mount_saved_third_person") != null:
			player.set("_third_person", bool(player.get("_mount_saved_third_person")))
		var saved_cam_pos: Variant = player.get("_mount_saved_camera_pos")
		if saved_cam_pos is Vector3:
			cam.position = saved_cam_pos
		if player.get("_mount_saved_camera_rot_x") != null:
			cam.rotation.x = float(player.get("_mount_saved_camera_rot_x"))
	player.velocity = Vector3.ZERO
	player.global_position = safe_pos
	if player.is_local_player:
		play_sound("dismount")
		_show_message(player, "Te bajaste de %s" % _mount_display_name(mount))
	mount_state_changed.emit(mount, player, false)

func _mount_yaw(mount: Node3D) -> float:
	return mount.global_transform.basis.get_euler().y

func _mount_display_name(mount: Node3D) -> String:
	if mount.is_in_group("boat"):
		return "el bote"
	if "pet_name" in mount:
		return String(mount.get("pet_name"))
	return "la montura"

func _show_message(player: Node3D, text: String) -> void:
	if player != null and player.has_method("_show_message"):
		player._show_message(text)
	else:
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("show_message"):
			hud.show_message(text)

# Busca un punto libre junto a la montura usando raycast y comprobación de
# solapamiento, evitando dejar al jugador dentro de paredes, monturas o agua.
func _find_safe_dismount_position(player: Node3D, mount: Node3D) -> Vector3:
	var is_boat := mount.is_in_group("boat")
	var space := player.get_world_3d().direct_space_state
	var excludes: Array[RID] = [player.get_rid()]
	if mount is CollisionObject3D:
		excludes.append((mount as CollisionObject3D).get_rid())
	var yaw := _mount_yaw(mount)
	var offsets := [
		Vector3(1.7, 0.0, 0.0), Vector3(-1.7, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.7), Vector3(0.0, 0.0, -1.7),
		Vector3(1.5, 0.0, 1.5), Vector3(-1.5, 0.0, 1.5),
		Vector3(1.5, 0.0, -1.5), Vector3(-1.5, 0.0, -1.5),
		Vector3(2.4, 0.0, 0.0), Vector3(-2.4, 0.0, 0.0),
		Vector3(0.0, 0.0, 2.4), Vector3(0.0, 0.0, -2.4),
	]
	# Para botes, probar primero tierra firme y después el agua.
	var candidates: Array[Vector3] = []
	for off in offsets:
		var rotated: Vector3 = Basis().rotated(Vector3.UP, yaw) * (off as Vector3)
		candidates.append(mount.global_position + rotated)
	if is_boat and candidates.size() > 0:
		candidates.append(player.global_position)

	var probe := SphereShape3D.new()
	probe.radius = 0.42
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	var gen = _get_generator()

	for candidate in candidates:
		var ground_y := _raycast_ground_y(space, candidate, excludes)
		if ground_y < -1000.0:
			continue
		var feet_y: float = float(ground_y) + 0.12
		# Detectamos agua por el generador (si está listo) o por la altura del suelo.
		var in_water: bool = float(ground_y) < sea_y - 0.5
		if gen != null:
			var surface_y := int(gen.get_height(int(floor(candidate.x)), int(floor(candidate.z))))
			in_water = surface_y < sea_y - 0.5
		if is_boat and in_water:
			feet_y = maxf(feet_y, sea_y - 0.35)
		elif not is_boat and in_water:
			# Al desmontar un caballo evitamos dejarlo dentro del agua.
			continue
		var feet := Vector3(candidate.x, feet_y, candidate.z)
		if _is_space_free(space, probe, feet + Vector3(0.0, 0.9, 0.0), excludes):
			return feet

	# Último recurso: colocar sobre la montura (nunca dentro de geometría).
	return mount.global_position + Vector3(0.0, 2.6, 0.0)

func _get_generator():
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		return cm.get_generator()
	return null

func _raycast_ground_y(space: PhysicsDirectSpaceState3D, candidate: Vector3, excludes: Array[RID]) -> float:
	var from := Vector3(candidate.x, maxf(candidate.y + 4.0, float(WorldGenerator.SEA_LEVEL) + 4.0), candidate.z)
	var to := Vector3(candidate.x, -60.0, candidate.z)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = excludes
	query.collide_with_bodies = true
	var result := space.intersect_ray(query)
	if result.is_empty():
		return -9999.0
	return float(result.get("position", Vector3.ZERO).y)

func _is_space_free(space: PhysicsDirectSpaceState3D, shape: Shape3D, center: Vector3, excludes: Array[RID]) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.exclude = excludes
	query.collide_with_bodies = true
	return space.intersect_shape(query, 2).is_empty()

# ---------- Sonidos sintetizados (mount / dismount / galope / remo) ----------

func play_sound(kind: String) -> void:
	if not _sound_cache.has(kind):
		_sound_cache[kind] = _build_sound_stream(kind)
	if _sound_player == null:
		return
	_sound_player.stream = _sound_cache[kind]
	_sound_player.play()

func _build_sound_stream(kind: String) -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.18
	match kind:
		"hoof":
			duration = 0.09
		"gallop":
			duration = 0.26
		"row":
			duration = 0.24
	var count := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(count)
	for i in range(count):
		var t := float(i) / float(sample_rate)
		var amp := 0.0
		match kind:
			"mount":
				var f := 200.0 + 140.0 * (t / duration)
				amp = sin(TAU * f * t) * (1.0 - t / duration) * 0.45
			"dismount":
				var f := 280.0 - 110.0 * (t / duration)
				amp = sin(TAU * f * t) * (1.0 - t / duration) * 0.45
			"hoof", "gallop":
				# Golpes secos de cascos (3 pulsos para galope).
				var pulse := 0.0
				if kind == "gallop":
					var beat := fmod(t, 0.085)
					pulse = exp(-beat * 32.0)
				else:
					pulse = exp(-t * 45.0)
				var noise := sin(float(i) * 12.9898) * 43758.5453
				noise = noise - floor(noise)
				amp = (sin(TAU * 115.0 * t) * 0.6 + (noise * 2.0 - 1.0) * 0.4) * pulse * 0.45
			"row":
				var noise := sin(float(i) * 78.233) * 19341.123
				noise = noise - floor(noise)
				var env := sin(PI * clampf(t / duration, 0.0, 1.0))
				amp = ((noise * 2.0 - 1.0) * 0.7 + sin(TAU * 260.0 * t) * 0.3) * env * 0.35
		var sample := int(clampf((amp * 0.8 + 0.5) * 255.0, 0.0, 255.0))
		data[i] = sample
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream
