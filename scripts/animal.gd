extends CharacterBody3D
# Animal domesticable/mascota.
# Tipos: lobo, cerdo, oveja, gallina, caballo.
# IA salvaje: deambular y huir si recibe daño.
# IA mascota: seguir al jugador y dar utilidad según tipo.

@export var animal_type: String = "oveja" # lobo, cerdo, oveja, gallina, caballo
@export var max_health: float = 30.0
@export var move_speed: float = 2.2
@export var follow_distance: float = 3.5
@export var tame_food: String = "trigo"
# Ajuste manual del nodo Seat (Marker3D) respecto a la posición base por tipo.
@export var seat_offset: Vector3 = Vector3.ZERO
# Velocidades y giro del caballo cuando lo monta el jugador.
@export var mount_walk_speed: float = 7.0
@export var mount_gallop_speed: float = 12.5
@export var mount_turn_speed: float = 2.0
@export var mount_jump_velocity: float = 6.5

var health: float = 30.0
var is_tamed: bool = false
var pet_name: String = ""
var is_waiting: bool = false
var trust: float = 0.0
var trust_max: float = 100.0

# Estado de montura (interfaz compartida con boat.gd).
var is_mounted: bool = false
var rider: Node3D = null
var mount_id: int = 0
var _saved_mount_link: int = 0 # peer_id del jinete guardado (vínculo, no montura en vivo)

# Contador para dar nombres únicos.
static var _name_counter: int = 0

# Modelos FBX (Quaternius) por tipo de animal.
const MODELS := {
	"lobo": "res://assets/Farm Animals Animated  by Quaternius/FBX/Wolf.fbx",
	"cerdo": "res://assets/Farm Animals Animated  by Quaternius/FBX/Pig.fbx",
	"oveja": "res://assets/Farm Animals Animated  by Quaternius/FBX/Sheep.fbx",
	"gallina": "res://assets/Farm Animals Animated  by Quaternius/FBX/Chicken_001.fbx",
	"caballo": "res://assets/Farm Animals Animated  by Quaternius/FBX/Horse.fbx",
	"vaca": "res://assets/Farm Animals Animated  by Quaternius/FBX/Cow.fbx",
	"llama": "res://assets/Farm Animals Animated  by Quaternius/FBX/Llama.fbx",
	"zebra": "res://assets/Farm Animals Animated  by Quaternius/FBX/Zebra.fbx",
	# Acuáticos
	"tiburon": "res://assets/Fish Pack Animated by Quaternius/FBX/Shark.fbx",
	"delfin": "res://assets/Fish Pack Animated by Quaternius/FBX/Dolphin.fbx",
	"pez": "res://assets/Fish Pack Animated by Quaternius/FBX/Fish1.fbx",
	"pez2": "res://assets/Fish Pack Animated by Quaternius/FBX/Fish2.fbx",
	"pez3": "res://assets/Fish Pack Animated by Quaternius/FBX/Fish3.fbx",
	"mantaraya": "res://assets/Fish Pack Animated by Quaternius/FBX/Manta ray.fbx",
	"ballena": "res://assets/Fish Pack Animated by Quaternius/FBX/Whale.fbx",
}

const AQUATIC_TYPES := ["tiburon", "delfin", "pez", "pez2", "pez3", "mantaraya", "ballena"]

# Estado de IA.
var _wander_timer: float = 0.0
var _wander_dir: Vector3 = Vector3.ZERO
var _flee_timer: float = 0.0
var _flee_dir: Vector3 = Vector3.ZERO
var _attack_timer: float = 0.0
var _resource_timer: float = 0.0
var _mounted: bool = false
var _mount_input_dir: Vector3 = Vector3.ZERO
var _galloping: bool = false

# Temperamento / comportamiento especial.
var is_aggressive: bool = false # Lobo: aleatorio (agresivo o dócil)
var _did_attack_player: bool = false # Lobo agresivo: ataca una vez y huye
var _kick_cooldown: float = 0.0
var _assist_target: Node3D = null
var _assist_timer: float = 0.0 # Caballo: enfriamiento de patada

# Ahogamiento en agua (mobs terrestres).
var _water_time: float = 0.0

# Gravedad.
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	add_to_group("animal")
	health = max_health
	_apply_type_defaults()
	# Nombre por defecto único.
	if pet_name == "":
		_name_counter += 1
		pet_name = "%s #%d" % [_default_name(), _name_counter]
	# Lobo: temperamento aleatorio (agresivo o dócil).
	if animal_type == "lobo":
		is_aggressive = randf() < 0.5
		if is_aggressive:
			pet_name = "Lobo agresivo #%d" % _name_counter
		else:
			pet_name = "Lobo dócil #%d" % _name_counter
	_load_model()
	_update_visual()
	_setup_collision()
	_setup_seat()
	_setup_type_icon()
	_update_name_label()

func _physics_process(delta: float) -> void:
	if _attack_timer > 0.0:
		_attack_timer -= delta

	# Animales acuáticos: nadan en el agua (sin gravedad normal).
	if _is_aquatic():
		_process_aquatic(delta)
		move_and_slide()
		_update_animation()
		return

	# Gravedad.
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = maxf(velocity.y, -0.1)

	# Ahogamiento para animales terrestres en agua.
	_process_land_water_damage(delta)

	# Mascota noqueada: no se mueve.
	if is_tamed and health <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		move_and_slide()
		_update_animation()
		return

	if is_mounted:
		_process_mounted(delta)
	elif is_tamed:
		_process_tamed(delta)
	else:
		_process_wild(delta)

	move_and_slide()
	_update_animation()

