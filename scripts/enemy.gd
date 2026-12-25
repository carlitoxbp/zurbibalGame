extends CharacterBody3D
# Enemigo básico con IA simple.
# Tipos: slime (débil), zombie (noche), esqueleto (dispara flechas).
# IA: detectar jugador, perseguir y atacar.

@export var enemy_type: String = "slime" # slime | zombie | skeleton | boss_slime
@export var max_health: float = 30.0
@export var move_speed: float = 2.5
@export var attack_damage: float = 10.0
@export var attack_range: float = 1.6
@export var detection_range: float = 18.0
@export var attack_cooldown: float = 1.2

var health: float = 30.0
var _attack_timer: float = 0.0
var _attack_anim_timer: float = 0.0

# Dragón boss.
var _dragon_state: String = "fly" # fly / descend / rest / ascend
var _dragon_timer: float = 0.0
var _dragon_angle: float = 0.0
var _dragon_rest_pos: Vector3 = Vector3.ZERO
var _dragon_fire_timer: float = 0.0
var _revenge_target: Node3D = null

# Ahogamiento en agua (mobs terrestres).
var _water_time: float = 0.0
var _dying: bool = false
# Velocidad base (para ajustar zombis según día/noche).
var _base_move_speed: float = 0.0
var _player: Node3D = null

# Gravedad.
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

# Modelos FBX (Quaternius Monsters) por tipo.
const MODELS := {
	"slime": "res://assets/Monster Pack Animated by Quaternius/FBX/Slime.fbx",
	"zombie": "res://assets/Monster Pack Animated by Quaternius/FBX/zombie.fbx",
	"skeleton": "res://assets/Monster Pack Animated by Quaternius/FBX/Skeleton.fbx",
	"boss_slime": "res://assets/Monster Pack Animated by Quaternius/FBX/Slime.fbx",
	"dragon_boss": "res://assets/Dragon/upload/Dragon2.glb",
	"la_cosa": "res://assets/Monster Pack Animated by Quaternius/FBX/Skeleton.fbx",
}

func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	_apply_type_defaults()
	_load_model()
	_update_visual()
	_setup_collision()
	_setup_type_icon()
	_update_name_label()
	# Ajustar comportamiento según día/noche (zombies) y matar esqueletos de día.
	_apply_day_night_rules(_get_is_night())
	_connect_day_night_signal()

func _physics_process(delta: float) -> void:
	# Seguridad: eliminar enemigos que caen fuera del mundo.
	if global_position.y < -20.0:
		queue_free()
		return

	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _attack_anim_timer > 0.0:
		_attack_anim_timer -= delta

	# Ahogamiento para mobs terrestres en agua.
	_process_water_damage(delta)

	# Dragón boss: comportamiento especial (vuelo).
	if enemy_type == "dragon_boss":
		_process_dragon(delta)
		move_and_slide()
		_update_animation()
		return

	# Gravedad.
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = maxf(velocity.y, -0.1)

	# Si est? muriendo, solo esperar animaci??n y caer.
	if _dying:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		move_and_slide()
		_update_animation()
		return

	# Buscar jugador.
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	if _player == null:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		move_and_slide()
		_update_animation()
		return

	# Si el jugador esta muerto, no perseguir ni atacar.
	if ("is_dead" in _player) and bool(_player.is_dead):
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		move_and_slide()
		_update_animation()
		return

	var to_player: Vector3 = _player.global_position - global_position
	var distance: float = to_player.length()

	# Si está lejos, no hace nada.
	if distance > detection_range:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		move_and_slide()
		_update_animation()
		return

	# Mirar hacia el jugador (solo yaw).
	var look_target := Vector3(_player.global_position.x, global_position.y, _player.global_position.z)
	if look_target.distance_to(global_position) > 0.01:
		look_at(look_target, Vector3.UP)

	# Perseguir si está fuera de rango de ataque.
	if distance > attack_range:
		var dir := to_player
		dir.y = 0.0
		dir = dir.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
	else:
		# En rango: detenerse y atacar.
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		_try_attack()

	move_and_slide()
	_update_animation()

# Obtiene si es de noche desde el GameManager / ciclo día-noche.
func _get_is_night() -> bool:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("is_night"):
		return bool(gm.is_night())
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn != null and "is_night" in dn:
		return bool(dn.get("is_night"))
	return false

