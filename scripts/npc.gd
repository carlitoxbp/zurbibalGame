extends CharacterBody3D
# NPC simple con rol de crafteo.
# Muestra su función cuando el jugador se acerca y abre crafteo por rol.

@export var npc_name: String = "NPC"
@export var npc_role: String = "carpintero" # herrero, carpintero, granjero
@export var model_path: String = ""

# Definición original del NPC en el generador de aldeas
# ({pos, role, name, model_path, look_at}). Se usa para reaparecer
# el NPC cuando el jugador se acerca de nuevo.
var village_npc_def: Dictionary = {}

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim_player: AnimationPlayer = null
var _interact_anim_timer: float = 0.0
var _player_near: bool = false
var _bow_node: Node3D = null
var _attack_cooldown: float = 0.0
const NPC_BOW_MODEL_PATH := "res://assets/Medieval Weapons Pack by Quaternius/FBX/Bow_Wooden.fbx"
var _gift_item: String = ""
var _gift_given: bool = false

func _ready() -> void:
	add_to_group("npc")
	_load_model()
	_update_label()
	_ensure_collision()
	_setup_npc_special()
	_update_info_label(false)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()

	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	var target := _find_nearby_enemy()
	if target != null:
		_face_target(target.global_position)
		_set_bow_visible(true)
		if _attack_cooldown <= 0.0:
			_shoot_enemy(target)
			_attack_cooldown = 1.4
		if _interact_anim_timer > 0.0:
			_interact_anim_timer -= delta
	else:
		_set_bow_visible(false)
		if _interact_anim_timer > 0.0:
			_interact_anim_timer -= delta
			if _interact_anim_timer <= 0.0:
				_play_npc_anim(["Idle", "Idle_loop", "idle"])
		else:
			_play_npc_anim(["Idle", "Idle_loop", "idle"])

	_update_proximity_ui()

func _update_proximity_ui() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := false
	if player != null:
		near = global_position.distance_to(player.global_position) <= 4.5
	if near != _player_near:
		_player_near = near
		_update_label()
	_update_info_label(near)