# Configura valores por tipo.
func _apply_type_defaults() -> void:
	match animal_type:
		"lobo":
			max_health = 40.0
			move_speed = 3.2
			tame_food = "hueso"
		"cerdo":
			max_health = 25.0
			move_speed = 2.0
			tame_food = "trigo"
		"oveja":
			max_health = 25.0
			move_speed = 1.8
			tame_food = "trigo"
		"gallina":
			max_health = 15.0
			move_speed = 2.0
			tame_food = "trigo"
		"caballo":
			max_health = 60.0
			move_speed = 3.5
			tame_food = "zanahoria"
		"tiburon":
			max_health = 50.0
			move_speed = 4.2
			tame_food = ""
		"delfin":
			max_health = 40.0
			move_speed = 4.8
			tame_food = ""
		"mantaraya":
			max_health = 35.0
			move_speed = 3.2
			tame_food = ""
		"ballena":
			max_health = 120.0
			move_speed = 3.0
			tame_food = ""
		"pez", "pez2", "pez3":
			max_health = 10.0
			move_speed = 3.0
			tame_food = ""
		_:
			max_health = 25.0
			move_speed = 2.0
			tame_food = "trigo"
	health = minf(health, max_health)

# Nombre por defecto según tipo.
func _is_aquatic() -> bool:
	return animal_type in AQUATIC_TYPES

func _is_in_water() -> bool:
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	if global_position.y >= sea_y - 0.2:
		return false
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen: WorldGenerator = cm.get_generator()
		if gen != null:
			var surface_y := float(gen.get_height(int(floor(global_position.x)), int(floor(global_position.z))))
			# Agua solo si la columna es marina (superficie bajo nivel del mar).
			if surface_y >= sea_y - 0.5:
				return false
	return true

func _process_land_water_damage(delta: float) -> void:
	if _is_aquatic():
		_water_time = 0.0
		return
	if _is_in_water():
		_water_time += delta
		if _water_time >= 5.0:
			take_damage(delta * 3.0, null)
	else:
		_water_time = 0.0

func _default_name() -> String:
	match animal_type:
		"lobo": return "Lobo"
		"cerdo": return "Cerdo"
		"oveja": return "Oveja"
		"gallina": return "Gallina"
		"caballo": return "Caballo"
		"tiburon": return "Tiburón"
		"delfin": return "Delfín"
		"pez": return "Pez"
		"pez2": return "Pez"
		"pez3": return "Pez"
		"mantaraya": return "Mantarraya"
		"ballena": return "Ballena"
		_: return "Animal"

# IA acuática simple: nadar dentro del agua.
func _process_aquatic(delta: float) -> void:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	var gen: WorldGenerator = null
	if cm != null and cm.has_method("get_generator"):
		gen = cm.get_generator()

	# Si está en tierra (fuera del agua), no se mueve y pierde vida lentamente.
	if _is_on_land_aquatic(gen):
		velocity = Vector3.ZERO
		# Daño por estar fuera del agua.
		take_damage(delta * 2.0, null)
		return

	var player := _get_player()

	# Tiburón agresivo: sigue al jugador solo si ambos están en agua.
	if animal_type == "tiburon":
		if player != null and _is_player_in_water(gen, player):
			var to_player: Vector3 = (player as Node3D).global_position - global_position
			var dist := to_player.length()
			if dist < 18.0:
				var dir := to_player.normalized()
				var speed := move_speed
				velocity = dir * speed
				_clamp_aquatic_to_water(gen, speed)
				_face_swim_direction(velocity)
				# Morder si está cerca.
				if dist < 2.2 and _attack_timer <= 0.0:
					_attack_timer = 1.2
					if player.has_method("take_damage"):
						player.take_damage(10.0)
					var hud := get_tree().get_first_node_in_group("hud")
					if hud != null and hud.has_method("show_message"):
						hud.show_message("¡Un tiburón te atacó!", 1.2)
				return
		# Si no hay jugador en agua, nada normal.
		_do_aquatic_wander(delta, gen)
		return

	# Mantarraya y peces: huyen del jugador.
	var is_fish := animal_type == "pez" or animal_type == "pez2" or animal_type == "pez3"
	var is_manta := animal_type == "mantaraya"

	# Peces: atraídos por cebo activo en el agua.
	if is_fish:
		var fishing := get_tree().get_first_node_in_group("fishing_system")
		if fishing != null and fishing.has_method("is_baited_active") and fishing.is_baited_active():
			var bobber_pos: Vector3 = fishing.get_bobber_position()
			if bobber_pos != Vector3.INF:
				var to_bait := bobber_pos - global_position
				var bait_dist := to_bait.length()
				if bait_dist < 20.0 and bait_dist > 0.5:
					var speed := move_speed * 0.9
					velocity = to_bait.normalized() * speed
					_clamp_aquatic_to_water(gen, speed)
					_face_swim_direction(velocity)
					return

	if (is_fish or is_manta) and player != null and _is_player_in_water(gen, player):
		var to_player2: Vector3 = (player as Node3D).global_position - global_position
		var dist2 := to_player2.length()
		var flee_range := 7.0 if is_manta else 5.0
		if dist2 < flee_range:
			_flee_dir = (-to_player2).normalized()
			_flee_timer = 2.5 if is_manta else 1.5

	if _flee_timer > 0.0:
		_flee_timer -= delta
		var flee_speed := move_speed * (1.15 if is_manta else 1.3)
		velocity = _flee_dir.normalized() * flee_speed
		_clamp_aquatic_to_water(gen, flee_speed)
		_face_swim_direction(velocity)
		return

	# Ballena u otros acuáticos: deambular.
	_do_aquatic_wander(delta, gen)