# Conecta al cambio de día/noche para reaccionar (solo zombies/esqueletos).
func _connect_day_night_signal() -> void:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn != null and dn.has_signal("night_changed"):
		if not dn.night_changed.is_connected(_on_night_changed):
			dn.night_changed.connect(_on_night_changed)

func _on_night_changed(is_night_now: bool) -> void:
	_apply_day_night_rules(is_night_now)

# Reglas de día/noche:
# - Esqueletos: mueren de inmediato si es de día.
# - Zombies: más lentos de día, más rápidos de noche.
func _apply_day_night_rules(is_night_now: bool) -> void:
	if _dying:
		return
	if enemy_type == "skeleton":
		if not is_night_now:
			# Morir de un solo al hacerse de día.
			_die_instant_day()
		return
	if enemy_type == "zombie":
		# Ajustar velocidad solo para zombies.
		var base_speed := _base_move_speed if _base_move_speed > 0.0 else move_speed
		if is_night_now:
			move_speed = base_speed * 1.45
		else:
			move_speed = base_speed * 0.55

# Muerte instantánea por luz del día (esqueletos).
func _die_instant_day() -> void:
	if _dying:
		return
	_dying = true
	# Efecto visual de muerte (poof).
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_death"):
		vfx.spawn_death(global_position + Vector3(0, 0.8, 0), Color(0.9, 0.9, 0.85, 0.9))
	queue_free()

# Ajusta parámetros según el tipo.
func _apply_type_defaults() -> void:
	match enemy_type:
		"slime":
			max_health = 25.0
			move_speed = 2.0
			attack_damage = 6.0
			attack_range = 1.5
			detection_range = 14.0
			attack_cooldown = 1.2
		"zombie":
			max_health = 40.0
			move_speed = 1.6
			attack_damage = 12.0
			attack_range = 1.6
			detection_range = 20.0
			attack_cooldown = 1.0
		"skeleton":
			max_health = 30.0
			move_speed = 2.2
			attack_damage = 8.0
			attack_range = 10.0 # Ataca a distancia.
			detection_range = 22.0
			attack_cooldown = 1.8
		"boss_slime":
			max_health = 220.0
			move_speed = 2.6
			attack_damage = 18.0
			attack_range = 2.2
			detection_range = 30.0
			attack_cooldown = 1.1
		"dragon_boss":
			max_health = 350.0
			move_speed = 5.5
			attack_damage = 22.0
			attack_range = 4.0
			detection_range = 60.0
			attack_cooldown = 1.8
			_dragon_timer = randf_range(8.0, 14.0)
			_dragon_state = "fly"
		_:
			pass
	health = max_health
	# Guardar velocidad base para ajustes día/noche (solo zombies).
	_base_move_speed = move_speed