func _load_model() -> void:
	var old := get_node_or_null("NPCModel")
	if old != null:
		old.queue_free()
	_anim_player = null
	if model_path == "" or not ResourceLoader.exists(model_path):
		return
	var scene: PackedScene = load(model_path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "NPCModel"
	add_child(model)
	# Ajuste básico.
	model.scale = Vector3(1.0, 1.0, 1.0)
	model.rotation_degrees.y = 180.0
	_anim_player = _find_animation_player(model)
	_play_npc_anim(["Idle", "Idle_loop", "idle"])

func _ensure_collision() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 2.0
	col.shape = shape
	col.position = Vector3(0, 1.0, 0)
	add_child(col)

func _update_label() -> void:
	var label := get_node_or_null("NameLabel")
	if label == null:
		label = Label3D.new()
		label.name = "NameLabel"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(label)
	label.position = Vector3(0, 2.2, 0)
	label.text = "%s\n[%s]" % [npc_name, npc_role.capitalize()]
	label.font_size = 28
	label.modulate = Color(1.0, 1.0, 0.9, 1.0)

func _update_info_label(near: bool) -> void:
	var label := get_node_or_null("InfoLabel")
	if label == null:
		label = Label3D.new()
		label.name = "InfoLabel"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(label)
	label.position = Vector3(0, 2.75, 0)
	label.font_size = 22
	label.modulate = Color(1.0, 0.95, 0.7, 1.0)
	label.visible = near
	if near:
		if _is_crafter_role():
			label.text = "%s\n[Clic derecho] Hablar / Craftear" % get_role_description()
		else:
			label.text = "%s\n[Clic derecho] Hablar" % get_role_description()

func get_role_description() -> String:
	match npc_role:
		"herrero":
			return "Herrero: fabrica armas y herramientas de metal."
		"carpintero":
			return "Carpintero: fabrica madera, bloques y herramientas basicas."
		"granjero":
			return "Granjero: prepara comida, cuerda, cebo y utiles."
		"bruja":
			return "Bruja: pide carne de dragon para invocar algo..."
		_:
			if has_gift():
				return "Aldeano: parece que tiene un regalo para ti."
			return "Aldeano: descansa junto a la fogata."

func _is_crafter_role() -> bool:
	return npc_role in ["herrero", "carpintero", "granjero"]

func _random_encouragement() -> String:
	var msgs := [
		"Animo! La aldea sigue en pie gracias a ti.",
		"Descansa un poco junto al fuego.",
		"Hoy es un buen dia para explorar.",
		"No te rindas, aventurero.",
		"Si escuchas monstruos, mantente cerca de la luz.",
		"Buen trabajo! Sigue asi.",
		"La noche es dura, pero tu eres mas.",
		"Recuerda comer y cuidar tu vida."
	]
	return msgs[randi() % msgs.size()]

func interact(player: Node) -> void:
	if player == null:
		return
	# Animacion de interaccion (sin girar el NPC).
	_interact_anim_timer = 1.5
	_play_npc_anim(["Interact", "Interect", "Interaction", "Talk", "Wave", "Pickup", "interact", "Idle"])

	# Bruja: pide carne de dragon para invocar "La Cosa".
	if npc_role == "bruja":
		_handle_witch_interact(player)
		return

	# NPCs de aldea (no crafteo): regalo o mensaje random.
	if not _is_crafter_role():
		if has_gift() and player.has_method("add_item"):
			player.add_item(_gift_item, 1)
			_gift_given = true
			var msg := "Toma, te regalo esto: %s" % _gift_item
			if player.has_method("_show_message"):
				player._show_message("%s: %s" % [npc_name, msg])
			_update_label()
			_update_info_label(true)
			return
		var msg := _random_encouragement()
		if player.has_method("_show_message"):
			player._show_message("%s: %s" % [npc_name, msg])
		else:
			var hud := get_tree().get_first_node_in_group("hud")
			if hud != null and hud.has_method("show_message"):
				hud.show_message("%s: %s" % [npc_name, msg])
		var info := get_node_or_null("InfoLabel")
		if info != null and info is Label3D:
			info.text = msg
		return

	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	# Abrir crafteo filtrado por rol.
	if hud.has_method("open_crafting_for_role"):
		hud.open_crafting_for_role(npc_role, npc_name)
		return
	var panel := hud.get_node_or_null("CraftingPanel")
	if panel != null and panel.has_method("open_for_role"):
		panel.open_for_role(npc_role, npc_name)
	elif panel != null:
		panel.visible = true
		if panel.has_method("refresh_recipes"):
			panel.refresh_recipes()

func get_role() -> String:
	return npc_role



func _handle_witch_interact(player: Node) -> void:
	if player == null:
		return
	var has_meat := player.has_method("get_item_count") and int(player.get_item_count("carne_dragon")) > 0
	if not has_meat:
		var msg := "Traeme carne de dragon y invocare a La Cosa..."
		if player.has_method("_show_message"):
			player._show_message("%s: %s" % [npc_name, msg])
		var info := get_node_or_null("InfoLabel")
		if info != null and info is Label3D:
			info.text = msg
		return

	# Consumir carne y invocar.
	if player.has_method("add_item"):
		player.add_item("carne_dragon", -1)
	if player.has_method("_show_message"):
		player._show_message("%s: El ritual comienza... ¡aparecio La Cosa!" % npc_name)

	var scene: PackedScene = load("res://scenes/Enemy.tscn")
	if scene == null:
		return
	var boss := scene.instantiate()
	boss.set("enemy_type", "la_cosa")
	var pos := global_position + (-global_transform.basis.z * 3.0) + Vector3(0, 1.0, 0)
	boss.global_position = pos
	get_tree().current_scene.add_child(boss)
func _setup_npc_special() -> void:
	# Regalo aleatorio (baja probabilidad) para NPCs de aldea.
	if not _is_crafter_role() and npc_role != "bruja":
		if randf() < 0.20:
			var gifts := ["pico_madera", "hacha_madera", "pala_madera", "espada_madera", "arco", "pico_piedra", "hacha_piedra"]
			_gift_item = gifts[randi() % gifts.size()]

func get_gift_item() -> String:
	return _gift_item

func has_gift() -> bool:
	return _gift_item != "" and not _gift_given
func _play_npc_anim(anim_names: Array) -> void:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return
	for anim_name in anim_names:
		var resolved := _resolve_anim_name(_anim_player, String(anim_name))
		if resolved != "":
			if _anim_player.current_animation != resolved or not _anim_player.is_playing():
				_anim_player.play(resolved)
				var anim := _anim_player.get_animation(resolved)
				if anim != null:
					var n := String(anim_name).to_lower()
					if n.contains("idle") or n.contains("walk") or n.contains("run"):
						anim.loop_mode = Animation.LOOP_LINEAR
			return
	# Fallback: primera animación.
	var anims := _anim_player.get_animation_list()
	if anims.size() > 0:
		var fallback := String(anims[0])
		if _anim_player.current_animation != fallback or not _anim_player.is_playing():
			_anim_player.play(fallback)

func _resolve_anim_name(ap: AnimationPlayer, wanted: String) -> String:
	if wanted == "":
		return ""
	if ap.has_animation(wanted):
		return wanted
	var wanted_lower := wanted.to_lower()
	for a in ap.get_animation_list():
		var al := String(a).to_lower()
		if al == wanted_lower:
			return String(a)
	for a in ap.get_animation_list():
		var al := String(a).to_lower()
		if al.ends_with("/" + wanted_lower) or al.contains(wanted_lower):
			return String(a)
	return ""


func _find_nearby_enemy() -> Node3D:
	var best: Node3D = null
	var best_d := 22.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == null or not (e is Node3D):
			continue
		var n := e as Node3D
		if n.has_method("is_dead") and bool(n.is_dead()):
			continue
		var d := global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best

func _face_target(target_pos: Vector3) -> void:
	var dir := target_pos - global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	rotation.y = atan2(dir.x, dir.z)

func _ensure_bow() -> void:
	if _bow_node != null and is_instance_valid(_bow_node):
		return
	if not ResourceLoader.exists(NPC_BOW_MODEL_PATH):
		return
	var scene := load(NPC_BOW_MODEL_PATH) as PackedScene
	if scene == null:
		return
	_bow_node = scene.instantiate() as Node3D
	_bow_node.name = "NPCBow"
	add_child(_bow_node)
	# Posicion tipo "en mano" y tamano moderado.
	_bow_node.position = Vector3(0.28, 1.05, -0.35)
	# Mismo giro que el arco del jugador (arco: rot y = -90) para que
	# el arco no quede de espaldas respecto a la direccion de disparo.
	_bow_node.rotation_degrees = Vector3(0, -90, 0)
	_bow_node.scale = Vector3(0.35, 0.35, 0.35)
	_bow_node.visible = false

func _set_bow_visible(v: bool) -> void:
	_ensure_bow()
	if _bow_node != null and is_instance_valid(_bow_node):
		_bow_node.visible = v

func _shoot_enemy(target: Node3D) -> void:
	var arrow_script = load("res://scripts/arrow_projectile.gd")
	if arrow_script == null:
		return
	var arrow := Area3D.new()
	arrow.set_script(arrow_script)
	get_tree().current_scene.add_child(arrow)
	var origin := global_position + Vector3(0, 1.2, 0)
	var aim_pos := target.global_position + Vector3(0, 1.0, 0)
	var dir := (aim_pos - origin).normalized()
	if dir.length() < 0.001:
		dir = -global_transform.basis.z
	arrow.global_position = origin + dir * 0.8
	if arrow.has_method("setup"):
		arrow.setup(dir, 28.0, 12.0, self)
	_interact_anim_timer = 0.4
	_play_npc_anim(["Interact", "Attack", "Shoot", "Idle"])
func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