func _do_aquatic_wander(delta: float, gen: WorldGenerator) -> void:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(1.5, 3.5)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 0.2), randf_range(-1.0, 1.0))
		if dir.length() < 0.1:
			dir = Vector3.FORWARD
		_wander_dir = dir.normalized()

	var speed := move_speed * 0.8
	velocity.x = _wander_dir.x * speed
	velocity.z = _wander_dir.z * speed
	velocity.y = _wander_dir.y * speed

	_clamp_aquatic_to_water(gen, speed)
	_face_swim_direction(velocity)

func _is_on_land_aquatic(gen: WorldGenerator) -> bool:
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	var pos := global_position
	# Si está claramente fuera del volumen de agua, considerarlo en tierra.
	if pos.y > sea_y + 0.2:
		return true
	if gen != null:
		var surface_y := float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
		# Si el terreno en esta columna está sobre el nivel del mar, es tierra/costa.
		if surface_y >= sea_y - 0.5:
			return true
	return false

func _is_player_in_water(gen: WorldGenerator, player: Node) -> bool:
	if player == null or not (player is Node3D):
		return false
	var p := (player as Node3D).global_position
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	if p.y > sea_y + 1.0:
		return false
	if gen != null:
		var surface_y := float(gen.get_height(int(floor(p.x)), int(floor(p.z))))
		if surface_y >= sea_y - 0.5:
			return false
	return p.y <= sea_y + 0.8

func _clamp_aquatic_to_water(gen: WorldGenerator, speed: float) -> void:
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	var min_y := sea_y - 6.0
	var max_y := sea_y - 0.8
	var pos := global_position
	if pos.y > max_y:
		velocity.y = -absf(speed * 0.5)
	elif pos.y < min_y:
		velocity.y = absf(speed * 0.5)
	if gen != null:
		var surface_y := float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
		if pos.y < surface_y + 1.0:
			velocity.y = absf(speed * 0.6)

func _face_swim_direction(vel: Vector3) -> void:
	var flat := Vector3(vel.x, 0, vel.z)
	if flat.length() > 0.1:
		var look_target := global_position + flat.normalized()
		look_target.y = global_position.y
		look_at(look_target, Vector3.UP)
		rotate_y(PI)

# IA salvaje: deambular o huir.
func _process_wild(delta: float) -> void:
	if _kick_cooldown > 0.0:
		_kick_cooldown -= delta

	var player := _get_player()
	if player != null:
		var to_player: Vector3 = player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()

		# Lobo agresivo: ataca una vez y luego huye.
		if animal_type == "lobo" and is_aggressive and not is_tamed:
			if not _did_attack_player and dist < 4.0:
				_did_attack_player = true
				_attack_timer = 0.8
				var model := get_node_or_null("AnimalModel")
				if model != null:
					_play_model_anim(model, ["Attack", "Bite", "attack", "bite"])
				if player.has_method("take_damage"):
					player.take_damage(10.0)
				var hud := get_tree().get_first_node_in_group("hud")
				if hud != null and hud.has_method("show_message"):
					hud.show_message("¡Un lobo agresivo te mordió y huyó!", 2.0)
				_flee_dir = -to_player.normalized() if dist > 0.1 else Vector3.BACK
				_flee_timer = 4.0
			elif _did_attack_player and dist < 8.0:
				# Sigue huyendo si el jugador se acerca.
				_flee_dir = -to_player.normalized() if dist > 0.1 else _flee_dir
				_flee_timer = maxf(_flee_timer, 1.5)

		# Caballo dócil: si te acercas sin zanahoria, da una patada.
		if animal_type == "caballo" and not is_tamed and dist < 2.2 and _kick_cooldown <= 0.0:
			var holding_food := false
			if "hotbar_slots" in player and "selected_slot" in player:
				var sel := String(player.hotbar_slots[player.selected_slot])
				holding_food = sel == tame_food and player.has_method("get_item_count") and player.get_item_count(sel) > 0
			if not holding_food:
				_kick_cooldown = 3.0
				_attack_timer = 0.8
				var model := get_node_or_null("AnimalModel")
				if model != null:
					_play_model_anim(model, ["Attack", "Kick", "attack", "kick"])
				if player.has_method("take_damage"):
					# Deja al jugador a poca vida (mínimo 5 HP).
					var current_hp := float(player.get("health")) if "health" in player else 100.0
					var dmg : float = maxf(0.0, current_hp - 5.0)
					if dmg < 10.0:
						dmg = 10.0
					player.take_damage(dmg)
				var hud2 := get_tree().get_first_node_in_group("hud")
				if hud2 != null and hud2.has_method("show_message"):
					hud2.show_message("¡El caballo te dio una patada! Acércate con zanahoria.", 2.5)
				_flee_dir = -to_player.normalized() if dist > 0.1 else Vector3.BACK
				_flee_timer = 1.0

	if _flee_timer > 0.0:
		_flee_timer -= delta
		velocity.x = _flee_dir.x * move_speed * 1.6
		velocity.z = _flee_dir.z * move_speed * 1.6
		_face_direction(_flee_dir)
		return

	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(1.5, 3.5)
		# A veces se queda quieto, a veces camina.
		if randf() < 0.35:
			_wander_dir = Vector3.ZERO
		else:
			var angle := randf() * TAU
			_wander_dir = Vector3(cos(angle), 0, sin(angle)).normalized()

	velocity.x = _wander_dir.x * move_speed * 0.5
	velocity.z = _wander_dir.z * move_speed * 0.5
	if _wander_dir != Vector3.ZERO:
		_face_direction(_wander_dir)