# Carga el modelo FBX del enemigo.
func _load_model() -> void:
	var old := get_node_or_null("EnemyModel")
	if old != null:
		old.queue_free()

	var path: String = MODELS.get(enemy_type, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "EnemyModel"
	add_child(model)

	var placeholder := get_node_or_null("MeshInstance3D")
	if placeholder is MeshInstance3D:
		placeholder.visible = false

	# Escala por tipo.
	var s := 0.35
	var rot_y := 180.0
	match enemy_type:
		"slime":
			s = 0.35
			rot_y = 90.0
		"zombie":
			s = 1.2
		"skeleton":
			s = 0.38
		"boss_slime":
			s = 0.8
			rot_y = 90.0
		"dragon_boss":
			s = 1.2
			rot_y = 0.0
	model.scale = Vector3(s, s, s)
	# Corrige orientación del modelo.
	model.rotation_degrees.y = rot_y

	# Ajustar altura de etiqueta/icono según tipo.
	_update_label_height()

	# (Zombie usa su propio modelo/textura, no aplicar tinte.)

	# Hacer animaciones de movimiento in-place (sin desplazamiento).
	if enemy_type == "zombie":
		_make_zombie_anims_in_place(model)

	_play_model_anim(model, ["Idle", "Walk"])

# Reproduce animación si existe (acepta varios nombres candidatos).
func _play_model_anim(model: Node, anim_names: Array) -> void:
	var ap := _find_animation_player(model)
	if ap == null:
		return
	for anim_name in anim_names:
		var resolved := _resolve_anim_name(ap, String(anim_name))
		if resolved != "":
			if ap.current_animation != resolved or not ap.is_playing():
				ap.play(resolved)
				var anim := ap.get_animation(resolved)
				if anim != null:
					var n := String(anim_name).to_lower()
					if n.contains("idle") or n.contains("walk") or n.contains("run") or n.contains("fly") or n.contains("flying") or n.contains("crawl"):
						anim.loop_mode = Animation.LOOP_LINEAR
			return

	# Fallback: reproducir primera animación disponible.
	var anims := ap.get_animation_list()
	if anims.size() > 0:
		var fallback := String(anims[0])
		var wants_move := false
		for anim_name in anim_names:
			var n := String(anim_name).to_lower()
			if n.contains("walk") or n.contains("run") or n.contains("fly") or n.contains("move"):
				wants_move = true
				break
		for a in anims:
			var al := String(a).to_lower()
			if wants_move and (al.contains("fly") or al.contains("walk") or al.contains("run") or al.contains("move")):
				fallback = String(a)
				break
			if (not wants_move) and al.contains("idle"):
				fallback = String(a)
				break
		if ap.current_animation != fallback or not ap.is_playing():
			ap.play(fallback)
			var anim := ap.get_animation(fallback)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR

# Resuelve un nombre de animación de forma flexible (exacto o parcial).
func _resolve_anim_name(ap: AnimationPlayer, wanted: String) -> String:
	if wanted == "":
		return ""
	# Coincidencia exacta.
	if ap.has_animation(wanted):
		return wanted
	# Búsqueda flexible por nombre.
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

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

# Tiñe un modelo para diferenciar variantes.
func _tint_model(node: Node, color: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			child.material_override = mat
		if child.get_child_count() > 0:
			_tint_model(child, color)

func _has_anim(model: Node, anim_name: String) -> bool:
	var ap := _find_animation_player(model)
	return ap != null and _resolve_anim_name(ap, anim_name) != ""

# IA del dragón boss (vuela y baja a descansar).
func _process_dragon(delta: float) -> void:
	if _dying:
		# Al morir cae al suelo.
		if not is_on_floor():
			velocity.y -= gravity * delta
		else:
			velocity.y = 0.0
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		return

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		velocity = Vector3.ZERO
		return

	# Si el jugador esta muerto, el dragon mata mobs hasta que reviva.
	if ("is_dead" in _player) and bool(_player.is_dead):
		_process_dragon_revenge(delta)
		return

	_dragon_timer -= delta
	var target_pos := global_position
	var speed := move_speed

	match _dragon_state:
		"fly":
			_dragon_angle += delta * 0.7
			var radius := 12.0
			var center := _player.global_position
			target_pos = center + Vector3(cos(_dragon_angle) * radius, 10.0 + sin(_dragon_angle * 0.8) * 1.5, sin(_dragon_angle) * radius)
			speed = move_speed
			# Ataque en pasada si está cerca.
			var dist := global_position.distance_to(_player.global_position)
			if dist < 5.0 and _attack_timer <= 0.0:
				_attack_timer = attack_cooldown
				_attack_anim_timer = 0.5
				if _player.has_method("take_damage"):
					_player.take_damage(attack_damage)
			# Disparar fuego mientras vuela.
			_dragon_fire_timer -= delta
			if _dragon_fire_timer <= 0.0:
				_dragon_fire_timer = randf_range(1.8, 3.0)
				_spawn_dragon_fire()
			# De vez en cuando baja a descansar.
			if _dragon_timer <= 0.0:
				_dragon_state = "descend"
				_dragon_timer = 8.0
				_dragon_rest_pos = _player.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		"descend":
			target_pos = Vector3(_dragon_rest_pos.x, _dragon_rest_pos.y + 0.5, _dragon_rest_pos.z)
			speed = move_speed * 0.9
			if global_position.distance_to(target_pos) < 1.8 or _dragon_timer <= 0.0:
				_dragon_state = "rest"
				_dragon_timer = 5.5 # tiempo vulnerable en suelo
				# Daño al aterrizar si el jugador está muy cerca.
				var land_dist := global_position.distance_to(_player.global_position)
				if land_dist < 4.0 and _player.has_method("take_damage"):
					_player.take_damage(20.0)
		"rest":
			# En suelo: vulnerable, pero ataca si el jugador está cerca.
			target_pos = global_position
			if not is_on_floor():
				velocity.y -= gravity * delta
			else:
				velocity.y = 0.0

			var to_player := _player.global_position - global_position
			to_player.y = 0.0
			var dist := to_player.length()
			if dist > 0.1:
				_face_to_direction(to_player.normalized())

			# Si el jugador está cerca, atacar fuerte en tierra.
			if dist <= 5.5:
				velocity.x = move_toward(velocity.x, 0.0, move_speed)
				velocity.z = move_toward(velocity.z, 0.0, move_speed)
				if _attack_timer <= 0.0:
					_attack_timer = attack_cooldown
					_attack_anim_timer = 0.8
					if _player.has_method("take_damage"):
						_player.take_damage(45.0) # Mucho daño en tierra
					var hud := get_tree().get_first_node_in_group("hud")
					if hud != null and hud.has_method("show_message"):
						hud.show_message("¡El dragón te golpeó en tierra!", 1.2)
			else:
				# Acercarse un poco si está en suelo y el jugador no está tan lejos.
				if dist < 10.0:
					var dir := to_player.normalized()
					velocity.x = dir.x * (move_speed * 0.6)
					velocity.z = dir.z * (move_speed * 0.6)
				else:
					velocity.x = move_toward(velocity.x, 0.0, move_speed)
					velocity.z = move_toward(velocity.z, 0.0, move_speed)

			if _dragon_timer <= 0.0:
				_dragon_state = "ascend"
				_dragon_timer = 2.0
			return
		"ascend":
			target_pos = global_position + Vector3(0, 10.0, 0)
			speed = move_speed
			if global_position.y > _player.global_position.y + 8.0 or _dragon_timer <= 0.0:
				_dragon_state = "fly"
				_dragon_timer = randf_range(10.0, 16.0)

	# Mover hacia objetivo (vuelo).
	if _dragon_state != "rest":
		var to_target := target_pos - global_position
		if to_target.length() > 0.5:
			var dir := to_target.normalized()
			velocity = dir * speed
			# Orientar hacia movimiento.
			var flat := Vector3(dir.x, 0, dir.z)
			if flat.length() > 0.1:
				_face_to_direction(flat.normalized())
		else:
			velocity = velocity.move_toward(Vector3.ZERO, speed)

# Modo venganza: cuando el jugador muere, el dragon caza mobs.
func _process_dragon_revenge(delta: float) -> void:
	_dragon_fire_timer -= delta
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_attack_anim_timer = maxf(_attack_anim_timer - delta, 0.0)

	var target := _get_revenge_target()
	if target == null:
		# Sin mobs: volar suave en circulo.
		_dragon_angle += delta * 0.5
		var center := global_position
		if _player != null and is_instance_valid(_player):
			center = _player.global_position
		var idle_pos := center + Vector3(cos(_dragon_angle) * 10.0, 10.0, sin(_dragon_angle) * 10.0)
		var to_idle := idle_pos - global_position
		if to_idle.length() > 0.5:
			velocity = to_idle.normalized() * move_speed * 0.7
		else:
			velocity = Vector3.ZERO
		move_and_slide()
		_update_animation()
		return

	var to_target := target.global_position - global_position
	var dist := to_target.length()
	var dir := to_target.normalized() if dist > 0.01 else -global_transform.basis.z
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length() > 0.1:
		_face_to_direction(flat.normalized())

	# Acercarse al mob.
	if dist > 3.5:
		velocity = dir * (move_speed * 1.2)
	else:
		velocity = velocity.move_toward(Vector3.ZERO, move_speed)
		if _attack_timer <= 0.0:
			_attack_timer = 0.6
			_attack_anim_timer = 0.5
			if target.has_method("take_damage"):
				target.take_damage(9999.0, self)
			elif target.has_method("apply_damage"):
				target.apply_damage(9999.0)

	# Fuego ocasional hacia el mob.
	if _dragon_fire_timer <= 0.0 and dist < 20.0:
		_dragon_fire_timer = 1.2
		_spawn_dragon_fire_at(target.global_position + Vector3(0, 1.0, 0))

	move_and_slide()
	_update_animation()

func _get_revenge_target() -> Node3D:
	if _revenge_target != null and is_instance_valid(_revenge_target):
		var dying = ("_dying" in _revenge_target) and bool(_revenge_target._dying)
		if not dying:
			return _revenge_target
	_revenge_target = null
	var best: Node3D = null
	var best_d := 999999.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == self or not is_instance_valid(e):
			continue
		if not (e is Node3D):
			continue
		if ("_dying" in e) and bool(e._dying):
			continue
		# Evitar atacar al propio dragon u otros bosses dragon.
		if ("enemy_type" in e) and String(e.enemy_type) == "dragon_boss":
			continue
		var d := global_position.distance_to((e as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = e as Node3D
	_revenge_target = best
	return _revenge_target

# Dispara una bola de fuego hacia una posicion objetivo.
func _spawn_dragon_fire_at(target: Vector3) -> void:
	var fire_script = load("res://scripts/dragon_fire.gd")
	if fire_script == null:
		return
	var fire := Area3D.new()
	fire.set_script(fire_script)
	get_tree().current_scene.add_child(fire)
	# Configurar despues de add_child para que global_position sea valido.
	var start_pos := global_position + Vector3(0, 1.5, 0) + (-global_transform.basis.z * 1.5)
	fire.global_position = start_pos
	var dir := (target - start_pos).normalized()
	if dir.length() < 0.01:
		dir = -global_transform.basis.z
	fire.direction = dir

func _spawn_dragon_fire() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var fire_script = load("res://scripts/dragon_fire.gd")
	if fire_script == null:
		return
	var fire := Area3D.new()
	fire.set_script(fire_script)
	get_tree().current_scene.add_child(fire)
	# Configurar después de add_child para que global_position sea válido.
	var start_pos := global_position + Vector3(0, 1.5, 0) + (-global_transform.basis.z * 1.5)
	fire.global_position = start_pos
	var target: Vector3 = (_player as Node3D).global_position + Vector3(0, 1.0, 0)
	var dir := (target - start_pos).normalized()
	if dir.length() < 0.01:
		dir = -global_transform.basis.z
	fire.direction = dir

func _is_in_water() -> bool:
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	if global_position.y >= sea_y - 0.2:
		return false
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen: WorldGenerator = cm.get_generator()
		if gen != null:
			var surface_y := float(gen.get_height(int(floor(global_position.x)), int(floor(global_position.z))))
			if surface_y >= sea_y - 0.5:
				return false
	return true

func _process_water_damage(delta: float) -> void:
	if _is_in_water():
		_water_time += delta
		if _water_time >= 5.0:
			take_damage(delta * 4.0)
	else:
		_water_time = 0.0

func _face_to_direction(dir: Vector3) -> void:
	if dir.length() < 0.01:
		return
	var look_target := global_position + dir
	look_target.y = global_position.y
	look_at(look_target, Vector3.UP)
	rotate_y(PI)

func _update_animation() -> void:
	var model := get_node_or_null("EnemyModel")
	if model == null:
		return
	# Evitar desplazamiento por root motion bakeado (zombi).
	if enemy_type == "zombie" and model is Node3D:
		(model as Node3D).position = Vector3.ZERO
	var moving := Vector2(velocity.x, velocity.z).length() > 0.1 or absf(velocity.y) > 0.2
	if _dying or health <= 0.0:
		_play_model_anim(model, ["Death", "Die", "Dead"])
		return
	if enemy_type == "dragon_boss":
		if _attack_anim_timer > 0.0:
			_play_model_anim(model, ["Attack", "Bite", "Hit"])
		elif _dragon_state == "rest":
			if Vector2(velocity.x, velocity.z).length() > 0.1:
				_play_model_anim(model, ["Walk_menacing_loop", "Walk", "Run", "Idle_loop", "Idle"])
			else:
				_play_model_anim(model, ["Idle_loop", "Idle", "Sit", "Rest", "Stand"])
		else:
			_play_model_anim(model, ["Flying_loop", "Fly", "Flying", "Walk_menacing_loop", "Walk", "Run", "Idle_loop", "Idle"])
		return
	if _attack_anim_timer > 0.0:
		_play_model_anim(model, ["Attack", "Hit", "Punch", "Bite", "Walk"])
		if enemy_type == "zombie" and model is Node3D:
			(model as Node3D).position = Vector3.ZERO
		return
	if moving:
		if enemy_type == "zombie":
			_play_model_anim(model, ["Running_Crawl", "running_crawl", "Run_Crawl", "Crawl", "Walk", "Run"])
			if model is Node3D:
				(model as Node3D).position = Vector3.ZERO
		else:
			_play_model_anim(model, ["Walk", "Run", "Move", "Idle"])
		return
	if enemy_type == "zombie":
		_play_model_anim(model, ["Idle", "Idle_A", "Stand", "Running_Crawl"])
		# Evitar que la animación desplace el modelo (root motion bakeado).
		if model is Node3D:
			(model as Node3D).position = Vector3.ZERO
		return
	_play_model_anim(model, ["Idle", "Idle_A", "Stand"])

func _process(_delta: float) -> void:
	# Mantener el modelo del zombi centrado (evita "retroceso" por root motion bakeado).
	if enemy_type == "zombie":
		_lock_zombie_model_position()

func _lock_zombie_model_position() -> void:
	var model := get_node_or_null("EnemyModel")
	if model == null:
		return
	if model is Node3D:
		(model as Node3D).position = Vector3.ZERO
	# Si la animación mueve el armature/rig como hijo, también bloquearlo.
	for c in model.get_children():
		if c is Node3D:
			var n := String(c.name).to_lower()
			if "armature" in n or "rig" in n or "skeleton" in n:
				(c as Node3D).position = Vector3.ZERO

func _make_zombie_anims_in_place(model: Node) -> void:
	var ap := _find_animation_player(model)
	if ap == null:
		return
	for anim_name in ap.get_animation_list():
		var name_str := String(anim_name)
		var low := name_str.to_lower()
		# Aplicar a animaciones de movimiento/crawl.
		if not (low.contains("crawl") or low.contains("run") or low.contains("walk") or low.contains("move")):
			continue
		_make_single_anim_in_place(ap, name_str)

func _make_single_anim_in_place(ap: AnimationPlayer, anim_name: String) -> void:
	var anim := ap.get_animation(anim_name)
	if anim == null:
		return
	# Duplicar para no tocar el recurso importado original.
	var dup := anim.duplicate() as Animation
	if dup == null:
		return
	var changed := false
	for i in range(dup.get_track_count()):
		if dup.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var path := String(dup.track_get_path(i))
		var low := path.to_lower()
		# Quitar desplazamiento XZ del root/hips/pelvis (mantener Y).
		var is_root := ("hips" in low) or ("root" in low) or ("pelvis" in low) or ("torso" in low) or ("body" in low)
		# Si no detectamos por nombre, aplicar al track de posición más "superior" (sin ':')
		# como fallback solo para anim crawl.
		if not is_root:
			# Heurística: tracks de hueso con nombre corto suelen ser raíz.
			var bone_name := low.split(":")[-1] if ":" in low else low
			if bone_name in ["position", "root", "hips", "pelvis"]:
				is_root = true
		if not is_root:
			continue
		for k in range(dup.track_get_key_count(i)):
			var v = dup.track_get_key_value(i, k)
			if v is Vector3:
				dup.track_set_key_value(i, k, Vector3(0.0, v.y, 0.0))
				changed = true
	if not changed:
		# Fallback: si no encontramos hips/root, probar primer track de posición.
		for i in range(dup.get_track_count()):
			if dup.track_get_type(i) != Animation.TYPE_POSITION_3D:
				continue
			for k in range(dup.track_get_key_count(i)):
				var v = dup.track_get_key_value(i, k)
				if v is Vector3:
					dup.track_set_key_value(i, k, Vector3(0.0, v.y, 0.0))
					changed = true
			break
	if not changed:
		return
	# Guardar la animación duplicada en la misma librería.
	var lib_name := ""
	# Godot 4: buscar librería que contiene la animación.
	for lname in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lname)
		if lib != null and lib.has_animation(anim_name):
			lib_name = String(lname)
			break
	if lib_name == "":
		# Intentar nombre simple (sin prefijo librería)
		var pure := anim_name.split("/")[-1]
		for lname in ap.get_animation_library_list():
			var lib := ap.get_animation_library(lname)
			if lib != null and lib.has_animation(pure):
				lib_name = String(lname)
				anim_name = pure
				break
	if lib_name == "":
		return
	var lib := ap.get_animation_library(lib_name)
	if lib == null:
		return
	# Reemplazar (add_animation sobreescribe si existe en Godot 4).
	lib.remove_animation(anim_name)
	lib.add_animation(anim_name, dup)

func _get_display_name() -> String:
	match enemy_type:
		"slime": return "Slime"
		"zombie": return "Zombi"
		"skeleton": return "Esqueleto"
		"boss_slime": return "Rey Slime"
		"dragon_boss": return "Dragón"
		_: return "Enemigo"

# Ajusta la altura de etiqueta/icono según el tipo/modelo.
# Ajusta la colisi?n para cubrir todo el modelo.
func _setup_collision() -> void:
	var col := get_node_or_null("CollisionShape3D")
	if col == null or not (col is CollisionShape3D):
		return
	var shape: Shape3D = col.shape
	if shape == null:
		return
	# Duplicar shape para no compartir recurso.
	shape = shape.duplicate()
	col.shape = shape
	col.scale = Vector3.ONE

	var radius := 0.45
	var height := 1.8
	var y := 0.9
	match enemy_type:
		"slime":
			radius = 0.6
			height = 1.2
			y = 0.6
		"zombie":
			radius = 0.45
			height = 2.2
			y = 1.1
		"skeleton":
			radius = 0.45
			height = 2.2
			y = 1.1
		"boss_slime":
			radius = 1.2
			height = 2.4
			y = 1.2
		"dragon_boss":
			radius = 1.8
			height = 2.8
			y = 1.4
		_:
			radius = 0.45
			height = 1.8
			y = 0.9

	if shape is CapsuleShape3D:
		shape.radius = radius
		shape.height = height
	elif shape is BoxShape3D:
		shape.size = Vector3(radius * 2.0, height, radius * 2.0)
	col.position = Vector3(0, y, 0)

func _update_label_height() -> void:
	var label := get_node_or_null("NameLabel")
	var icon := get_node_or_null("TypeIcon")
	var label_y := 1.8
	var icon_y := 2.3
	match enemy_type:
		"slime":
			label_y = 0.4
			icon_y = 0.9
		"zombie":
			label_y = 2.2
			icon_y = 2.6
		"skeleton":
			label_y = 2.2
			icon_y = 2.6
		"boss_slime":
			label_y = 3.0
			icon_y = 3.6
		"dragon_boss":
			label_y = 5.5
			icon_y = 6.2
	if label is Label3D:
		label.position.y = label_y
	if icon is Sprite3D:
		icon.position.y = icon_y

# Configura icono 3D de monstruo.
func _setup_type_icon() -> void:
	var icon := get_node_or_null("TypeIcon")
	if icon == null or not (icon is Sprite3D):
		return
	var icon_path := "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/1-game/skull.png"
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)

# Actualiza la etiqueta 3D del enemigo.
func _update_name_label() -> void:
	var label := get_node_or_null("NameLabel")
	if label == null or not (label is Label3D):
		return
	label.text = "%s\nHP: %d/%d" % [_get_display_name(), int(maxf(health, 0.0)), int(max_health)]
	match enemy_type:
		"boss_slime":
			label.modulate = Color(1.0, 0.4, 0.4, 1.0)
		"dragon_boss":
			label.modulate = Color(1.0, 0.5, 0.2, 1.0)
		"skeleton":
			label.modulate = Color(0.9, 0.9, 1.0, 1.0)
		"zombie":
			label.modulate = Color(0.7, 1.0, 0.7, 1.0)
		_:
			label.modulate = Color(0.8, 1.0, 0.8, 1.0)

# Aplica un color/material simple según tipo.
func _update_visual() -> void:
	var mesh := get_node_or_null("MeshInstance3D")
	if mesh == null or not (mesh is MeshInstance3D):
		return
	var mat := StandardMaterial3D.new()
	match enemy_type:
		"slime":
			mat.albedo_color = Color(0.2, 0.85, 0.35, 0.9)
		"zombie":
			mat.albedo_color = Color(0.2, 0.55, 0.2, 1.0)
		"skeleton":
			mat.albedo_color = Color(0.85, 0.85, 0.8, 1.0)
		"boss_slime":
			mat.albedo_color = Color(0.1, 0.9, 0.2, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.1, 0.7, 0.2, 1.0)
			mat.emission_energy_multiplier = 0.8
		"dragon_boss":
			mat.albedo_color = Color(0.45, 0.15, 0.1, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.8, 0.2, 0.1, 1.0)
			mat.emission_energy_multiplier = 0.4
		_:
			mat.albedo_color = Color(1, 0, 0, 1)
	mesh.material_override = mat

	# Escala mayor para jefe (placeholder visual).
	if enemy_type == "boss_slime":
		mesh.scale = Vector3(2.0, 2.0, 2.0)
	# Asegurar altura de etiqueta/icono.
	_update_label_height()

# Intenta atacar al jugador.
func _try_attack() -> void:
	if _dying:
		return
	if _attack_timer > 0.0:
		return
	if _player == null or not is_instance_valid(_player):
		return
	# No atacar si el jugador ya esta muerto.
	if ("is_dead" in _player) and bool(_player.is_dead):
		return
	_attack_timer = attack_cooldown
	_attack_anim_timer = 0.5

	var model := get_node_or_null("EnemyModel")
	if model != null:
		_play_model_anim(model, ["Attack", "Hit", "Punch", "Bite", "Walk"])

	# El esqueleto dispara flechas.
	if enemy_type == "skeleton":
		_shoot_arrow()
		return

	# Ataque cuerpo a cuerpo.
	if _player.has_method("apply_damage"):
		_player.apply_damage(attack_damage)

# Dispara un proyectil hacia el jugador.
func _shoot_arrow() -> void:
	var projectile_scene: PackedScene = load("res://scenes/Projectile.tscn")
	if projectile_scene == null:
		return
	var projectile := projectile_scene.instantiate()
	get_tree().current_scene.add_child(projectile)
	var start_pos: Vector3 = global_position + Vector3(0, 1.0, 0)
	var target_pos: Vector3 = _player.global_position + Vector3(0, 1.0, 0)
	var dir := (target_pos - start_pos).normalized()
	if projectile.has_method("setup"):
		projectile.setup(start_pos, dir, attack_damage, self)

# Recibe daño.
func take_damage(amount: float, _attacker: Node = null) -> void:
	if _dying:
		return
	health -= amount
	_flash_damage()
	# Efecto visual de impacto.
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_damage"):
		vfx.spawn_damage(global_position + Vector3(0, 0.8, 0), Color(0.9, 0.2, 0.2, 1.0))
	_update_name_label()
	if health <= 0.0:
		_die()

func _flash_damage() -> void:
	var model := get_node_or_null("EnemyModel")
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

# Muerte del enemigo.
func _die() -> void:
	if _dying:
		return
	_dying = true
	health = 0.0
	_update_name_label()

	# Desactivar colisión para que no bloquee.
	var col := get_node_or_null("CollisionShape3D")
	if col is CollisionShape3D:
		col.set_deferred("disabled", true)

	# Drop simple.
	_drop_loot()
	# Si es jefe, desbloquear recurso.
	if enemy_type == "boss_slime":
		var gm := get_tree().get_first_node_in_group("game_manager")
		if gm != null and gm.has_method("unlock_resource"):
			gm.unlock_resource("hierro")
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null and hud.has_method("show_message"):
			hud.show_message("Derrotaste al Rey Slime! Mineral de hierro desbloqueado.", 4.0)

	# Efecto visual de muerte (poof).
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_death"):
		vfx.spawn_death(global_position + Vector3(0, 0.6, 0), Color(0.8, 0.8, 0.8, 0.9))

	# Reproducir animación de muerte y luego eliminar (con desvanecimiento).
	var model := get_node_or_null("EnemyModel")
	if model != null:
		_play_model_anim(model, ["Death", "Die", "Dead"])
	# Desvanecer/encoger para que "desaparezca" con efecto.
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.1, 0.1, 0.1), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(0.7).timeout
	if is_instance_valid(self):
		queue_free()

# Suelta botín básico.
func _drop_loot() -> void:
	var pickup_scene: PackedScene = load("res://scenes/Pickup.tscn")
	if pickup_scene == null:
		return

	var drops: Array = []
	match enemy_type:
		"slime":
			drops.append({"item":"bayas", "amount":1})
		"zombie":
			drops.append({"item":"carne_cruda", "amount":1})
		"skeleton":
			drops.append({"item":"hongos", "amount":1})
		"boss_slime":
			# Boss: recursos aleatorios.
			var pool := ["carne_cocida", "hierro", "oro", "piedra", "madera"]
			for i in range(3):
				var it := String(pool[randi() % pool.size()])
				var amt := 1
				if it == "piedra" or it == "madera":
					amt = randi_range(2, 5)
				drops.append({"item": it, "amount": amt})
		"dragon_boss":
			# Dragón: diamantes, oro y carne de dragón.
			drops.append({"item":"diamante", "amount": randi_range(1, 3)})
			drops.append({"item":"oro", "amount": randi_range(2, 4)})
			drops.append({"item":"carne_dragon", "amount": 1})
			# Extra aleatorio.
			var extra := ["hierro", "carbon", "piedra"]
			drops.append({"item": String(extra[randi() % extra.size()]), "amount": randi_range(1, 3)})
		_:
			return

	for d in drops:
		var item_id := String(d.get("item", ""))
		var amount := int(d.get("amount", 1))
		if item_id == "":
			continue
		var pickup := pickup_scene.instantiate()
		var offset := Vector3(randf_range(-0.8, 0.8), 0.5, randf_range(-0.8, 0.8))
		pickup.global_position = global_position + offset
		pickup.set("item_id", item_id)
		pickup.set("amount", amount)
		get_tree().current_scene.add_child(pickup)