# IA domesticada: seguir al jugador y utilidad.
func _process_tamed(delta: float) -> void:
	var player := _get_player()
	if player == null:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		return

	# Lobo: atacar enemigos cercanos o al que atacó el jugador.
	if animal_type == "lobo":
		if _assist_timer > 0.0:
			_assist_timer -= delta
			if _assist_timer <= 0.0:
				_assist_target = null
		var enemy: Node3D = null
		# Prioridad: objetivo que el jugador atacó.
		if _assist_target != null and is_instance_valid(_assist_target):
			if global_position.distance_to(_assist_target.global_position) <= 20.0:
				enemy = _assist_target
			else:
				_assist_target = null
		# Si no hay objetivo asistido, buscar enemigo cercano.
		if enemy == null:
			enemy = _find_nearby_enemy(10.0)
		if enemy != null:
			_chase_and_attack_enemy(enemy, delta)
			return

	# Orden de quedarse quieto.
	if is_waiting:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		return

	# Seguir al jugador.
	var to_player: Vector3 = player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	if dist > follow_distance:
		var dir := to_player.normalized()
		var speed_mult := 1.2
		# Si el jugador está muy lejos, correr más.
		if dist > 10.0:
			speed_mult = 1.8
		velocity.x = dir.x * move_speed * speed_mult
		velocity.z = dir.z * move_speed * speed_mult
		_face_direction(dir)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
	# Producción periódica de recursos (oveja/gallina).
	_process_resource_production(delta)

# Control del caballo mientras el jugador va montado.
# El movimiento se calcula siempre en el espacio del caballo (adelante/giro propios),
# nunca desde la dirección de la cámara, para evitar derivas o "caballos desbocados".
func _process_mounted(delta: float) -> void:
	var ms := _mount_system()
	if rider == null or not is_instance_valid(rider):
		if ms != null:
			ms.force_dismount_rider(self)
		else:
			set_mounted(false, null)
		return
	if rider.get("mounted_on") != self:
		set_mounted(false, null)
		return
	# Los jugadores remotos no leen entrada local: solo mantienen la pose.
	if not bool(rider.get("is_local_player")):
		velocity.x = move_toward(velocity.x, 0.0, mount_walk_speed)
		velocity.z = move_toward(velocity.z, 0.0, mount_walk_speed)
		return

	var throttle := Input.get_axis("move_backward", "move_forward")
	var steer := Input.get_axis("move_right", "move_left")
	var rider_stamina := float(rider.get("stamina")) if "stamina" in rider else 0.0
	_galloping = Input.is_action_pressed("run") and throttle > 0.1 and rider_stamina > 0.5
	var target_speed := mount_gallop_speed if _galloping else mount_walk_speed

	# Giro con A/D (más suave si el caballo está parado).
	if absf(steer) > 0.05:
		var turn_mult := 1.0 if absf(throttle) > 0.05 else 0.65
		rotate_y(steer * mount_turn_speed * turn_mult * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length() > 0.01:
		forward = forward.normalized()
	var target := forward * (throttle * target_speed)
	var accel := 22.0 if absf(throttle) > 0.05 else 14.0
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)

	# Salto del caballo con Espacio.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = mount_jump_velocity

# Devuelve el gestor de monturas (autoload).
func _mount_system() -> Node:
	return get_node_or_null("/root/MountSystem")

# Lobo mascota: persigue y ataca enemigos.
func _chase_and_attack_enemy(enemy: Node3D, _delta: float) -> void:
	var to_enemy: Vector3 = enemy.global_position - global_position
	to_enemy.y = 0.0
	var dist := to_enemy.length()
	if dist > 1.6:
		var dir := to_enemy.normalized()
		velocity.x = dir.x * move_speed * 1.4
		velocity.z = dir.z * move_speed * 1.4
		_face_direction(dir)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		_try_attack_enemy(enemy)

# Ataque del lobo a enemigo.
func command_attack_target(target: Node3D) -> void:
	# Lobo domesticado: ayudar al jugador atacando al objetivo.
	if not is_tamed or animal_type != "lobo":
		return
	if target == null or not is_instance_valid(target):
		return
	_assist_target = target
	_assist_timer = 8.0

func toggle_wait_command() -> String:
	if not is_tamed:
		return ""
	is_waiting = not is_waiting
	_update_name_label()
	if is_waiting:
		return "%s se queda quieto." % pet_name
	return "%s te sigue." % pet_name

func release_pet() -> String:
	if not is_tamed:
		return ""
	is_tamed = false
	is_waiting = false
	_assist_target = null
	_assist_timer = 0.0
	var ms := _mount_system()
	if ms != null:
		ms.force_dismount_rider(self)
	else:
		set_mounted(false, null)
	_mounted = false
	remove_from_group("pet")
	# Restaurar nombre simple.
	if pet_name.ends_with(" (Mascota)"):
		pet_name = pet_name.replace(" (Mascota)", "")
	_update_name_label()
	_update_visual()
	return "%s ahora es salvaje." % pet_name

func _try_attack_enemy(enemy: Node) -> void:
	if _attack_timer > 0.0:
		return
	_attack_timer = 1.0
	if enemy != null and enemy.has_method("take_damage"):
		enemy.take_damage(12.0, self)

# Producción de recursos para mascotas útiles.
func _process_resource_production(delta: float) -> void:
	if animal_type != "oveja" and animal_type != "gallina":
		return
	_resource_timer -= delta
	if _resource_timer > 0.0:
		return
	# Intervalos de producción.
	_resource_timer = 35.0 if animal_type == "oveja" else 25.0

	var player := _get_player()
	if player == null or not player.has_method("add_item"):
		return
	if animal_type == "oveja":
		player.add_item("fibra", 1)
		if player.has_method("_show_message"):
			player._show_message("%s produjo fibra (útil para crafteo)" % pet_name)
	else:
		player.add_item("bayas", 1) # Representa huevo/comida simple.
		if player.has_method("_show_message"):
			player._show_message("%s puso un huevo (comida)" % pet_name)

# Busca enemigo cercano.
func _find_nearby_enemy(radius: float) -> Node3D:
	var enemies := get_tree().get_nodes_in_group("enemy")
	var best: Node3D = null
	var best_dist := radius
	for e in enemies:
		if e == null or not is_instance_valid(e):
			continue
		if not (e is Node3D):
			continue
		var d := global_position.distance_to(e.global_position)
		if d < best_dist:
			best_dist = d
			best = e
	return best

# Mira hacia una dirección.
func _face_direction(dir: Vector3) -> void:
	var target := global_position + dir
	if target.distance_to(global_position) > 0.01:
		look_at(Vector3(target.x, global_position.y, target.z), Vector3.UP)

# Recibe daño.
func take_damage(amount: float, attacker: Node = null) -> void:
	health -= amount
	_flash_damage()
	# Efecto visual de impacto.
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_damage"):
		vfx.spawn_damage(global_position + Vector3(0, 0.6, 0), Color(0.9, 0.25, 0.2, 1.0))
	if not is_tamed:
		# Comportamiento al recibir daño.
		if _is_aquatic():
			_handle_aquatic_hit(attacker)
		else:
			# Huir del atacante.
			if attacker != null and attacker is Node3D:
				_flee_dir = (global_position - attacker.global_position)
				_flee_dir.y = 0.0
				_flee_dir = _flee_dir.normalized()
			else:
				var angle := randf() * TAU
				_flee_dir = Vector3(cos(angle), 0, sin(angle))
			_flee_timer = 3.0
	else:
		# Mascota herida: mensaje.
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("show_message"):
			hud.show_message("%s recibió daño (%.0f HP)" % [pet_name, maxf(health, 0.0)])

	_update_name_label()
	if health <= 0.0:
		_die()

func _flash_damage() -> void:
	var model := get_node_or_null("AnimalModel")
	var target: Node = model if model != null else self
	var meshes: Array = []
	_collect_meshes(target, meshes)
	for m in meshes:
		var mi := m as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.2, 0.2, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.1, 0.1)
		mat.emission_energy_multiplier = 0.6
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.6
		mi.material_overlay = mat
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func():
		for m in meshes:
			if is_instance_valid(m):
				(m as MeshInstance3D).material_overlay = null
	)

func _collect_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)

func _handle_aquatic_hit(attacker: Node) -> void:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	var gen: WorldGenerator = null
	if cm != null and cm.has_method("get_generator"):
		gen = cm.get_generator()
	var in_water := not _is_on_land_aquatic(gen)

	# Tiburón: sigue agresivo (no huye).
	if animal_type == "tiburon":
		return

	# Ballena y mantarraya: hacen daño si las golpeas (solo en agua) y luego huyen.
	if (animal_type == "ballena" or animal_type == "mantaraya") and in_water:
		if attacker != null and attacker.has_method("take_damage") and attacker.is_in_group("player"):
			if _is_player_in_water(gen, attacker):
				var dmg := 12.0 if animal_type == "ballena" else 8.0
				attacker.take_damage(dmg)
				var hud := get_tree().get_first_node_in_group("hud")
				if hud != null and hud.has_method("show_message"):
					if animal_type == "ballena":
						hud.show_message("¡La ballena te golpeó y escapó!", 1.2)
					else:
						hud.show_message("¡La mantarraya te hizo daño!", 1.2)

	# Mantarraya, peces y ballena: huyen.
	if attacker != null and attacker is Node3D:
		_flee_dir = (global_position - (attacker as Node3D).global_position).normalized()
	else:
		var angle := randf() * TAU
		_flee_dir = Vector3(cos(angle), 0, sin(angle))
	_flee_timer = 4.5 if animal_type == "ballena" else 4.0

# Muerte / estado inconsciente.
func _die() -> void:
	if is_tamed:
		# Mascota no desaparece: queda "noqueada" para revivir.
		health = 0.0
		velocity = Vector3.ZERO
		var ms := _mount_system()
		if ms != null:
			ms.force_dismount_rider(self)
		set_physics_process(true)
		# La dejamos visible pero inactiva.
		visible = true
		_show_dead_state()
		_update_name_label()
	else:
		# Efecto de muerte antes de desaparecer.
		var vfx := get_node_or_null("/root/VFX")
		if vfx != null and vfx.has_method("spawn_death"):
			vfx.spawn_death(global_position + Vector3(0, 0.5, 0), Color(0.9, 0.85, 0.75, 0.9))
		queue_free()

# Marca estado de mascota noqueada.
func _show_dead_state() -> void:
	# Se queda quieta; la lógica de revive se maneja en UI.
	pass

# Revive la mascota.
func revive(amount: float = 20.0) -> void:
	if not is_tamed:
		return
	health = clampf(amount, 1.0, max_health)
	visible = true
	_update_name_label()

# Alimentar mascota para curar.
func feed(item_id: String) -> bool:
	if not is_tamed:
		return false
	if item_id != tame_food and not (item_id == "carne_cocida" and animal_type == "lobo"):
		return false
	health = minf(health + 20.0, max_health)
	_update_name_label()
	return true

# Añade progreso de domesticación. Devuelve true si se completó.
func add_trust(amount: float) -> bool:
	if is_tamed:
		return false
	trust = minf(trust + amount, trust_max)
	if trust >= trust_max:
		_tame()
		return true
	return false

# Convierte el animal en mascota.
func _tame() -> void:
	is_tamed = true
	trust = trust_max
	add_to_group("pet")
	# Al domesticar, le damos un nombre de mascota más claro si no fue personalizado.
	if not pet_name.ends_with("(Mascota)"):
		pet_name = "%s (Mascota)" % pet_name
	_update_visual()
	_update_name_label()
	_resource_timer = 20.0
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message("¡Domesticaste a %s!" % pet_name, 3.0)

# Devuelve el jugador.
func _get_player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D

# Indica si el animal puede ser montado: solo caballos domesticados, conscientes
# y sin otro jinete (la domesticación la gestiona taming_system.gd).
func is_mountable() -> bool:
	return animal_type == "caballo" and is_tamed and health > 0.0 and not is_mounted

# Crea/posiciona el nodo Marker3D "Seat" encima del lomo del caballo.
func _setup_seat() -> void:
	var seat := get_node_or_null("Seat") as Marker3D
	if seat == null:
		seat = Marker3D.new()
		seat.name = "Seat"
		add_child(seat)
	var base_y := 1.75 if animal_type == "caballo" else 1.0
	seat.position = Vector3(0.0, base_y, -0.05) + seat_offset

# Montar/desmontar (interfaz usada por MountSystem).
func set_mounted(mounted: bool, rider_node: Node3D = null) -> void:
	_mounted = mounted
	is_mounted = mounted
	rider = rider_node if mounted else null
	_mount_input_dir = Vector3.ZERO
	_galloping = false
	if not mounted:
		velocity.x = 0.0
		velocity.z = 0.0

func set_mount_input(dir: Vector3) -> void:
	_mount_input_dir = dir

# Carga el modelo FBX del animal si existe.
func _load_model() -> void:
	# Quitar modelo previo si existe.
	var old := get_node_or_null("AnimalModel")
	if old != null:
		old.queue_free()

	var path: String = MODELS.get(animal_type, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "AnimalModel"
	add_child(model)

	# Ocultar el mesh placeholder.
	var placeholder := get_node_or_null("MeshInstance3D")
	if placeholder is MeshInstance3D:
		placeholder.visible = false

	# Ajustes de escala/rotación básicos por tipo (Quaternius FBX).
	var s := 0.5
	var rot_y := 180.0
	match animal_type:
		"lobo":
			s = 0.55
		"cerdo":
			s = 0.95
		"oveja":
			s = 0.32
		"gallina":
			s = 1.5
		"caballo":
			s = 0.32
		"tiburon":
			s = 0.6
			rot_y = 0.0
		"delfin":
			s = 0.55
			rot_y = 0.0
		"mantaraya":
			s = 0.7
			rot_y = 0.0
		"ballena":
			s = 0.9
			rot_y = 0.0
		"pez", "pez2", "pez3":
			s = 0.35
			rot_y = 0.0
	model.scale = Vector3(s, s, s)
	# Corrige modelos que vienen mirando hacia atrás.
	model.rotation_degrees.y = rot_y

	# Ajustar altura de etiqueta/icono para que no lo tape el modelo.
	_update_label_height()

	# Fallback de color si la textura importada falta (pack Quaternius Farm Animals).
	_apply_fallback_material_if_needed(model)

	# Reproducir animación idle si existe.
	_play_model_anim(model, ["Idle", "Walk"])

# Reproduce una animación si el modelo tiene AnimationPlayer.
func _apply_fallback_material_if_needed(model: Node) -> void:
	# Algunos FBX importados referencian Texture_1.png que puede no existir.
	# Aplicamos un material sólido solo para modelos afectados.
	if animal_type != "lobo" and animal_type != "gallina":
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _fallback_color_for_type(animal_type)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_apply_material_recursive(model, mat)

func _fallback_color_for_type(t: String) -> Color:
	match t:
		"lobo":
			return Color(0.55, 0.56, 0.60)
		"gallina":
			return Color(0.95, 0.92, 0.85)
		"cerdo":
			return Color(0.95, 0.70, 0.72)
		"oveja":
			return Color(0.92, 0.92, 0.90)
		"caballo":
			return Color(0.45, 0.30, 0.20)
		_:
			return Color(0.8, 0.8, 0.8)

func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
	for child in node.get_children():
		_apply_material_recursive(child, mat)

func _play_model_anim(model: Node, anim_names) -> void:
	var anim_player := _find_animation_player(model)
	if anim_player == null:
		return
	var names: Array = anim_names if anim_names is Array else [anim_names]
	for anim_name in names:
		var resolved := _resolve_anim_name(anim_player, String(anim_name))
		if resolved != "":
			# Si ya es la misma animación pero dejó de reproducirse, volver a darle play.
			if anim_player.current_animation != resolved or not anim_player.is_playing():
				anim_player.play(resolved)
				# Asegurar loop para animaciones de movimiento/idle.
				var anim := anim_player.get_animation(resolved)
				if anim != null:
					var n := String(anim_name).to_lower()
					if n.contains("idle") or n.contains("walk") or n.contains("run") or n.contains("gallop") or n.contains("eat") or n.contains("jump"):
						anim.loop_mode = Animation.LOOP_LINEAR
			return

	# Fallback: si no encontró por nombre, usar primera animación disponible.
	var anims := anim_player.get_animation_list()
	if anims.size() > 0:
		var fallback := String(anims[0])
		# Intentar elegir mejor fallback según intención.
		var wants_move := false
		for anim_name in names:
			var n := String(anim_name).to_lower()
			if n.contains("walk") or n.contains("run") or n.contains("gallop"):
				wants_move = true
				break
		for a in anims:
			var al := String(a).to_lower()
			if wants_move and (al.contains("walk") or al.contains("run") or al.contains("move") or al.contains("gallop")):
				fallback = String(a)
				break
		if wants_move and fallback == String(anims[0]):
			# Si no hay walk/run, usar Jump como aproximación de movimiento.
			for a in anims:
				var al := String(a).to_lower()
				if al.contains("jump"):
					fallback = String(a)
					break
		if not wants_move:
			for a in anims:
				var al := String(a).to_lower()
				if al.contains("idle"):
					fallback = String(a)
					break
		if anim_player.current_animation != fallback or not anim_player.is_playing():
			anim_player.play(fallback)
			var anim := anim_player.get_animation(fallback)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR

# Resuelve nombre de animación de forma flexible.
func _resolve_anim_name(ap: AnimationPlayer, wanted: String) -> String:
	if wanted == "":
		return ""
	if ap.has_animation(wanted):
		return wanted
	var wanted_lower := wanted.to_lower()
	var anims := ap.get_animation_list()
	for a in anims:
		var al := String(a).to_lower()
		if al == wanted_lower:
			return String(a)
	for a in anims:
		var al := String(a).to_lower()
		if al.ends_with("/" + wanted_lower) or al.contains(wanted_lower):
			return String(a)
	return ""

# Busca un AnimationPlayer dentro del modelo.
func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

# Actualiza animación según movimiento.
func _update_animation() -> void:
	var model := get_node_or_null("AnimalModel")
	if model == null:
		return
	var moving := Vector2(velocity.x, velocity.z).length() > 0.1
	if is_tamed and health <= 0.0:
		_play_model_anim(model, ["Death", "Dead"])
	elif moving:
		# Algunos packs usan Walk/Run/Gallop.
		if animal_type == "caballo" and is_mounted:
			_play_model_anim(model, ["Gallop", "Run", "Trot", "Walk", "Idle"] if _galloping else ["Walk", "Trot", "Run", "Idle"])
		elif animal_type == "caballo":
			_play_model_anim(model, ["Gallop", "Run", "Walk", "Idle"])
		else:
			_play_model_anim(model, ["Walk", "Run", "Gallop", "Idle"])
	else:
		_play_model_anim(model, ["Idle", "Eating", "Walk"])

func _has_anim(model: Node, anim_name: String) -> bool:
	var ap := _find_animation_player(model)
	return ap != null and _resolve_anim_name(ap, anim_name) != ""

# Ajusta la altura de etiqueta/icono según tipo.
# Ajusta la colisi?n para cubrir todo el modelo.
func _setup_collision() -> void:
	var col := get_node_or_null("CollisionShape3D")
	if col == null or not (col is CollisionShape3D):
		return
	var shape: Shape3D = col.shape
	if shape == null:
		return
	shape = shape.duplicate()
	col.shape = shape
	col.scale = Vector3.ONE

	var sx := 0.8
	var sy := 1.0
	var sz := 1.2
	var y := 0.5
	match animal_type:
		"lobo":
			sx = 0.8; sy = 1.2; sz = 1.4; y = 0.6
		"cerdo":
			sx = 1.2; sy = 1.6; sz = 2.0; y = 0.8
		"oveja":
			sx = 0.9; sy = 1.2; sz = 1.4; y = 0.6
		"gallina":
			sx = 1.0; sy = 1.8; sz = 1.2; y = 0.9
		"caballo":
			sx = 1.0; sy = 2.0; sz = 2.2; y = 1.0
		"tiburon":
			sx = 1.4; sy = 1.4; sz = 4.2; y = 0.7
		"delfin":
			sx = 0.9; sy = 1.0; sz = 2.0; y = 0.5
		"mantaraya":
			sx = 1.8; sy = 0.6; sz = 1.8; y = 0.3
		"ballena":
			sx = 2.8; sy = 2.8; sz = 7.0; y = 1.4
		"pez", "pez2", "pez3":
			sx = 0.6; sy = 0.5; sz = 0.9; y = 0.3
		_:
			sx = 0.8; sy = 1.0; sz = 1.2; y = 0.5

	if shape is BoxShape3D:
		shape.size = Vector3(sx, sy, sz)
	elif shape is CapsuleShape3D:
		shape.radius = maxf(sx, sz) * 0.5
		shape.height = sy
	col.position = Vector3(0, y, 0)

func _update_label_height() -> void:
	var label := get_node_or_null("NameLabel")
	var icon := get_node_or_null("TypeIcon")
	var label_y := 1.6
	var icon_y := 2.1
	match animal_type:
		"lobo":
			label_y = 1.6
			icon_y = 2.1
		"cerdo":
			label_y = 1.7
			icon_y = 2.2
		"oveja":
			label_y = 1.5
			icon_y = 2.0
		"gallina":
			label_y = 1.1
			icon_y = 1.5
		"caballo":
			label_y = 2.2
			icon_y = 2.8
		"tiburon":
			label_y = 1.8
			icon_y = 2.4
		"delfin":
			label_y = 1.6
			icon_y = 2.2
		"mantaraya":
			label_y = 1.0
			icon_y = 1.6
		"ballena":
			label_y = 3.6
			icon_y = 4.2
		"pez", "pez2", "pez3":
			label_y = 0.9
			icon_y = 1.4
	if label is Label3D:
		label.position.y = label_y
	if icon is Sprite3D:
		icon.position.y = icon_y

# Configura icono 3D de animal.
func _setup_type_icon() -> void:
	var icon := get_node_or_null("TypeIcon")
	if icon == null or not (icon is Sprite3D):
		return
	var icon_path := "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/animal.png"
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)

# Actualiza la etiqueta 3D del animal.
func _update_name_label() -> void:
	var label := get_node_or_null("NameLabel")
	if label == null or not (label is Label3D):
		return
	var estado := "Salvaje"
	if is_tamed:
		estado = "Mascota"
	if is_tamed and is_waiting:
		estado = "Esperando"
	if is_tamed and health <= 0.0:
		estado = "KO"
	label.text = "%s\n%s (%d/%d HP)" % [pet_name, estado, int(maxf(health, 0.0)), int(max_health)]
	if is_tamed:
		label.modulate = Color(0.6, 1.0, 0.6, 1.0)
	else:
		label.modulate = Color(1.0, 1.0, 1.0, 1.0)

# Actualiza apariencia simple según tipo/domesticado.
func _update_visual() -> void:
	var mesh := get_node_or_null("MeshInstance3D")
	if mesh == null or not (mesh is MeshInstance3D):
		return
	var mat := StandardMaterial3D.new()
	match animal_type:
		"lobo":
			mat.albedo_color = Color(0.45, 0.45, 0.5, 1.0)
		"cerdo":
			mat.albedo_color = Color(0.9, 0.6, 0.65, 1.0)
		"oveja":
			mat.albedo_color = Color(0.9, 0.9, 0.85, 1.0)
		"gallina":
			mat.albedo_color = Color(0.95, 0.9, 0.75, 1.0)
		"caballo":
			mat.albedo_color = Color(0.45, 0.28, 0.15, 1.0)
		_:
			mat.albedo_color = Color(0.5, 0.5, 0.5, 1.0)
	if is_tamed:
		mat.emission_enabled = true
		mat.emission = Color(0.2, 0.8, 0.2, 1.0)
		mat.emission_energy_multiplier = 0.15
	mesh.material_override = mat

	# Tamaño por tipo.
	var s := Vector3(0.8, 0.8, 0.8)
	match animal_type:
		"lobo": s = Vector3(0.9, 0.8, 1.2)
		"cerdo": s = Vector3(0.9, 0.7, 1.1)
		"oveja": s = Vector3(0.9, 0.8, 1.1)
		"gallina": s = Vector3(0.45, 0.5, 0.45)
		"caballo": s = Vector3(1.1, 1.3, 1.6)
	mesh.scale = s
	var col := get_node_or_null("CollisionShape3D")
	if col is CollisionShape3D:
		col.scale = s

# Devuelve datos para guardado.
func get_save_data() -> Dictionary:
	return {
		"animal_type": animal_type,
		"pet_name": pet_name,
		"health": health,
		"max_health": max_health,
		"is_tamed": is_tamed,
		"trust": trust,
		"is_aggressive": is_aggressive,
		"mount_link": int(rider.get("peer_id")) if rider != null and is_instance_valid(rider) else _saved_mount_link,
		"pos_x": global_position.x,
		"pos_y": global_position.y,
		"pos_z": global_position.z,
	}

# Carga datos guardados.
func load_save_data(data: Dictionary) -> void:
	animal_type = String(data.get("animal_type", animal_type))
	pet_name = String(data.get("pet_name", _default_name()))
	health = float(data.get("health", max_health))
	max_health = float(data.get("max_health", max_health))
	is_tamed = bool(data.get("is_tamed", false))
	trust = float(data.get("trust", 0.0))
	is_aggressive = bool(data.get("is_aggressive", false))
	_saved_mount_link = int(data.get("mount_link", 0))
	# El vínculo se conserva en el guardado, pero la montura en vivo no se restaura.
	is_mounted = false
	_mounted = false
	rider = null
	global_position = Vector3(
		float(data.get("pos_x", global_position.x)),
		float(data.get("pos_y", global_position.y)),
		float(data.get("pos_z", global_position.z))
	)
	_apply_type_defaults()
	# Mantener salud cargada.
	health = float(data.get("health", health))
	if is_tamed:
		add_to_group("pet")
	_update_visual()
	_update_name_label()
