extends CharacterBody3D

# Multiplayer.
var peer_id: int = 1
var player_name: String = "Jugador"
var is_local_player: bool = true
var is_dead: bool = false

# Montura actual (caballo domesticado o bote).
var mounted_on: Node3D = null
# Compatibilidad con sistemas antiguos que leen estas variables.
var mounted_boat: Node = null
var mounted_animal: Node3D = null
# Copia de seguridad del estado previo al montaje (para restaurarlo al bajar).
var _mount_saved_model_parent: Node = null
var _mount_saved_model_transform: Transform3D = Transform3D.IDENTITY
var _mount_saved_model_visible: bool = true
var _mount_saved_held_weapon_visible: bool = false
var _mount_saved_held_rod_visible: bool = false

# Arco.
var _bow_charging: bool = false
var _bow_charge_time: float = 0.0
const BOW_MAX_CHARGE: float = 1.2

# Inventario estilo Minecraft (36 slots: 0-8 hotbar, 9-35 mochila).
signal item_selected(index: int, item_id: String)
@export var pause_movement_when_inventory_open: bool = false
# Carga directa para no depender de la caché global de class_name del editor.
const INV = preload("res://scripts/inventory_system.gd")
var inv_system = INV.new()

# Controlador de jugador en primera persona + supervivencia básica.
# Maneja movimiento, cámara, stats (vida/hambre/stamina), inventario simple,
# comer, colocar antorchas, atacar y muerte/respawn.

# Velocidad de movimiento normal (m/s).
@export var speed: float = 5.0
# Velocidad al correr (m/s).
@export var run_speed: float = 8.0
# Fuerza de salto (velocidad vertical inicial).
@export var jump_velocity: float = 5.5
# Sensibilidad del ratón para mirar alrededor.
@export var mouse_sensitivity: float = 0.002

# Gravedad obtenida de la configuración del proyecto.
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

# Stats del jugador.
var health: float = 100.0
var max_health: float = 100.0
var hunger: float = 100.0
var max_hunger: float = 100.0
var stamina: float = 100.0
var max_stamina: float = 100.0

# Ritmos de consumo/regeneración.
@export var hunger_drain_per_second: float = 0.35
@export var stamina_drain_per_second: float = 18.0
@export var stamina_regen_per_second: float = 12.0
@export var starvation_damage_per_second: float = 2.0

# Combate básico.
@export var attack_damage: float = 20.0
@export var attack_range: float = 2.2
@export var attack_cooldown: float = 0.5
var _attack_timer: float = 0.0
var _attack_anim_timer: float = 0.0

# Inventario maestro (guarda cantidades de todos los objetos).
var inventory: Dictionary = {
	"bayas": 0,
	"hongos": 0,
	"carne_cruda": 0,
	"carne_cocida": 0,
	"antorcha": 3,
	"fibra": 4,
	"palo": 2,
	"cuerda": 0,
	"cana_pescar": 0,
	"hueso": 2,
	"trigo": 4,
	"zanahoria": 2,
}
# Hotbar visual (9 slots). Empieza vac?a: se llena al recoger objetos.
var hotbar_slots: Array[String] = ["", "", "", "", "", "", "", "", ""]
# Control del panel de inventario.
var _inventory_open: bool = false
var selected_slot: int = 0

# Información de peces capturados (id_item -> datos del pez).
var fish_info: Dictionary = {}

# Referencias.
@onready var camera: Camera3D = $Camera3D

# Indica si el jugador ya fue colocado sobre el terreno.
var _spawned: bool = false
var _spawn_wait_frames: int = 0
# Modo turbo (comando): doble velocidad, stamina infinita, saltos infinitos.
var cheat_turbo: bool = false
# Efecto simple bajo el agua (tinte azul).
var _underwater_overlay: ColorRect = null
var _is_underwater: bool = false
# Invulnerabilidad breve tras recibir daño.
var _hurt_timer: float = 0.0
# Cooldown para la animación de recibir daño.
var _hurt_anim_timer: float = 0.0
# Temporizador para rastro de caminata (polvo/agua).
var _trail_timer: float = 0.0

# Durabilidad de herramientas (item_id -> durabilidad restante).
var tool_durability: Dictionary = {}

# Modelo del jugador (con animaciones).
var player_model_path: String = "res://assets/characterMen/characterMen.glb"
var _player_model: Node3D = null

# C?mara 1ra/3ra persona.
var _third_person: bool = false
var _camera_first_person_pos := Vector3.ZERO
var _camera_third_person_pos := Vector3(0.0, 2.0, 3.4)

# Linterna.
var _flashlight: SpotLight3D = null
var _flashlight_fill: OmniLight3D = null # Halo tenue alrededor para que el suelo cercano no quede negro.
var _flashlight_model: Node3D = null
var _flashlight_enabled: bool = false
var _flashlight_manual_off: bool = false
var _flashlight_tween: Tween = null
const FLASHLIGHT_MODEL_PATH := "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/lantern.gltf"
# Configuración de la linterna (sin batería).
const FLASHLIGHT_ENERGY := 4.0
const FLASHLIGHT_FILL_ENERGY := 0.3

# Rig de linterna (contenedor para balanceo/sway).
var _flashlight_rig: Node3D = null
var _flashlight_rig_base_pos: Vector3 = Vector3.ZERO
var _flashlight_rig_base_rot: Vector3 = Vector3.ZERO
var _flashlight_bob_time: float = 0.0
var _flashlight_sway: Vector2 = Vector2.ZERO # x=pitch, y=yaw (radianes)
var _flashlight_mouse_delta: Vector2 = Vector2.ZERO
var _flashlight_kick_offset: Vector3 = Vector3.ZERO
var _flashlight_kick_rot: Vector3 = Vector3.ZERO
var _flashlight_shake_time: float = 0.0
var _flashlight_shake_strength: float = 0.0

# Modelo de caña de pescar en mano.
var _held_rod_model: Node3D = null
const FISHING_ROD_MODEL_PATH := "res://assets/FreshwaterAngler_LowPoly_v1.0/exports/glb/SM_Gear_FishingRod.glb"

# Modelo de arma equipada en mano.
var _held_weapon_model: Node3D = null
var _held_weapon_item: String = ""
const WEAPON_MODELS := {
	"espada": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Sword.fbx",
	"espada_grande": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Sword_Big.fbx",
	"daga": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Dagger.fbx",
	"lanza": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Spear.fbx",
	"arco": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Bow_Wooden.fbx",
	"hacha_madera": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/axe.gltf",
	"hacha_piedra": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/axe.gltf",
	"pico_madera": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
	"pico_piedra": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
	"pico_hierro": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
}


func _enter_tree() -> void:
	# Añadimos el jugador al grupo "player" para que otros sistemas lo localicen.
	add_to_group("player")

# Carga el modelo visual del jugador (si existe).
func _load_player_model() -> void:
	# Elegir modelo seg?n selecci?n (hombre/mujer).
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.has_method("get_player_model_path"):
		player_model_path = String(net.get_player_model_path())
	if not ResourceLoader.exists(player_model_path):
		return
	var scene: PackedScene = load(player_model_path)
	if scene == null:
		return
	_player_model = scene.instantiate()
	_player_model.name = "PlayerModel"
	add_child(_player_model)
	# Ajuste b?sico para vista primera persona/cuerpo.
	_player_model.position = Vector3(0, 0, 0)
	_player_model.scale = Vector3(1.0, 1.0, 1.0)
	_player_model.rotation_degrees.y = 180.0

	# Ocultar c?psula placeholder si existe.
	var mesh := get_node_or_null("MeshInstance3D")
	if mesh is MeshInstance3D:
		mesh.visible = false

	# Modelo en capa visual 2. En 1ra persona se oculta para no ver la cara dentro de la c?mara.
	_set_model_visual_layer(_player_model, 2)
	if camera != null:
		camera.set_cull_mask_value(2, true)
	# Ocultar cuerpo propio en 1ra persona; visible en 3ra o en jugadores remotos.
	_player_model.visible = _third_person or not is_local_player

	# Cargar y fusionar animación de salto (FBX separado).
	_merge_jump_animation()

	_play_player_anim(["Idle", "idle"]) 

# Carga la animación de salto desde un FBX separado y la añade al AnimationPlayer del modelo.
# El FBX (Mixamo) usa huesos/paths distintos al rig del personaje, así que se remapean tracks.
func _merge_jump_animation() -> void:
	if _player_model == null:
		return
	var ap := _find_anim_player(_player_model)
	if ap == null:
		return
	# Elegir archivo de salto según el modelo (hombre/mujer).
	var jump_path := "res://assets/characterMen/Jump.fbx"
	if player_model_path.to_lower().contains("woman"):
		jump_path = "res://assets/characterWoman/Jump.fbx"
	if not ResourceLoader.exists(jump_path):
		return
	var scene: PackedScene = load(jump_path)
	if scene == null:
		return
	var temp := scene.instantiate()
	var src_ap := _find_anim_player(temp)
	if src_ap == null:
		temp.free()
		return
	# Tomar la animación de salto (o la primera disponible).
	var anim_list := src_ap.get_animation_list()
	var chosen := ""
	for a in anim_list:
		var al := String(a).to_lower()
		if al.contains("jump"):
			chosen = String(a)
			break
	if chosen == "" and anim_list.size() > 0:
		chosen = String(anim_list[0])
	if chosen == "":
		temp.free()
		return
	var anim: Animation = src_ap.get_animation(chosen)
	if anim == null:
		temp.free()
		return
	var anim_copy := anim.duplicate(true) as Animation
	# El salto no debe quedar en loop.
	anim_copy.loop_mode = Animation.LOOP_NONE

	# Remapear tracks Mixamo -> rig del personaje (CharacterArmature).
	_retarget_mixamo_jump(anim_copy, ap)

	# Añadir a la librería por defecto del AnimationPlayer del personaje.
	var lib: AnimationLibrary = null
	if ap.has_animation_library(""):
		lib = ap.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		ap.add_animation_library("", lib)
	if lib.has_animation("Jump"):
		lib.remove_animation("Jump")
	lib.add_animation("Jump", anim_copy)
	temp.free()

# Remapea tracks de un anim Mixamo (mixamorig_*) al rig del personaje (KayKit/Quaternius).
func _retarget_mixamo_jump(anim: Animation, target_ap: AnimationPlayer) -> void:
	# Detectar ruta del skeleton destino desde una animación existente.
	var target_skel_path := "RootNode/CharacterArmature/Skeleton3D"
	var existing := target_ap.get_animation_list()
	if existing.size() > 0:
		var sample: Animation = target_ap.get_animation(existing[0])
		if sample != null and sample.get_track_count() > 0:
			var p := String(sample.track_get_path(0))
			var colon := p.find(":")
			if colon > 0:
				target_skel_path = p.substr(0, colon)

	# Mapa de huesos Mixamo -> huesos del rig objetivo.
	var bone_map := {
		"mixamorig_Hips": "Hips",
		"mixamorig_Spine": "Abdomen",
		"mixamorig_Spine1": "Torso",
		"mixamorig_Spine2": "Chest",
		"mixamorig_Neck": "Neck",
		"mixamorig_Head": "Head",
		"mixamorig_LeftShoulder": "Shoulder.L",
		"mixamorig_LeftArm": "UpperArm.L",
		"mixamorig_LeftForeArm": "LowerArm.L",
		"mixamorig_LeftHand": "Wrist.L",
		"mixamorig_RightShoulder": "Shoulder.R",
		"mixamorig_RightArm": "UpperArm.R",
		"mixamorig_RightForeArm": "LowerArm.R",
		"mixamorig_RightHand": "Wrist.R",
		"mixamorig_LeftUpLeg": "UpperLeg.L",
		"mixamorig_LeftLeg": "LowerLeg.L",
		"mixamorig_LeftFoot": "Foot.L",
		"mixamorig_RightUpLeg": "UpperLeg.R",
		"mixamorig_RightLeg": "LowerLeg.R",
		"mixamorig_RightFoot": "Foot.R",
		# Dedos (Mixamo: LeftHandThumb1 -> Thumb1.L)
		"mixamorig_LeftHandThumb1": "Thumb1.L",
		"mixamorig_LeftHandThumb2": "Thumb2.L",
		"mixamorig_LeftHandThumb3": "Thumb3.L",
		"mixamorig_LeftHandIndex1": "Index1.L",
		"mixamorig_LeftHandIndex2": "Index2.L",
		"mixamorig_LeftHandIndex3": "Index3.L",
		"mixamorig_LeftHandMiddle1": "Middle1.L",
		"mixamorig_LeftHandMiddle2": "Middle2.L",
		"mixamorig_LeftHandMiddle3": "Middle3.L",
		"mixamorig_LeftHandRing1": "Ring1.L",
		"mixamorig_LeftHandRing2": "Ring2.L",
		"mixamorig_LeftHandRing3": "Ring3.L",
		"mixamorig_LeftHandPinky1": "Pinky1.L",
		"mixamorig_LeftHandPinky2": "Pinky2.L",
		"mixamorig_LeftHandPinky3": "Pinky3.L",
		"mixamorig_RightHandThumb1": "Thumb1.R",
		"mixamorig_RightHandThumb2": "Thumb2.R",
		"mixamorig_RightHandThumb3": "Thumb3.R",
		"mixamorig_RightHandIndex1": "Index1.R",
		"mixamorig_RightHandIndex2": "Index2.R",
		"mixamorig_RightHandIndex3": "Index3.R",
		"mixamorig_RightHandMiddle1": "Middle1.R",
		"mixamorig_RightHandMiddle2": "Middle2.R",
		"mixamorig_RightHandMiddle3": "Middle3.R",
		"mixamorig_RightHandRing1": "Ring1.R",
		"mixamorig_RightHandRing2": "Ring2.R",
		"mixamorig_RightHandRing3": "Ring3.R",
		"mixamorig_RightHandPinky1": "Pinky1.R",
		"mixamorig_RightHandPinky2": "Pinky2.R",
		"mixamorig_RightHandPinky3": "Pinky3.R",
	}

	# Remapear o eliminar tracks que no encajan.
	var to_remove: Array[int] = []
	for i in range(anim.get_track_count()):
		var track_path := String(anim.track_get_path(i))
		var colon := track_path.find(":")
		if colon < 0:
			to_remove.append(i)
			continue
		var bone_name := track_path.substr(colon + 1)
		# Quitar tracks de posici?n (causan estiramiento entre rigs distintos).
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			to_remove.append(i)
			continue
		if bone_map.has(bone_name):
			var new_path := NodePath(target_skel_path + ":" + String(bone_map[bone_name]))
			anim.track_set_path(i, new_path)
		else:
			# Hueso sin equivalente (p.ej. ToeBase/Toe_End) -> quitar track.
			to_remove.append(i)

	# Eliminar tracks no mapeados (de atrás hacia adelante).
	to_remove.sort()
	to_remove.reverse()
	for idx in to_remove:
		anim.remove_track(idx)

# Actualiza animaci?n del jugador seg?n movimiento.
func _update_player_animation(direction: Vector3, wants_run: bool) -> void:
	if _player_model == null:
		return
	# Si esta muerto, no sobreescribir la animacion de muerte.
	if is_dead:
		return
	# Prioridad a animaci?n de ataque/golpe.
	if _attack_anim_timer > 0.0:
		_play_player_anim(["Punch", "Attack", "Melee", "Swing", "Hit", "punch", "attack"])
		return
	if not is_on_floor():
		_play_player_anim(["Jump", "jump", "Fall", "fall", "Idle", "idle"])
		return
	if direction != Vector3.ZERO:
		# Si la linterna est? encendida, usar animaci?n de correr con linterna.
		if _flashlight_enabled:
			_play_player_anim(["Run_Shoot", "run_shoot", "RunShoot", "Run", "run", "Walk", "walk"])
		elif wants_run:
			_play_player_anim(["Run", "run", "Running", "Sprint", "Walk", "walk", "Walking", "Idle"])
		else:
			_play_player_anim(["Walk", "walk", "Walking", "Run", "run", "Idle"])
	else:
		_play_player_anim(["Idle", "idle", "Idle_A", "Stand", "stand", "Walk", "walk"])

# Reproduce animaci?n del jugador (b?squeda flexible).
func _play_player_anim(anim_names: Array) -> void:
	if _player_model == null:
		return
	var ap := _find_anim_player(_player_model)
	if ap == null:
		return
	for anim_name in anim_names:
		var resolved := _resolve_anim_name_player(ap, String(anim_name))
		if resolved != "":
			if ap.current_animation != resolved:
				ap.play(resolved)
			return

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null

# Reproduce animacion de muerte una sola vez.
func _play_death_anim_once() -> void:
	if _player_model == null:
		return
	var ap := _find_anim_player(_player_model)
	if ap == null:
		return
	for anim_name in ["Death", "Die", "Dying", "Dead", "death", "die", "Death_A", "Defeat"]:
		var resolved := _resolve_anim_name_player(ap, anim_name)
		if resolved == "":
			continue
		# Forzar que no haga loop.
		var anim := ap.get_animation(resolved)
		if anim != null:
			anim.loop_mode = Animation.LOOP_NONE
		ap.play(resolved)
		return

func _resolve_anim_name_player(ap: AnimationPlayer, wanted: String) -> String:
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


# Pone el modelo en una capa visual espec?fica (para ocultarlo de la c?mara FPS).
func _set_model_visual_layer(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		node.layers = 0
		node.set_layer_mask_value(layer, true)
	for child in node.get_children():
		_set_model_visual_layer(child, layer)

# Alterna entre c?mara en primera y tercera persona.
func _is_first_person_only_item(item_id: String) -> bool:
	# Herramientas/armas (incluye arco, picos, hachas, palas, espadas, etc.)
	return ItemDatabase.is_tool_item(item_id)

func _toggle_camera_mode() -> void:
	# Montado se mantiene siempre la cámara de tercera persona.
	if mounted_on != null and is_instance_valid(mounted_on):
		_show_message("La cámara es de tercera persona mientras estás montado.")
		return
	# No permitir 3ra persona con herramientas/armas en mano.
	var selected := String(hotbar_slots[selected_slot])
	if not _third_person and _is_first_person_only_item(selected):
		_show_message("No puedes usar 3ra persona con herramientas o armas en la mano.")
		return
	_third_person = not _third_person
	# Ajustar posición de cámara.
	if _third_person:
		camera.position = _camera_third_person_pos
	else:
		camera.position = _camera_first_person_pos
	# Mostrar modelo del jugador solo en 3ra persona (en 1ra se ve la cara).
	if _player_model != null and is_instance_valid(_player_model):
		_player_model.visible = _third_person or not is_local_player
	# Mantener visibilidad de linterna/modelos.
	if _flashlight_model != null and is_instance_valid(_flashlight_model):
		_flashlight_model.visible = _flashlight_enabled and not _third_person
	if _flashlight_rig != null and is_instance_valid(_flashlight_rig):
		_flashlight_rig.visible = not _third_person
	# Ocultar arma/ca?a en 3? persona (evita que se vean como un palo frente a la c?mara).
	_update_held_rod_visibility()
	if _held_weapon_model != null and is_instance_valid(_held_weapon_model):
		_held_weapon_model.visible = not _third_person

func _ready() -> void:
	is_local_player = not multiplayer.has_multiplayer_peer() or is_multiplayer_authority()
	if is_local_player:
		add_to_group("player")
	else:
		add_to_group("remote_player")
	# Capturamos el ratón para controlar la cámara en primera persona.
	if is_local_player:
		var hud := get_tree().get_first_node_in_group("hud")
		var help_open := hud != null and hud.get("_help_panel") != null and (hud.get("_help_panel") as Control).visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if help_open else Input.MOUSE_MODE_CAPTURED
	_camera_first_person_pos = camera.position + Vector3(0.0, -0.05, -0.45)
	camera.position = _camera_first_person_pos
	_load_player_model()
	_setup_flashlight()
	_setup_held_rod()
	if is_local_player:
		_update_hud()
		_show_message("E/B: inventario | Clic izq: atacar/minar | Clic der: usar/colocar/comer | Q: soltar | F: linterna | F5: camara | Esc: pausa")
	else:
		if camera != null:
			camera.current = false

func setup_network_player(id: int) -> void:
	peer_id = id
	name = str(id)
	set_multiplayer_authority(id)
	is_local_player = not multiplayer.has_multiplayer_peer() or is_multiplayer_authority()
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.players.has(id):
		player_name = String(net.players[id].get("name", "Jugador"))
		# Cargar modelo según género del jugador remoto/local.
		var gender := String(net.players[id].get("gender", "hombre"))
		if gender == "mujer":
			player_model_path = "res://assets/characterWoman/characterWoman.glb"
		else:
			player_model_path = "res://assets/characterMen/characterMen.glb"
		_load_player_model()
	# Asegurar grupos.
	if is_local_player:
		if not is_in_group("player"):
			add_to_group("player")
		if is_in_group("remote_player"):
			remove_from_group("remote_player")
		if camera != null:
			camera.current = true
		_update_hud()
	else:
		if is_in_group("player"):
			remove_from_group("player")
		if not is_in_group("remote_player"):
			add_to_group("remote_player")
		if camera != null:
			camera.current = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return
	if is_dead:
		return
	# Consola/comandos (Enter para abrir/cerrar).
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			var hud := get_tree().get_first_node_in_group("hud")
			if hud != null and hud.has_method("toggle_console"):
				hud.toggle_console()
			return
		# Si consola abierta, ESC la cierra.
		if (event.keycode == KEY_ESCAPE):
			var hud2 := get_tree().get_first_node_in_group("hud")
			if hud2 != null and hud2.has_method("is_console_open") and hud2.is_console_open():
				hud2.toggle_console()
				return

	# Si la consola está abierta, no procesar controles de juego.
	var hudc := get_tree().get_first_node_in_group("hud")
	if hudc != null and hudc.has_method("is_console_open") and hudc.is_console_open():
		return

	# Selecci?n de hotbar con rueda del rat?n (opcional a teclas num?ricas).
	if event is InputEventMouseButton and event.pressed and not _inventory_open:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select_hotbar_slot((selected_slot - 1 + INV.HOTBAR_SIZE) % INV.HOTBAR_SIZE)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select_hotbar_slot((selected_slot + 1) % INV.HOTBAR_SIZE)
	# Rotación de cámara con movimiento del ratón.
	# Rotacion de camara con raton + captura de delta para sway de linterna.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Guardar delta de raton para inercia/sway de la linterna.
		_flashlight_mouse_delta += event.relative
		# Montado: giro normal.
		rotate_y(-event.relative.x * mouse_sensitivity)
		# Rotacion vertical de la camara (limitada).
		if camera != null:
			camera.rotate_x(-event.relative.y * mouse_sensitivity)
			camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))

		# ESC: cerrar crafteo/inventario / cancelar modo estructura / abrir-cerrar menú de pausa.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			var hud := get_tree().get_first_node_in_group("hud")
			# Si el panel de ayuda esta abierto, cerrarlo primero.
			if hud != null and hud.has_method("hide_help_dialog") and hud.get("_help_panel") != null and (hud.get("_help_panel") as Control).visible:
				hud.hide_help_dialog()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return
			# Cerrar panel de crafteo si está abierto.
			if hud != null:
				var cp := hud.get_node_or_null("CraftingPanel")
				if cp != null and cp.visible:
					if cp.has_method("close_panel"):
						cp.close_panel()
					else:
						cp.visible = false
					if not _inventory_open:
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					get_viewport().set_input_as_handled()
					return
			# Cerrar inventario si está abierto.
			if _inventory_open:
				_toggle_inventory()
				get_viewport().set_input_as_handled()
				return
			var sb := get_tree().get_first_node_in_group("structure_builder")
			if sb != null and bool(sb.get("active")):
				sb.active = false
				_show_message("Modo estructura cancelado.")
				get_viewport().set_input_as_handled()
				return
			# El menu de pausa lo maneja el HUD (tambien funciona cuando el juego esta pausado).
		# Alternar c?mara 1ra/3ra persona con F5.
		if event.keycode == KEY_F5:
			_toggle_camera_mode()

		# Linterna (F).
		if event.keycode == KEY_F:
			_toggle_flashlight_manual()

		# Ordenar mascota cercana: quedarse quieto / seguir (T).
		if event.keycode == KEY_T:
			_toggle_nearby_pet_command()

		# Liberar mascota domesticada cercana (Y).
		if event.keycode == KEY_Y:
			_release_nearby_pet()

		# Debug de chunks tipo Minecraft (F4).
		if event.keycode == KEY_F4:
			_toggle_chunk_debug()

		# Debug de aldeas (F10).
		if event.keycode == KEY_F10:
			_toggle_village_debug()

		# Abrir/cerrar inventario.
		if event.keycode == KEY_B:
			_toggle_inventory()

		# Soltar item (Q): hovered en inventario o seleccionado en HUD.
		if event.keycode == KEY_Q:
			if mounted_on != null and is_instance_valid(mounted_on):
				return
			drop_selected_or_hovered()
			return

	# Si el jugador hace clic en la ventana, recapturamos el ratón (si no hay UI abierta).
	if event is InputEventMouseButton:
		if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			var hud_ui := get_tree().get_first_node_in_group("hud")
			var crafting_open := false
			if hud_ui != null:
				var cp := hud_ui.get_node_or_null("CraftingPanel")
				crafting_open = cp != null and cp.visible
			if not _inventory_open and not crafting_open:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				return
			# Si hay UI abierta, no consumir el click aquí (dejar que UI lo reciba).
		if event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			# Clic izquierdo: si hay minijuego de pesca activo, intentar capturar.
			if event.button_index == MOUSE_BUTTON_LEFT:
				# Montado no se puede atacar ni usar herramientas.
				if mounted_on != null and is_instance_valid(mounted_on):
					return
				var fishing := get_tree().get_first_node_in_group("fishing_system")
				if fishing != null and fishing.has_method("is_bite_active") and fishing.is_bite_active():
					if fishing.has_method("try_reel"):
						fishing.try_reel()
					return
				_try_attack()
			# Clic derecho: interactuar NPC / arco carga / usar-colocar / desmontar.
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if mounted_on != null and is_instance_valid(mounted_on):
					if _can_use_bow_mounted():
						_start_bow_charge()
						return
					var ms := _mount_system()
					if ms != null:
						ms.dismount(self)
					return
				var nearby_npc := _find_nearby_npc()
				if nearby_npc != null:
					if nearby_npc.has_method("interact"):
						nearby_npc.interact(self)
					else:
						_open_npc_crafting(nearby_npc)
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					return
				var item_id: String = hotbar_slots[selected_slot]
				if item_id == "arco":
					_start_bow_charge()
					return
				_try_use_or_place()
		elif not event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			# Soltar clic derecho: disparar arco si estaba cargando.
			if event.button_index == MOUSE_BUTTON_RIGHT and _bow_charging:
				_release_bow_shot()
				return

# Permite usar el arco montado solo si se activó en MountSystem.
func _can_use_bow_mounted() -> bool:
	var ms := _mount_system()
	if ms == null or not bool(ms.get("allow_bow_while_mounted")):
		return false
	return String(hotbar_slots[selected_slot]) == "arco"

func _mount_system() -> Node:
	return get_node_or_null("/root/MountSystem")

# Cancela la carga del arco (usado al montar).
func cancel_bow_charge() -> void:
	_bow_charging = false
	_bow_charge_time = 0.0
	_reset_bow_draw_visual()

func _physics_process(delta: float) -> void:
	if not is_local_player:
		# Jugador remoto: no simular input local.
		return
	if is_dead:
		velocity = Vector3.ZERO
		return
	# Si consola abierta, no mover jugador.
	var hudc := get_tree().get_first_node_in_group("hud")
	if hudc != null and hudc.has_method("is_console_open") and hudc.is_console_open():
		velocity = Vector3.ZERO
		return

	# Montado (caballo o bote): la montura controla el movimiento,
	# el jugador solo sigue la posición del nodo Seat y actualiza su cámara.
	if mounted_on != null:
		if not is_instance_valid(mounted_on):
			mounted_on = null
			mounted_boat = null
			mounted_animal = null
		else:
			velocity = Vector3.ZERO
			_update_mounted_follow(delta)
			return
	# Antes de empezar, colocamos al jugador sobre el terreno cuando el chunk esté listo.
	if not _spawned:
		_try_spawn()
		# Mientras no haya spawn, no aplicamos gravedad para evitar caer al vacío.
		return

	# Seguridad: si cae al vacio, teletransportar a spawn seguro y recalcular.
	if global_position.y < -50.0:
		var fall_pos := global_position
		var fall_chunk := Vector2i(int(floor(fall_pos.x / 24.0)), int(floor(fall_pos.z / 24.0)))
		print("[Spawn] jugador cayo al vacio en pos=", fall_pos, " chunk=", fall_chunk, " - reubicando para respawn seguro")
		_spawned = false
		velocity = Vector3.ZERO
		var gm := get_tree().get_first_node_in_group("game_manager")
		if gm != null and "spawn_position" in gm:
			global_position = Vector3(float(gm.spawn_position.x), 120.0, float(gm.spawn_position.z))
		else:
			global_position = Vector3(8.0, 120.0, 8.0)
		return

	# Temporizadores.
	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _bow_charging:
		_bow_charge_time = minf(_bow_charge_time + delta, BOW_MAX_CHARGE)
		_update_bow_draw_visual()
	else:
		_reset_bow_draw_visual()
	if _attack_anim_timer > 0.0:
		_attack_anim_timer -= delta
	if _collision_debug_enabled:
		_collision_debug_timer -= delta
		if _collision_debug_timer <= 0.0:
			_collision_debug_timer = 2.0
			_show_collision_debug()
	if _hurt_timer > 0.0:
		_hurt_timer -= delta

	# Aplicar gravedad cuando no estamos en el suelo.
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Salto (montado, el salto lo gestiona el caballo en su propio script).
	# Permite saltar en suelo o en pared (para poder salir de hoyos/agua).
	var can_wall_jump := is_on_wall() and not is_on_floor()
	var can_jump := is_on_floor() or is_on_wall() or cheat_turbo
	if mounted_on == null and can_jump and Input.is_action_just_pressed("jump") and not (_inventory_open and pause_movement_when_inventory_open):
		var jump_v := jump_velocity
		# Si corre y se mueve, salta un poco mas alto.
		var move_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_pressed("run") and stamina > 0.0 and move_input != Vector2.ZERO:
			jump_v = jump_velocity * 1.25
		# En pared, dar un pequeno impulso hacia afuera para trepar mejor.
		if can_wall_jump:
			var wn := get_wall_normal()
			velocity.x = wn.x * 3.5
			velocity.z = wn.z * 3.5
		velocity.y = jump_v

	# Selección de hotbar (1-9).
	if not _inventory_open:
		_handle_hotbar_input()

	# E: cerrar crafteo / desmontar / montar montura cercana / inventario.
	if Input.is_action_just_pressed("inventory"):
		# Si el panel de crafteo ya está abierto, cerrarlo.
		var hud := get_tree().get_first_node_in_group("hud")
		var panel = hud.get_node_or_null("CraftingPanel") if hud != null else null
		if panel != null and panel.visible:
			if panel.has_method("close_panel"):
				panel.close_panel()
			else:
				panel.visible = false
			if not _inventory_open:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

		var ms := _mount_system()
		if mounted_on != null:
			if ms != null:
				ms.dismount(self)
			return
		if ms != null and ms.try_mount_nearest(self):
			return

		# E abre/cierra el inventario (B también). Crafteo: solo con NPCs (clic der).
		_toggle_inventory()
		return

	# Dirección de movimiento según entrada WASD.
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var any_move_pressed := Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right") or Input.is_action_pressed("move_forward") or Input.is_action_pressed("move_backward")
	var direction: Vector3 = Vector3.ZERO
	# Zona muerta mayor para evitar drift (mando/teclado fantasma) al montar.
	if any_move_pressed and input_dir.length() > 0.35:
		direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	# Opcional: pausar movimiento mientras el inventario está abierto.
	if _inventory_open and pause_movement_when_inventory_open:
		direction = Vector3.ZERO

	# Correr solo si hay stamina y hay movimiento.
	var wants_run: bool = Input.is_action_pressed("run") and direction != Vector3.ZERO and (stamina > 0.5 or cheat_turbo)
	var current_speed: float = run_speed if wants_run else speed
	if cheat_turbo:
		current_speed *= 2.0

	# Aplicamos movimiento horizontal.
	if direction != Vector3.ZERO:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		# Frenado suave cuando no hay entrada.
		velocity.x = move_toward(velocity.x, 0.0, speed)
		velocity.z = move_toward(velocity.z, 0.0, speed)

	# Actualizar hambre y stamina.
	_update_survival(delta, wants_run)

	_update_player_animation(direction, wants_run)
	_update_crosshair()
	move_and_slide()
	_spawn_walk_trail_vfx(delta, direction)
	_update_flashlight_rig(delta)
	_update_third_person_camera()
	_update_underwater_fx()
	_update_hud()

# Actualiza hambre, stamina y daño por hambre.
func _update_survival(delta: float, is_running: bool) -> void:
	# El hambre baja con el tiempo.
	hunger = maxf(hunger - hunger_drain_per_second * delta, 0.0)

	# Stamina: baja al correr, regenera al no correr.
	if cheat_turbo:
		stamina = max_stamina
	elif is_running:
		stamina = maxf(stamina - stamina_drain_per_second * delta, 0.0)
	else:
		stamina = minf(stamina + stamina_regen_per_second * delta, max_stamina)

	# Si el hambre llega a 0, el jugador recibe daño.
	if hunger <= 0.0:
		apply_damage(starvation_damage_per_second * delta)

# Gestiona selección de hotbar por teclas 1-9.
func _handle_hotbar_input() -> void:
	for i in range(INV.HOTBAR_SIZE):
		var action_name := "hotbar_%d" % (i + 1)
		if Input.is_action_just_pressed(action_name):
			_select_hotbar_slot(i)
			_show_message("Seleccionado: %s (%d)" % [_slot_display_name(hotbar_slots[selected_slot]), get_item_count(hotbar_slots[selected_slot])])

# Selecciona un slot del hotbar y notifica a la UI/modelos en mano.
func _select_hotbar_slot(index: int) -> void:
	selected_slot = clampi(index, 0, INV.HOTBAR_SIZE - 1)
	_bow_charging = false
	_bow_charge_time = 0.0
	_reset_bow_draw_visual()
	item_selected.emit(selected_slot, String(hotbar_slots[selected_slot]))
	_update_hud()
	_update_held_rod_visibility()

# Devuelve nombre legible de un item.
func _slot_display_name(item_id: String) -> String:
	if item_id == "":
		return "Vac?o"
	var db_name := ItemDatabase.get_item_name(item_id)
	if db_name != "" and db_name != item_id:
		return db_name
	match item_id:
		"bayas": return "Bayas"
		"hongos": return "Hongos"
		"carne_cruda": return "Carne cruda"
		"carne_cocida": return "Carne cocida"
		"antorcha": return "Antorcha"
		"fibra": return "Fibra"
		"palo": return "Palo"
		"cuerda": return "Cuerda"
		"cana_pescar": return "Caña de pescar"
		"hueso": return "Hueso"
		"trigo": return "Trigo"
		"zanahoria": return "Zanahoria"
		"madera": return "Madera"
		_:
			# Nombre de pez capturado.
			if fish_info.has(item_id):
				return String(fish_info[item_id].get("name", item_id))
			return item_id

# Ataque/minado básico (clic izquierdo).
func _try_attack() -> void:
	# Montado no se puede atacar ni minar.
	if mounted_on != null and is_instance_valid(mounted_on):
		return
	if _attack_timer > 0.0:
		return
	_attack_timer = attack_cooldown

	# Reproducir animación de golpe/puño.
	_attack_anim_timer = 0.45
	_play_player_anim(["Punch", "Attack", "Melee", "Swing", "Hit", "punch", "attack"])
	# Kick de linterna al atacar.
	_flashlight_kick(0.8)
	_flashlight_shake(0.008, 0.1)

	# Si apunta a un bloque colocado, romperlo.
	var placer := get_tree().get_first_node_in_group("block_placer")
	if placer != null and placer.has_method("try_break_target") and placer.try_break_target():
		return

	# Raycast desde la cámara hacia adelante.
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	# En 3ra persona la cámara está detrás del jugador, así que ampliamos alcance.
	var range := attack_range
	if _third_person:
		range = attack_range + camera.position.z + 1.0
		origin = global_position + Vector3(0, 1.2, 0)
	var end: Vector3 = origin + dir * range
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		# Fallback para cavar: si no golpea nada al frente, probar hacia abajo (suelo).
		var selected_tool_fallback := String(hotbar_slots[selected_slot])
		if ItemDatabase.is_pickaxe(selected_tool_fallback) or ItemDatabase.is_shovel(selected_tool_fallback):
			var down_query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), global_position + Vector3(0, -3.0, 0))
			down_query.exclude = [self]
			result = space.intersect_ray(down_query)
		if result.is_empty():
			_show_message("Golpe al aire")
			return

	var collider: Object = result.get("collider")
	if collider == null:
		return
	# Si golpea un cuerpo hijo (ej. antorcha), usar el padre con logica.
	if not collider.has_method("take_damage") and collider is Node:
		var p := (collider as Node).get_parent()
		if p != null and p.has_method("take_damage"):
			collider = p

	var selected_tool := String(hotbar_slots[selected_slot])
	var damage := attack_damage
	var used_tool := false

	if not collider.has_method("take_damage"):
		# Permitir cavar terreno con pico o pala.
		if ItemDatabase.is_pickaxe(selected_tool) or ItemDatabase.is_shovel(selected_tool):
			var cm := get_tree().get_first_node_in_group("chunk_manager")
			if cm != null and cm.has_method("dig_terrain"):
				var hit_pos: Vector3 = result.get("position", global_position)
				var dug := bool(cm.dig_terrain(hit_pos, 1, 2))
				if dug:
					_consume_tool_durability(selected_tool)
					_show_message("Cavaste el suelo")
				else:
					_show_message("No puedes cavar más aquí")
				return
		_show_message("Eso no se puede golpear")
		return

	# Enemigos/animales: combate normal.
	var is_enemy := collider is Node and ((collider as Node).is_in_group("enemy"))
	var is_animal := collider is Node and ((collider as Node).is_in_group("animal"))

	if is_enemy or is_animal:
		var tool_damage := ItemDatabase.get_tool_damage(selected_tool)
		if tool_damage > 0.0:
			damage = maxf(attack_damage, tool_damage * 6.0)
			used_tool = ItemDatabase.is_tool_item(selected_tool)
		collider.take_damage(damage, self)
		_show_message("Golpeaste al objetivo")
		# Mascotas lobo ayudan a atacar al mismo mob.
		if is_enemy and collider is Node3D:
			_command_tamed_wolves_attack(collider as Node3D)
	else:
		# Objetos del mundo: requieren herramienta.
		var is_wood := collider is Node and ((collider as Node).is_in_group("tree_node"))
		var is_mineral := collider is Node and ((collider as Node).is_in_group("mineral_node"))

		if is_wood:
			# Madera/troncos: hacha (o mano más lento).
			if ItemDatabase.is_axe(selected_tool):
				damage = attack_damage * ItemDatabase.get_mining_multiplier(selected_tool)
				used_tool = true
			elif ItemDatabase.is_pickaxe(selected_tool):
				damage = attack_damage * 0.8
				used_tool = true
			else:
				damage = attack_damage * 0.6
			collider.take_damage(damage, self)
			_show_message("Golpeaste la madera")
		elif is_mineral:
			# Minerales: requiere pico.
			if not ItemDatabase.is_pickaxe(selected_tool):
				_show_message("Necesitas un pico para picar este mineral.")
				return
			damage = attack_damage * ItemDatabase.get_mining_multiplier(selected_tool)
			used_tool = true
			collider.take_damage(damage, self)
			_show_message("Picaste el mineral")
		else:
			# Cualquier otro objeto con colision/danio: pico para romper.
			if ItemDatabase.is_pickaxe(selected_tool):
				damage = attack_damage * ItemDatabase.get_mining_multiplier(selected_tool)
				used_tool = true
			elif ItemDatabase.is_axe(selected_tool):
				damage = attack_damage * ItemDatabase.get_mining_multiplier(selected_tool) * 0.7
				used_tool = true
			else:
				# Permitir mano, pero lento.
				damage = attack_damage * 0.5
			collider.take_damage(damage, self)
			var skip_generic_msg := collider is Node and ((collider as Node).is_in_group("crop") or (collider as Node).is_in_group("torch"))
			if not skip_generic_msg:
				_show_message("Golpeaste el objeto")

	# Gastar durabilidad de herramienta usada.
	if used_tool:
		_consume_tool_durability(selected_tool)

# Ordena a lobos domesticados ayudar a atacar un objetivo.
func _command_tamed_wolves_attack(target: Node3D) -> void:
	for pet in get_tree().get_nodes_in_group("pet"):
		if pet == null or not is_instance_valid(pet):
			continue
		if pet.has_method("command_attack_target"):
			pet.command_attack_target(target)

# Alterna orden de mascota domesticada cercana (quedarse quieto / seguir).
func _toggle_nearby_pet_command() -> void:
	var nearest: Node = null
	var nearest_dist := 6.0
	for pet in get_tree().get_nodes_in_group("pet"):
		if pet == null or not is_instance_valid(pet) or not (pet is Node3D):
			continue
		var d := global_position.distance_to((pet as Node3D).global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = pet
	if nearest == null:
		_show_message("No hay mascota domesticada cerca (acércate y pulsa T).")
		return
	if nearest.has_method("toggle_wait_command"):
		var msg := String(nearest.toggle_wait_command())
		if msg != "":
			_show_message(msg)

# Libera una mascota domesticada cercana (vuelve a salvaje).
func _release_nearby_pet() -> void:
	var nearest: Node = null
	var nearest_dist := 6.0
	for pet in get_tree().get_nodes_in_group("pet"):
		if pet == null or not is_instance_valid(pet) or not (pet is Node3D):
			continue
		var d := global_position.distance_to((pet as Node3D).global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = pet
	if nearest == null:
		_show_message("No hay mascota domesticada cerca para liberar.")
		return
	# Si estás montado en esa mascota, bajar primero.
	if mounted_animal == nearest:
		_dismount()
	if nearest.has_method("release_pet"):
		var msg := String(nearest.release_pet())
		if msg != "":
			_show_message(msg)

# Consume durabilidad de una herramienta (metadata del slot) y sincroniza por red.
func _consume_tool_durability(item_id: String) -> void:
	var max_dur := ItemDatabase.get_durability(item_id)
	if max_dur <= 0:
		return
	var idx := inv_system.find_item(item_id)
	if idx == -1:
		return
	var before := inv_system.get_save_data()
	var broke := inv_system.consume_durability(item_id, 1)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	if broke:
		_show_message("%s se rompió." % _slot_display_name(item_id))
	_update_hud()

# Usa item / coloca / interactúa (clic derecho).
func _try_use_or_place() -> void:
	# Si ya está montado, bajar.
	if mounted_on != null and is_instance_valid(mounted_on):
		var ms_d := _mount_system()
		if ms_d != null:
			ms_d.dismount(self)
		return

	# Montar caballo domesticado o bote cercano (usa las validaciones del gestor).
	var ms := _mount_system()
	if ms != null and ms.try_mount_nearest(self):
		return

	# Interactuar con una fogata cercana.
	var campfire := _find_nearby_campfire()
	if campfire != null and campfire.has_method("interact"):
		campfire.interact(self)
		return

	var item_id: String = hotbar_slots[selected_slot]

	# Modo construcción rápida: confirmar estructura.
	var sb := get_tree().get_first_node_in_group("structure_builder")
	if sb != null and bool(sb.get("active")):
		if sb.has_method("confirm_build"):
			sb.confirm_build()
		return

	# Si el item seleccionado es un bloque construible, colocarlo.
	var placer := get_tree().get_first_node_in_group("block_placer")
	if placer != null and placer.has_method("is_buildable_item") and placer.is_buildable_item(item_id):
		if placer.has_method("try_place_selected"):
			placer.try_place_selected()
		return

	# Si el item seleccionado es un bote, colocarlo en el agua.
	if item_id == "bote":
		_try_place_boat()
		return

	# Si el item seleccionado es caña de pescar, iniciar pesca.
	if item_id == "cana_pescar":
		_try_start_fishing()
		return

	# Si el item seleccionado es antorcha, la colocamos.
	if item_id == "antorcha":
		_place_torch()
		return

	# Azada: labrar tierra.
	if ItemDatabase.is_hoe(item_id):
		_try_hoe_till()
		return

	# Semillas: plantar en tierra labrada.
	if ItemDatabase.is_seed(item_id):
		_try_plant_seed(item_id)
		return

	# Comer comida con clic derecho (ya que E abre crafteo).
	if item_id == "bayas" or item_id == "hongos" or item_id == "carne_cocida" or item_id == "carne_cruda" or item_id == "zanahoria" or item_id == "carne_dragon" or item_id.begins_with("pez_") or item_id == "pez":
		_try_consume_selected()
		return

	_show_message("Nada que hacer con %s (clic der)" % _slot_display_name(item_id))

# Intenta consumir el item seleccionado (comida) o craftear.
func _try_consume_selected() -> void:
	var item_id: String = hotbar_slots[selected_slot]

	# Crafteo por selección (cuerda/caña).
	if item_id == "cuerda" or item_id == "cana_pescar":
		_try_craft_selected(item_id)
		_update_hud()
		return

	if get_item_count(item_id) <= 0:
		# Mensaje útil para crafteo.
		if item_id == "cuerda":
			_show_message("Sin cuerda. Consigue fibra y pulsa E para craftear (2 fibra = 1 cuerda).")
		elif item_id == "cana_pescar":
			_show_message("Sin caña. Pulsa E para craftear (2 palos + 2 cuerdas).")
		else:
			_show_message("No tienes %s" % _slot_display_name(item_id))
		return

	# Solo alimentos.
	var is_fish_food := item_id.begins_with("pez_") or item_id == "pez"
	if not (item_id == "bayas" or item_id == "hongos" or item_id == "carne_cocida" or item_id == "carne_cruda" or item_id == "zanahoria" or item_id == "carne_dragon" or is_fish_food):
		_show_message("No puedes comer eso.")
		return

	if item_id == "bayas":
		health = minf(health + 10.0, max_health)
		hunger = minf(hunger + 20.0, max_hunger)
		add_item("bayas", -1)
		_show_message("Comiste bayas (+vida +hambre)")
	elif item_id == "hongos":
		health = minf(health + 6.0, max_health)
		hunger = minf(hunger + 12.0, max_hunger)
		add_item("hongos", -1)
		_show_message("Comiste hongos (+vida +hambre)")
	elif item_id == "carne_cocida":
		health = minf(health + 20.0, max_health)
		hunger = minf(hunger + 35.0, max_hunger)
		add_item("carne_cocida", -1)
		_show_message("Comiste carne cocida (+vida +hambre)")
	elif item_id == "carne_cruda":
		health = minf(health + 5.0, max_health)
		hunger = minf(hunger + 10.0, max_hunger)
		add_item("carne_cruda", -1)
		_show_message("Comiste carne cruda (+poca vida/hambre)")
	elif item_id == "zanahoria":
		health = minf(health + 4.0, max_health)
		hunger = minf(hunger + 15.0, max_hunger)
		add_item("zanahoria", -1)
		_show_message("Comiste zanahoria (+hambre)")
	elif item_id == "carne_dragon":
		health = max_health
		hunger = max_hunger
		add_item("carne_dragon", -1)
		_show_message("Comiste carne de dragón (vida y hambre al máximo)")
	elif item_id.begins_with("pez_") or item_id == "pez":
		health = minf(health + 8.0, max_health)
		hunger = minf(hunger + 20.0, max_hunger)
		add_item(item_id, -1)
		_show_message("Comiste pescado (+vida +hambre)")

	_update_hud()

# Labra tierra con azada para crear tierra_furrow.
func _try_hoe_till() -> void:
	var selected_tool := String(hotbar_slots[selected_slot])
	if not ItemDatabase.is_hoe(selected_tool):
		return
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var end: Vector3 = origin + dir * 6.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		_show_message("Apunta al suelo para labrar")
		return
	var collider: Object = result.get("collider")
	var normal: Vector3 = result.get("normal", Vector3.UP)
	if normal.y < 0.5:
		_show_message("Solo puedes labrar en el suelo")
		return
	# No labrar agua.
	var hit_pos: Vector3 = result.get("position", global_position)
	if hit_pos.y <= float(WorldGenerator.SEA_LEVEL) + 0.2:
		_show_message("No puedes labrar bajo el agua")
		return
	# Si ya es un bloque de tierra labrada, no hacer nada.
	if collider is Node and (collider as Node).is_in_group("build_block"):
		var bid := ""
		if (collider as Node).has_meta("block_item_id"):
			bid = String((collider as Node).get_meta("block_item_id"))
		if bid == "tierra_furrow":
			_show_message("La tierra ya esta labrada")
			return
		# Convertir bloque de pasto/tierra colocado? solo si es tierra.
	# Colocar bloque de tierra labrada encima del terreno.
	var place_pos := _grid_snap_place_pos(hit_pos, normal)
	if not _can_place_furrow(place_pos):
		# Si ya hay algo, intentar un poco mas arriba.
		place_pos.y += 1.0
		if not _can_place_furrow(place_pos):
			_show_message("No hay espacio para labrar aqui")
			return
	_spawn_furrow_block(place_pos)
	_consume_tool_durability(selected_tool)
	_show_message("Tierra labrada")

func _grid_snap_place_pos(point: Vector3, normal: Vector3) -> Vector3:
	var grid := 1.0
	var raw := point + normal * (grid * 0.5)
	return Vector3(roundf(raw.x / grid) * grid, roundf(raw.y / grid) * grid, roundf(raw.z / grid) * grid)

func _can_place_furrow(pos: Vector3) -> bool:
	# Evitar solapar con bloques de construccion.
	for b in get_tree().get_nodes_in_group("build_block"):
		if b is Node3D and (b as Node3D).global_position.distance_to(pos) < 0.45:
			return false
	# Evitar dentro del jugador.
	var pmin := global_position + Vector3(-0.4, 0.0, -0.4)
	var pmax := global_position + Vector3(0.4, 1.8, 0.4)
	var bmin := pos - Vector3(0.5, 0.5, 0.5)
	var bmax := pos + Vector3(0.5, 0.5, 0.5)
	if not (pmin.x <= bmax.x and pmax.x >= bmin.x and pmin.y <= bmax.y and pmax.y >= bmin.y and pmin.z <= bmax.z and pmax.z >= bmin.z):
		return true
	return false

func _spawn_furrow_block(pos: Vector3) -> void:
	var block := StaticBody3D.new()
	block.add_to_group("build_block")
	block.add_to_group("farm_soil")
	block.set_meta("block_item_id", "tierra_furrow")
	block.name = "TierraFurrow"
	block.global_position = pos

	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	mesh_instance.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.24, 0.12, 1.0)
	mat.roughness = 1.0
	mesh_instance.material_override = mat
	block.add_child(mesh_instance)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 1.0, 1.0)
	col.shape = shape
	block.add_child(col)
	get_tree().current_scene.add_child(block)

# Planta semilla en tierra labrada.
func _try_plant_seed(seed_id: String) -> void:
	if get_item_count(seed_id) <= 0:
		_show_message("No tienes semillas")
		return
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var end: Vector3 = origin + dir * 6.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		_show_message("Apunta a tierra labrada para sembrar")
		return
	var collider: Object = result.get("collider")
	var soil_node: Node = null
	if collider is Node:
		var n := collider as Node
		if n.is_in_group("build_block") and String(n.get_meta("block_item_id", "")) == "tierra_furrow":
			soil_node = n
		elif n.get_parent() != null and (n.get_parent() as Node).is_in_group("build_block") and String((n.get_parent() as Node).get_meta("block_item_id", "")) == "tierra_furrow":
			soil_node = n.get_parent()
	if soil_node == null:
		_show_message("Solo puedes sembrar en tierra labrada")
		return
	var soil_pos := (soil_node as Node3D).global_position
	# Evitar plantar dos cultivos en el mismo bloque.
	for c in get_tree().get_nodes_in_group("crop"):
		if c is Node3D and (c as Node3D).global_position.distance_to(soil_pos + Vector3(0, 0.5, 0)) < 0.4:
			_show_message("Ya hay un cultivo aqui")
			return
	var crop_scene: PackedScene = load("res://scenes/Crop.tscn")
	if crop_scene == null:
		_show_message("No se pudo cargar cultivo")
		return
	var crop := crop_scene.instantiate()
	crop.set("crop_type", "trigo" if seed_id == "semilla_trigo" else "zanahoria")
	(crop as Node3D).global_position = soil_pos + Vector3(0, 0.5, 0)
	get_tree().current_scene.add_child(crop)
	add_item(seed_id, -1)
	_show_message("Semilla plantada")

# Coloca una antorcha frente al jugador.
func _place_torch() -> void:
	if get_item_count("antorcha") <= 0:
		_show_message("No tienes antorchas")
		return

	# Raycast para encontrar superficie.
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var end: Vector3 = origin + dir * 5.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		_show_message("Apunta a una superficie para colocar la antorcha")
		return

	var pos: Vector3 = result.get("position") + Vector3(0, 0.1, 0)
	var torch_scene: PackedScene = load("res://scenes/Torch.tscn")
	if torch_scene == null:
		_show_message("No se pudo cargar la antorcha")
		return
	var torch := torch_scene.instantiate()
	torch.global_position = pos
	get_tree().current_scene.add_child(torch)
	add_item("antorcha", -1)
	_show_message("Antorcha colocada")

	# Registrar en GameManager para bloquear spawns.
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("register_torch"):
		gm.register_torch(pos)

# Comprueba si hay un animal salvaje cercano compatible con la comida.
func _has_tame_target_nearby(food_id: String) -> bool:
	for a in get_tree().get_nodes_in_group("animal"):
		if a == null or not is_instance_valid(a):
			continue
		if not (a is Node3D):
			continue
		if bool(a.get("is_tamed")):
			continue
		if String(a.get("tame_food")) != food_id:
			continue
		if global_position.distance_to(a.global_position) <= 5.0:
			return true
	return false

# Busca una fogata cercana para interactuar.
func _find_nearby_campfire() -> Node:
	var campfires := get_tree().get_nodes_in_group("campfire")
	for c in campfires:
		if c is Node3D and global_position.distance_to(c.global_position) < 3.0:
			return c
	return null

# Aplica daño al jugador.
# Alias para compatibilidad con enemigos/proyectiles.
func take_damage(amount: float, _attacker: Node = null) -> void:
	apply_damage(amount)

func apply_damage(amount: float) -> void:
	if amount <= 0.0:
		return
	if _hurt_timer > 0.0:
		return
	# Montado: por defecto recibe el daño la montura (y si muere, baja con daño leve).
	var ms := _mount_system()
	if ms != null:
		amount = float(ms.redirect_player_damage(self, amount))
	if amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_hurt_timer = 0.25
	# Animación de recibir daño (con cooldown para no repetir).
	if _hurt_anim_timer <= 0.0:
		_hurt_anim_timer = 0.4
		_play_player_anim(["Hurt", "Hurt", "Damage", "Hurt"])
	# Efecto visual de daño (partículas + flash en HUD).
	# Shake de linterna al recibir da�o.
	_flashlight_shake(0.02, 0.15)
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_damage"):
		vfx.spawn_damage(global_position + Vector3(0, 1.0, 0), Color(0.95, 0.15, 0.15, 1.0))
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("flash_damage"):
		hud.flash_damage()
	_update_hud()
	if health <= 0.0:
		_die()

# Cura al jugador.
func heal(amount: float) -> void:
	health = minf(health + amount, max_health)
	_update_hud()

# Mata al jugador y aplica respawn.
func _die() -> void:
	if is_dead:
		return
	is_dead = true
	velocity = Vector3.ZERO
	# Animacion de muerte (una sola vez).
	_play_death_anim_once()
	# Si estaba montado, bajar de forma segura antes de morir.
	var ms := _mount_system()
	if ms != null and mounted_on != null:
		ms.dismount(self)
	_show_message("Has muerto.")
	_drop_all_inventory()
	# Mostrar pantalla de GAME OVER.
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_game_over"):
		hud.show_game_over()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# Suelta los 36 slots como pickups con velocidad de lanzamiento.
func _drop_all_inventory() -> void:
	var pickup_scene: PackedScene = load("res://scenes/Pickup.tscn")
	if pickup_scene == null:
		return
	for i in range(INV.SLOT_COUNT):
		var s := inv_system.get_slot(i)
		var id := String(s.get("item_id", ""))
		var count := int(s.get("cantidad", 0))
		if id == "" or count <= 0:
			continue
		var angle := randf() * TAU
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var pickup := pickup_scene.instantiate()
		(pickup as Node3D).global_position = global_position + dir * randf_range(0.8, 2.2) + Vector3(0, 0.8, 0)
		pickup.set("item_id", id)
		pickup.set("amount", count)
		pickup.set("metadata", (s.get("metadata", {}) as Dictionary).duplicate(true))
		pickup.set("throw_velocity", dir * randf_range(2.0, 4.5) + Vector3(0, 4.0, 0))
		get_tree().current_scene.add_child(pickup)
	inv_system.clear()
	_sync_legacy_inventory()
	_update_hud()

# Llamado por HUD (botón Reaparecer).
func respawn_player() -> void:
	# Por si quedó alguna referencia de montura, limpiarla.
	var ms := _mount_system()
	if ms != null and mounted_on != null:
		ms.dismount(self)
	mounted_on = null
	mounted_boat = null
	mounted_animal = null
	# Al morir los items se sueltan al suelo; aqui solo limpiamos restos.
	inv_system.clear()
	tool_durability.clear()
	fish_info.clear()
	_sync_legacy_inventory()

	# Restaura stats bǭsicos.
	health = max_health
	hunger = max_hunger * 0.7
	stamina = max_stamina

	# Respawn en punto inicial.
	var gm := get_tree().get_first_node_in_group("game_manager")
	var spawn_pos := Vector3(8, 40, 8)
	if gm != null and "spawn_position" in gm:
		spawn_pos = gm.spawn_position
	global_position = spawn_pos
	velocity = Vector3.ZERO
	_spawned = false # Forzar recolocacion segura sobre terreno.
	is_dead = false
	_update_hud()

# Anade/quita items en los 36 slots. Devuelve el sobrante que no cupo.
# Cantidad negativa quita items (compatibilidad con crafteo/consumo existente).
func add_item(item_id: String, amount: int, metadata: Dictionary = {}) -> int:
	if item_id == "" or amount == 0:
		return 0
	var before := inv_system.get_save_data()
	var sobrante := 0
	var applied := 0
	if amount > 0:
		sobrante = inv_system.add_item(item_id, amount, metadata)
		applied = amount - sobrante
		if sobrante > 0:
			_show_message("Inventario lleno para %s (sobraron %d)." % [_slot_display_name(item_id), sobrante])
	else:
		applied = inv_system.remove_item(item_id, -amount)
	_broadcast_changed_slots(before, false)
	_sync_legacy_inventory()
	# Sincronizacion ENet: una sola llamada segun la operacion.
	if multiplayer.has_multiplayer_peer() and is_local_player and is_multiplayer_authority():
		if amount > 0 and applied > 0:
			item_added.rpc(item_id, applied, metadata)
		elif amount < 0 and applied > 0:
			item_removed.rpc(item_id, applied)
	_update_hud()
	return sobrante

# Sincroniza las vistas legacy (inventory, hotbar_slots, tool_durability) con inv_system.
func _sync_legacy_inventory() -> void:
	inventory.clear()
	tool_durability.clear()
	for i in range(INV.HOTBAR_SIZE):
		hotbar_slots[i] = String(inv_system.get_slot(i).get("item_id", ""))
	for s in inv_system.slots:
		var id := String(s.get("item_id", ""))
		var count := int(s.get("cantidad", 0))
		if id == "" or count <= 0:
			continue
		inventory[id] = int(inventory.get(id, 0)) + count
		var meta: Dictionary = s.get("metadata", {})
		if meta.has("durabilidad") and not tool_durability.has(id):
			tool_durability[id] = int(meta["durabilidad"])

# Emite RPC slot_changed solo para los slots que cambiaron.
func _broadcast_changed_slots(before: Array, do_rpc: bool = true) -> void:
	if not do_rpc or not multiplayer.has_multiplayer_peer() or not is_local_player or not is_multiplayer_authority():
		return
	var after := inv_system.get_save_data()
	for i in range(INV.SLOT_COUNT):
		if i < before.size() and before[i] == after[i]:
			continue
		var s: Dictionary = after[i]
		slot_changed.rpc(i, String(s.get("item_id", "")), int(s.get("cantidad", 0)), s.get("metadata", {}))

# RPC ENet base para sincronizar inventario local/remoto.
@rpc("authority", "call_remote", "reliable")
func item_added(item_id: String, cantidad: int, metadata: Dictionary = {}) -> void:
	inv_system.add_item(item_id, cantidad, metadata)
	_sync_legacy_inventory()
	_update_hud()

@rpc("authority", "call_remote", "reliable")
func item_removed(item_id: String, cantidad: int) -> void:
	inv_system.remove_item(item_id, cantidad)
	_sync_legacy_inventory()
	_update_hud()

@rpc("authority", "call_remote", "reliable")
func slot_changed(index: int, item_id: String, cantidad: int, metadata: Dictionary) -> void:
	inv_system.set_slot(index, {"item_id": item_id, "cantidad": cantidad, "metadata": metadata})
	_sync_legacy_inventory()
	_update_hud()

# Devuelve la cantidad de un item.
func get_item_count(item_id: String) -> int:
	return inv_system.count_item(item_id)

# Actualiza el color de la mira si hay objetivo en rango.
func _update_crosshair() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null or not hud.has_method("set_crosshair_target"):
		return
	var in_range := false

	# Raycast desde la c?mara hacia adelante.
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var range := attack_range
	if _third_person:
		range = attack_range + camera.position.z + 1.0
		origin = global_position + Vector3(0, 1.2, 0)
	var end: Vector3 = origin + dir * range
	var world := get_world_3d()
	if world == null:
		hud.set_crosshair_target(false)
		return
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		hud.set_crosshair_target(false)
		return

	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	if not result.is_empty():
		var collider: Object = result.get("collider")
		if collider != null and collider.has_method("take_damage"):
			in_range = true

	hud.set_crosshair_target(in_range)

# Abre/cierra el panel de crafteo (E).
func _toggle_crafting_ui() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	var panel := hud.get_node_or_null("CraftingPanel")
	if panel == null:
		return
	var opened := false
	if panel.has_method("toggle_panel"):
		opened = panel.toggle_panel()
	else:
		panel.visible = not panel.visible
		opened = panel.visible
	if opened and panel.has_method("refresh_recipes"):
		panel.refresh_recipes()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED

# Abre/cierra el inventario (E / B).
func _toggle_inventory() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null or not hud.has_method("toggle_inventory"):
		return
	_bow_charging = false
	_inventory_open = hud.toggle_inventory()
	# Mostrar mouse al abrir inventario.
	if _inventory_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Compatibilidad: mueve un item de la mochila al hotbar usando el sistema de 36 slots.
func equip_item_to_hotbar(item_id: String) -> void:
	var src := inv_system.find_item(item_id)
	if src == -1:
		_show_message("No tienes ese item.")
		return
	var before := inv_system.get_save_data()
	var dst := -1
	# Si ya esta en hotbar, seleccionarlo.
	for i in range(INV.HOTBAR_SIZE):
		if String(inv_system.get_slot(i).get("item_id", "")) == item_id:
			_select_hotbar_slot(i)
			return
		if String(inv_system.get_slot(i).get("item_id", "")) == "":
			if dst == -1:
				dst = i
	if dst == -1:
		dst = selected_slot
	inv_system.move_stack(src, dst)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_select_hotbar_slot(dst)

# Compatibilidad: saca un item del hotbar a la mochila.
func unequip_item_from_hotbar(item_id: String) -> void:
	var src := inv_system.find_item(item_id)
	if src == -1 or src >= INV.HOTBAR_SIZE:
		return
	var before := inv_system.get_save_data()
	inv_system.quick_move(src)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_update_hud()

# Compatibilidad: coloca item en un slot concreto del hotbar.
func equip_item_to_hotbar_slot(item_id: String, slot_index: int) -> void:
	if slot_index < 0 or slot_index >= INV.HOTBAR_SIZE:
		equip_item_to_hotbar(item_id)
		return
	var src := inv_system.find_item(item_id)
	if src == -1:
		return
	var before := inv_system.get_save_data()
	if src != slot_index:
		inv_system.move_stack(src, slot_index)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_select_hotbar_slot(slot_index)

# Compatibilidad: intercambia dos slots del hotbar.
func move_hotbar_slot(from_idx: int, to_idx: int) -> void:
	if from_idx < 0 or from_idx >= INV.HOTBAR_SIZE or to_idx < 0 or to_idx >= INV.HOTBAR_SIZE:
		return
	var before := inv_system.get_save_data()
	inv_system.swap_slots(from_idx, to_idx)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_select_hotbar_slot(to_idx)

# Compatibilidad: vacia un slot del hotbar moviendolo a la mochila.
func unequip_hotbar_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= INV.HOTBAR_SIZE:
		return
	var before := inv_system.get_save_data()
	inv_system.quick_move(slot_index)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_update_hud()

# Efecto visual simple cuando la camara se sumerge bajo el agua.
func _update_underwater_fx() -> void:
	if camera == null:
		return
	var sea := float(WorldGenerator.SEA_LEVEL) + 0.12
	var under := camera.global_position.y < sea
	if under == _is_underwater and _underwater_overlay != null:
		return
	_is_underwater = under
	if _underwater_overlay == null:
		var hud := get_tree().get_first_node_in_group("hud")
		if hud == null:
			return
		_underwater_overlay = ColorRect.new()
		_underwater_overlay.name = "UnderwaterOverlay"
		_underwater_overlay.color = Color(0.05, 0.25, 0.45, 0.28)
		_underwater_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_underwater_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_underwater_overlay.visible = false
		hud.add_child(_underwater_overlay)
		# Poner debajo de men?s pero sobre el mundo.
		hud.move_child(_underwater_overlay, 0)
	_underwater_overlay.visible = _is_underwater

func _update_hud() -> void:
	_update_held_rod_visibility()
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	if hud.has_method("update_stats"):
		hud.update_stats(health, hunger, stamina)
	if hud.has_method("update_hotbar"):
		hud.update_hotbar(hotbar_slots, selected_slot, inventory)
	if hud.has_method("update_inventory"):
		hud.update_inventory(inventory, hotbar_slots)
	if hud.has_method("update_info"):
		hud.update_info("")

# Suelta unidades de un item al suelo conservando su metadata.
func drop_item(item_id: String, amount: int = 1) -> void:
	if item_id == "" or amount <= 0:
		return
	var idx := inv_system.find_item(item_id)
	if idx == -1:
		return
	drop_from_slot(idx, amount)

# Suelta unidades de un slot concreto como Pickup con velocidad hacia adelante.
func drop_from_slot(index: int, amount: int = 1) -> void:
	if index < 0 or index >= INV.SLOT_COUNT or amount <= 0:
		return
	var s := inv_system.get_slot(index)
	var id := String(s.get("item_id", ""))
	if id == "":
		return
	var to_drop := mini(amount, int(s.get("cantidad", 0)))
	if to_drop <= 0:
		return
	var before := inv_system.get_save_data()
	var taken := inv_system.remove_from_slot(index, to_drop)
	_broadcast_changed_slots(before)
	_sync_legacy_inventory()
	_update_hud()

	_spawn_thrown_pickup(taken)
	_show_message("Soltaste %s x%d" % [_slot_display_name(id), to_drop])

# Crea un Pickup lanzado hacia adelante.
func _spawn_thrown_pickup(stack: Dictionary) -> void:
	var pickup_scene: PackedScene = load("res://scenes/Pickup.tscn")
	if pickup_scene == null:
		return
	var forward := -global_transform.basis.z
	forward.y = 0
	if forward.length() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var pickup := pickup_scene.instantiate()
	(pickup as Node3D).global_position = global_position + forward * 1.2 + Vector3(0, 0.6, 0)
	pickup.set("item_id", String(stack.get("item_id", "")))
	pickup.set("amount", int(stack.get("cantidad", 1)))
	pickup.set("metadata", (stack.get("metadata", {}) as Dictionary).duplicate(true))
	pickup.set("throw_velocity", forward * 6.0 + Vector3(0, 3.5, 0))
	get_tree().current_scene.add_child(pickup)

# Suelta el item bajo el raton en inventario o el seleccionado en el hotbar.
func drop_selected_or_hovered() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("get_hovered_inventory_item"):
		var hovered_id := String(hud.get_hovered_inventory_item())
		var ui = hud.get("inventory_ui")
		if hovered_id != "" and ui != null:
			var hovered_idx := int(ui.get("hovered_slot"))
			if hovered_idx >= 0:
				drop_from_slot(hovered_idx, 1)
				return
	var item_id := String(hotbar_slots[selected_slot])
	if item_id != "":
		drop_item(item_id, 1)

# Muestra mensaje en HUD.
func _show_message(text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message(text)

# Busca una montura cercana (caballo o bote) válida; delegado a MountSystem.
func _find_nearby_mount() -> Node3D:
	var ms := _mount_system()
	return ms.find_nearby_mount(self) if ms != null else null

# Monta una montura concreta (compatibilidad con llamadas antiguas).
func _mount(mount: Node3D) -> void:
	var ms := _mount_system()
	if ms != null:
		ms.try_mount(self, mount, true)

# Desmonta de la montura actual (compatibilidad con llamadas antiguas).
func _dismount() -> void:
	var ms := _mount_system()
	if ms != null:
		ms.dismount(self)

# Sincroniza al jugador con el nodo "Seat" de la montura y su cámara.
func _update_mounted_follow(delta: float) -> void:
	var mount := mounted_on
	var ms := _mount_system()
	var seat: Marker3D = ms.get_seat(mount) if ms != null else (mount.get_node_or_null("Seat") as Marker3D)
	if seat == null:
		if ms != null:
			ms.dismount(self)
		return
	global_position = seat.global_position
	# En primera persona el jugador rota con el ratón (comportamiento normal).
	# Galopar consume stamina del jugador igual que correr.
	var galloping := bool(mount.get("_galloping")) if "_galloping" in mount else false
	_update_survival(delta, galloping)
	_update_crosshair()
	_update_hud()

# Compatibilidad con el sistema de bote anterior.
func set_mounted_boat(boat: Node) -> void:
	mounted_boat = boat
	if boat is Node3D and mounted_on == null:
		mounted_on = boat as Node3D

func is_mounted_on_boat() -> bool:
	return mounted_on != null and is_instance_valid(mounted_on) and mounted_on.is_in_group("boat")

func _find_nearby_boat() -> Node3D:
	var boats: Array = get_tree().get_nodes_in_group("boat")
	var nearest: Node3D = null
	var nearest_dist: float = 2.5
	for b in boats:
		if not (b is Node3D):
			continue
		if b.has_method("is_mountable") and not bool(b.is_mountable()):
			continue
		var d := global_position.distance_to((b as Node3D).global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = b
	return nearest

func _find_nearby_npc() -> Node:
	var npcs: Array = get_tree().get_nodes_in_group("npc")
	var nearest: Node = null
	var nearest_dist: float = 3.0
	for n in npcs:
		if n == null or not is_instance_valid(n):
			continue
		if not (n is Node3D):
			continue
		var d := global_position.distance_to((n as Node3D).global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = n
	return nearest

func _open_npc_crafting(npc: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	var panel := hud.get_node_or_null("CraftingPanel")
	if panel == null:
		return
	var role := ""
	var npc_name := "NPC"
	if npc.has_method("get_role"):
		role = String(npc.get_role())
	if "npc_name" in npc:
		npc_name = String(npc.npc_name)
	if panel.has_method("open_for_role"):
		panel.open_for_role(role, npc_name)
	else:
		panel.visible = true
	_show_message("Hablaste con %s (%s)" % [npc_name, role])

func _try_place_boat() -> void:
	# Colocar bote solo en agua.
	if get_item_count("bote") <= 0:
		_show_message("No tienes bote.")
		return
	var cam := camera
	if cam == null:
		return
	var origin: Vector3 = cam.global_position
	var dir: Vector3 = -cam.global_transform.basis.z
	var end: Vector3 = origin + dir * 12.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [self]
	var result: Dictionary = space.intersect_ray(query)
	var target_pos := end
	if not result.is_empty():
		target_pos = result.get("position", end)
	# Validar agua por altura y bioma.
	var sea_y := float(WorldGenerator.SEA_LEVEL)
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	var gen: WorldGenerator = null
	if cm != null and cm.has_method("get_generator"):
		gen = cm.get_generator()
	var is_water := false
	if gen != null:
		var surface_y := float(gen.get_height(int(floor(target_pos.x)), int(floor(target_pos.z))))
		is_water = surface_y < sea_y - 0.5
	else:
		is_water = target_pos.y <= sea_y + 0.5
	if not is_water:
		_show_message("El bote solo se puede colocar en el agua.")
		return

	var boat := Node3D.new()
	boat.set_script(load("res://scripts/boat.gd"))
	get_tree().current_scene.add_child(boat)
	boat.global_position = Vector3(target_pos.x, sea_y - 0.2, target_pos.z)
	boat.rotation.y = rotation.y
	add_item("bote", -1)
	_show_message("Bote colocado.")

func _start_bow_charge() -> void:
	if get_item_count("arco") <= 0:
		return
	if get_item_count("flecha") <= 0:
		_show_message("No tienes flechas. (flechas: %d)" % get_item_count("flecha"))
		return
	_bow_charging = true
	_bow_charge_time = 0.0
	_show_message("Cargando arco... (flechas: %d)" % get_item_count("flecha"))

func _update_bow_draw_visual() -> void:
	if _held_weapon_model == null or not is_instance_valid(_held_weapon_model):
		return
	if String(hotbar_slots[selected_slot]) != "arco":
		return
	var t := clampf(_bow_charge_time / BOW_MAX_CHARGE, 0.0, 1.0)
	# Efecto simple de "tensar": estira y abre un poco el arco.
	_held_weapon_model.scale = Vector3(0.7 + t * 0.15, 0.7 - t * 0.12, 0.7 + t * 0.05)
	_held_weapon_model.position = Vector3(0.35 - t * 0.05, -0.35, -0.7 + t * 0.08)

func _reset_bow_draw_visual() -> void:
	if _held_weapon_model == null or not is_instance_valid(_held_weapon_model):
		return
	if String(hotbar_slots[selected_slot]) != "arco":
		return
	_held_weapon_model.scale = Vector3(0.7, 0.7, 0.7)
	_held_weapon_model.position = Vector3(0.35, -0.35, -0.7)

func _release_bow_shot() -> void:
	if not _bow_charging:
		return
	_bow_charging = false
	_reset_bow_draw_visual()
	# Kick de linterna al disparar arco.
	_flashlight_kick(1.0)
	if String(hotbar_slots[selected_slot]) != "arco":
		return
	if get_item_count("flecha") <= 0:
		_show_message("No tienes flechas.")
		return

	var charge_ratio := clampf(_bow_charge_time / BOW_MAX_CHARGE, 0.15, 1.0)
	_bow_charge_time = 0.0

	# Disparar flecha.
	var arrow_script = load("res://scripts/arrow_projectile.gd")
	if arrow_script == null:
		_show_message("No se pudo disparar la flecha.")
		return
	var arrow := Area3D.new()
	arrow.set_script(arrow_script)
	get_tree().current_scene.add_child(arrow)

	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	if dir.length() < 0.001:
		dir = -global_transform.basis.z
	arrow.global_position = origin + dir * 1.0

	var speed := lerpf(12.0, 42.0, charge_ratio)
	var dmg := lerpf(8.0, 22.0, charge_ratio)
	if arrow.has_method("setup"):
		arrow.setup(dir, speed, dmg, self)
	else:
		arrow.direction = dir
		arrow.speed = speed
		arrow.damage = dmg

	add_item("flecha", -1)
	_consume_tool_durability("arco")
	_show_message("Flecha disparada (carga %.0f%%)" % (charge_ratio * 100.0))

func _try_start_fishing() -> void:
	if get_item_count("cana_pescar") <= 0:
		_show_message("Necesitas una ca?a de pescar (crafteala con 2 palos + 2 cuerdas)")
		return
	var fishing := get_tree().get_first_node_in_group("fishing_system")
	if fishing == null or not fishing.has_method("start_fishing"):
		_show_message("Sistema de pesca no disponible")
		return
	fishing.start_fishing(self)

# Registra informaci?n de un pez capturado (para mostrar nombre/valor).
func register_fish_info(item_id: String, info: Dictionary) -> void:
	fish_info[item_id] = info

# Intenta craftear un item seg?n la selecci?n actual.
func _try_craft_selected(item_id: String) -> bool:
	match item_id:
		"cuerda":
			# Cuerda: se hace con fibra de hierba (2 fibras = 1 cuerda).
			if get_item_count("fibra") < 2:
				_show_message("Necesitas 2 fibras para craftear cuerda")
				return true
			add_item("fibra", -2)
			add_item("cuerda", 1)
			_show_message("Crafteaste 1 cuerda (2 fibra)")
			return true
		"cana_pescar":
			# Ca?a de pescar: 2 palos + 2 cuerdas.
			if get_item_count("cana_pescar") >= 1:
				_show_message("Ya tienes una ca?a de pescar")
				return true
			if get_item_count("palo") < 2 or get_item_count("cuerda") < 2:
				_show_message("Necesitas 2 palos + 2 cuerdas para la ca?a")
				return true
			add_item("palo", -2)
			add_item("cuerda", -2)
			add_item("cana_pescar", 1)
			_show_message("Crafteaste una ca?a de pescar")
			return true
		_:
			return false

# Intenta colocar al jugador sobre la superficie del terreno generado.

# Items de prueba para crafteo (quitar luego).
func _give_test_items() -> void:
	var kit := {
		"madera": 20,
		"tablas": 30,
		"palo": 30,
		"piedra": 30,
		"hierro": 20,
		"fibra": 20,
		"cuerda": 10,
		"carbon": 10,
		"arena": 20,
	}
	for k in kit.keys():
		# Dar solo si no tiene suficiente (para no duplicar en recargas).
		var need := int(kit[k])
		var have := get_item_count(String(k))
		if have < need:
			add_item(String(k), need - have)
	_show_message("Kit de prueba de crafteo añadido al inventario.")

# Asegura una fogata en el punto de spawn (solo una, cerca del spawn).
func _ensure_spawn_campfire(spawn_pos: Vector3) -> void:
	for c in get_tree().get_nodes_in_group("campfire"):
		if c is Node3D and (c as Node3D).global_position.distance_to(spawn_pos) < 10.0:
			return
	var scene := load("res://scenes/Campfire.tscn") as PackedScene
	if scene == null:
		return
	var camp := scene.instantiate() as Node3D
	if camp == null:
		return
	get_tree().current_scene.add_child(camp)
	camp.global_position = spawn_pos
	# Ajustar al suelo si la fogata tiene helper.
	if camp.has_method("snap_to_ground"):
		camp.call_deferred("snap_to_ground")

func _try_spawn() -> void:
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null:
		return
	if not chunk_manager.has_method("get_generator"):
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	# Elegir una posicion segura en tierra cercana (radio pequeno para que el chunk se cargue).
	var spawn_xz := _find_safe_spawn_xz(gen, Vector2(global_position.x, global_position.z), 32)
	# Mover XZ al candidato seguro para que TerrainManager cargue chunks alrededor.
	global_position.x = spawn_xz.x
	global_position.z = spawn_xz.y

	# Esperar a que el chunk del spawn este cargado (con colision).
	_spawn_wait_frames += 1
	var chunk_loaded: bool = chunk_manager.has_method("is_chunk_loaded_at") and chunk_manager.is_chunk_loaded_at(global_position)
	if not chunk_loaded:
		# Mantener al jugador arriba mientras carga el terreno.
		global_position.y = maxf(global_position.y, 120.0)
		velocity = Vector3.ZERO
		if _spawn_wait_frames % 120 == 0:
			print("[Spawn] esperando chunk/collision... pos=", global_position)
		return

	var wx: int = int(floor(spawn_xz.x))
	var wz: int = int(floor(spawn_xz.y))
	var surface_y: float = float(gen.get_height(wx, wz))

	# Raycast hacia abajo desde arriba para confirmar superficie real (si hay fisica).
	var ray_y := _raycast_ground_y(Vector3(spawn_xz.x, 120.0, spawn_xz.y))
	if ray_y > -1000.0:
		surface_y = maxf(surface_y, ray_y)

	# Colocar al jugador un poco por encima de la superficie.
	global_position = Vector3(spawn_xz.x, surface_y + 2.0, spawn_xz.y)
	_spawned = true
	velocity = Vector3.ZERO
	_ensure_spawn_campfire(Vector3(spawn_xz.x, surface_y, spawn_xz.y))
	print("[Spawn] jugador en ", global_position, " superficie=", surface_y, " semilla_ok=", true)
	_update_hud()

# Busca una posicion de spawn en tierra cercana (evita oceano).
func _find_safe_spawn_xz(gen: WorldGenerator, start: Vector2, radius: int) -> Vector2:
	# Probar centro primero.
	if _is_safe_spawn_biome(gen, int(floor(start.x)), int(floor(start.y))):
		return start
	# Busqueda en espiral/cuadricula alrededor.
	var step := 8
	for r in range(step, radius + 1, step):
		for dz in range(-r, r + 1, step):
			for dx in range(-r, r + 1, step):
				if abs(dx) != r and abs(dz) != r:
					continue
				var x := int(floor(start.x)) + dx
				var z := int(floor(start.y)) + dz
				if _is_safe_spawn_biome(gen, x, z):
					return Vector2(float(x) + 0.5, float(z) + 0.5)
	# Fallback: devolver inicio aunque no sea ideal.
	return start

func _is_safe_spawn_biome(gen: WorldGenerator, wx: int, wz: int) -> bool:
	var h := gen.get_height(wx, wz)
	# Evitar agua/oceano (bajo o en nivel del mar).
	if h <= WorldGenerator.SEA_LEVEL:
		return false
	var biome: int = gen.get_biome(wx, wz)
	if biome == WorldGenerator.Biome.OCEANO:
		return false
	return true

# Raycast hacia abajo para obtener altura real del suelo con colision.
func _raycast_ground_y(from_pos: Vector3) -> float:
	var space := get_world_3d()
	if space == null:
		return -9999.0
	var state := space.direct_space_state
	if state == null:
		return -9999.0
	var query := PhysicsRayQueryParameters3D.create(from_pos, from_pos + Vector3(0, -220.0, 0))
	query.exclude = [self]
	var hit := state.intersect_ray(query)
	if hit.is_empty():
		return -9999.0
	return float((hit["position"] as Vector3).y)


var _collision_debug_enabled: bool = false
var _collision_debug_timer: float = 0.0

# Muestra/oculta mallas de colisi?n en rojo (debug).
func _toggle_chunk_debug() -> void:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("toggle_chunk_debug"):
		cm.toggle_chunk_debug()
	# Tambien mostrar/ocultar mallas de colision.
	_toggle_collision_debug()
	var pc := Vector2i(0, 0)
	if cm != null and cm.has_method("world_to_chunk"):
		pc = cm.world_to_chunk(global_position)
	_show_message("Debug chunks (F4) pos=%s chunk=%s" % [str(global_position.round()), str(pc)])

func _toggle_collision_debug() -> void:
	_collision_debug_enabled = not _collision_debug_enabled
	if _collision_debug_enabled:
		_collision_debug_timer = 0.0
		_show_collision_debug()
		_show_message("Debug colisiones: ON (F4)")
	else:
		_hide_collision_debug()
		_show_message("Debug colisiones: OFF")

func _toggle_village_debug() -> void:
	var vg := get_tree().get_first_node_in_group("village_generator")
	if vg == null:
		_show_message("No hay VillageGenerator en la escena.")
		return
	if vg.has_method("toggle_debug"):
		vg.toggle_debug()
	var count := 0
	for c in vg.get_children():
		if String(c.name).begins_with("Village_"):
			count += 1
	_show_message("Debug aldeas alternado (total: %d). Ver consola." % count)

func _hide_collision_debug() -> void:
	var nodes := get_tree().get_nodes_in_group("collision_debug_mesh")
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()

func _show_collision_debug() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	_add_collision_debug_recursive(root)

func _add_collision_debug_recursive(node: Node) -> void:
	if node is CollisionShape3D:
		_create_debug_mesh_for_shape(node)
	for child in node.get_children():
		_add_collision_debug_recursive(child)

func _create_debug_mesh_for_shape(col: CollisionShape3D) -> void:
	if col.shape == null:
		return
	# Evitar duplicados.
	if col.has_node("CollisionDebugMesh"):
		return
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "CollisionDebugMesh"
	mesh_instance.add_to_group("collision_debug_mesh")

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.1, 0.1, 0.35)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh: Mesh = null
	var shape = col.shape
	if shape is BoxShape3D:
		var bm := BoxMesh.new()
		bm.size = shape.size
		mesh = bm
	elif shape is SphereShape3D:
		var sm := SphereMesh.new()
		sm.radius = shape.radius
		sm.height = shape.radius * 2.0
		mesh = sm
	elif shape is CapsuleShape3D:
		var cm := CapsuleMesh.new()
		cm.radius = shape.radius
		cm.height = shape.height
		mesh = cm
	elif shape is CylinderShape3D:
		var cym := CylinderMesh.new()
		cym.top_radius = shape.radius
		cym.bottom_radius = shape.radius
		cym.height = shape.height
		mesh = cym
	elif shape is ConcavePolygonShape3D:
		# Malla de colisi?n (terreno/objetos): mostrar como wireframe rojo.
		var faces: PackedVector3Array = shape.get_faces()
		if faces.is_empty():
			mesh_instance.queue_free()
			return
		var arr_mesh := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh = arr_mesh
	elif shape is ConvexPolygonShape3D:
		var pts: PackedVector3Array = shape.points
		if pts.is_empty():
			mesh_instance.queue_free()
			return
		# Representaci?n simple con caja envolvente.
		var aabb := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			aabb = aabb.expand(p)
		var bm2 := BoxMesh.new()
		bm2.size = aabb.size
		mesh = bm2
		mesh_instance.position = aabb.get_center()
	else:
		# Fallback: cubo peque?o.
		var bm3 := BoxMesh.new()
		bm3.size = Vector3(0.5, 0.5, 0.5)
		mesh = bm3

	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	col.add_child(mesh_instance)


# Configura linterna (luz + modelo).
func _setup_held_rod() -> void:
	if camera == null:
		return
	if not ResourceLoader.exists(FISHING_ROD_MODEL_PATH):
		return
	var scene: PackedScene = load(FISHING_ROD_MODEL_PATH)
	if scene == null:
		return
	_held_rod_model = scene.instantiate()
	_held_rod_model.name = "HeldFishingRod"
	camera.add_child(_held_rod_model)
	_held_rod_model.position = Vector3(0.35, -0.35, -0.75)
	_held_rod_model.rotation_degrees = Vector3(-15, 180, 0)
	_held_rod_model.scale = Vector3(0.8, 0.8, 0.8)
	_held_rod_model.visible = false

func _update_held_rod_visibility() -> void:
	var selected := String(hotbar_slots[selected_slot])
	if _held_rod_model != null:
		# En 3? persona no mostrar ca?a/armas en mano (evita "palo" frente a c?mara).
		_held_rod_model.visible = (selected == "cana_pescar") and not _third_person
	_update_held_weapon_model(selected)

func _update_held_weapon_model(selected: String) -> void:
	if camera == null:
		return
	# Si equipa herramienta/arma y está en 3ra persona, volver a 1ra.
	if _is_first_person_only_item(selected) and _third_person:
		_third_person = false
		camera.position = _camera_first_person_pos
		if _player_model != null and is_instance_valid(_player_model):
			_player_model.visible = _third_person or not is_local_player
		if _flashlight_model != null and is_instance_valid(_flashlight_model):
			_flashlight_model.visible = _flashlight_enabled and not _third_person
		if _flashlight_rig != null and is_instance_valid(_flashlight_rig):
			_flashlight_rig.visible = not _third_person
		_update_held_rod_visibility()
		_show_message("Con herramientas o armas solo puedes usar 1ra persona.")
	# Si ya está el modelo correcto, nada.
	if selected == _held_weapon_item and _held_weapon_model != null and is_instance_valid(_held_weapon_model):
		return
	# Quitar modelo anterior.
	if _held_weapon_model != null and is_instance_valid(_held_weapon_model):
		_held_weapon_model.queue_free()
	_held_weapon_model = null
	_held_weapon_item = ""

	if not WEAPON_MODELS.has(selected):
		return
	var path := String(WEAPON_MODELS[selected])
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	_held_weapon_model = scene.instantiate()
	_held_weapon_item = selected
	camera.add_child(_held_weapon_model)
	# Seguridad: no mostrar en 3? persona.
	_held_weapon_model.visible = not _third_person
	# Posición base estilo mano derecha.
	_held_weapon_model.position = Vector3(0.38, -0.45, -0.75)
	_held_weapon_model.rotation_degrees = Vector3(-20, 200, 0)
	_held_weapon_model.scale = Vector3(0.7, 0.7, 0.7)
	# Ajustes por tipo.
	match selected:
		"espada_grande":
			_held_weapon_model.position = Vector3(0.42, -0.55, -0.85)
			_held_weapon_model.scale = Vector3(0.8, 0.8, 0.8)
		"lanza":
			_held_weapon_model.position = Vector3(0.45, -0.55, -0.9)
			_held_weapon_model.rotation_degrees = Vector3(-70, 200, 0)
			_held_weapon_model.scale = Vector3(0.8, 0.8, 0.8)
		"daga":
			_held_weapon_model.scale = Vector3(0.6, 0.6, 0.6)
		"arco":
			_held_weapon_model.position = Vector3(0.35, -0.35, -0.7)
			_held_weapon_model.rotation_degrees = Vector3(0, -90, 0)
			_held_weapon_model.scale = Vector3(0.7, 0.7, 0.7)
		"pico_madera", "pico_piedra", "pico_hierro":
			_held_weapon_model.rotation_degrees = Vector3(-35, 290, 0)
		"hacha_madera", "hacha_piedra":
			_held_weapon_model.rotation_degrees = Vector3(-35, 200, 0)


# Ajusta la c?mara en 3? persona y evita atravesar paredes/terreno.
func _update_third_person_camera() -> void:
	if camera == null or not _third_person:
		return
	# Pivote a la altura de ojos/hombros (local al jugador).
	var pivot_local := Vector3(0.0, 1.6, 0.0)
	var desired_local := _camera_third_person_pos
	# Raycast desde pivote hacia la posici?n deseada.
	var pivot_global := global_transform * pivot_local
	var desired_global := global_transform * desired_local
	var space := get_world_3d().direct_space_state
	if space == null:
		camera.position = desired_local
		return
	var query := PhysicsRayQueryParameters3D.create(pivot_global, desired_global)
	query.exclude = [self]
	query.collision_mask = 1
	var result := space.intersect_ray(query)
	if result.is_empty():
		camera.position = desired_local
	else:
		# Acercar la c?mara al punto de colisi?n (margen peque?o).
		var hit_pos: Vector3 = result.get("position", desired_global)
		var dir := pivot_global.direction_to(hit_pos)
		var safe_global := hit_pos - dir * 0.25
		camera.position = global_transform.affine_inverse() * safe_global
# Actualiza balanceo (bobbing) e inercia (sway) de la linterna.
func _update_flashlight_rig(delta: float) -> void:
	if _flashlight_rig == null:
		_flashlight_mouse_delta = Vector2.ZERO
		return
	# Solo aplicar en 1? persona (en 3? se oculta y no debe moverse).
	if _third_person:
		_flashlight_mouse_delta = Vector2.ZERO
		_flashlight_sway = _flashlight_sway.lerp(Vector2.ZERO, clampf(10.0 * delta, 0.0, 1.0))
		_flashlight_rig.position = _flashlight_rig.position.lerp(_flashlight_rig_base_pos, clampf(10.0 * delta, 0.0, 1.0))
		_flashlight_rig.rotation = _flashlight_rig.rotation.lerp(_flashlight_rig_base_rot, clampf(10.0 * delta, 0.0, 1.0))
		return

	# --- Sway por movimiento de ratón (inercia retardada) ---
	# El ratón mueve la cámara; la linterna se retrasa en sentido opuesto.
	var target_sway := Vector2.ZERO
	target_sway.x = clamp(-_flashlight_mouse_delta.y * 0.0015, deg_to_rad(-5.0), deg_to_rad(5.0))
	target_sway.y = clamp(-_flashlight_mouse_delta.x * 0.0015, deg_to_rad(-5.0), deg_to_rad(5.0))
	# Suavizado hacia el objetivo.
	_flashlight_sway = _flashlight_sway.lerp(target_sway, clampf(8.0 * delta, 0.0, 1.0))
	# Decaer el delta acumulado para que vuelva al centro.
	_flashlight_mouse_delta = _flashlight_mouse_delta.lerp(Vector2.ZERO, clampf(10.0 * delta, 0.0, 1.0))

	# --- Bobbing al caminar ---
	var bob_offset := Vector3.ZERO
	var bob_rot := Vector3.ZERO
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving_on_floor := is_on_floor() and horizontal_speed > 0.2 and not is_dead
	if moving_on_floor:
		# Frecuencia mayor al correr.
		var freq := 7.0
		var amp_y := 0.035
		var amp_x := 0.025
		if horizontal_speed > speed + 0.1:
			freq = 10.5
			amp_y = 0.05
			amp_x = 0.04
		_flashlight_bob_time += delta * freq
		bob_offset.y = sin(_flashlight_bob_time) * amp_y
		bob_offset.x = cos(_flashlight_bob_time * 0.5) * amp_x
		# Ligera rotación para sensación de peso.
		bob_rot.z = sin(_flashlight_bob_time * 0.5) * deg_to_rad(1.5)
		bob_rot.x = sin(_flashlight_bob_time) * deg_to_rad(1.0)
	else:
		# Quieto/en el aire: volver suavemente al centro.
		_flashlight_bob_time = lerpf(_flashlight_bob_time, 0.0, clampf(5.0 * delta, 0.0, 1.0))

	# --- Kick (retroceso por ataque/uso) ---
	_flashlight_kick_offset = _flashlight_kick_offset.lerp(Vector3.ZERO, clampf(10.0 * delta, 0.0, 1.0))
	_flashlight_kick_rot = _flashlight_kick_rot.lerp(Vector3.ZERO, clampf(10.0 * delta, 0.0, 1.0))

	# --- Shake por golpe/daño recibido ---
	var shake_offset := Vector3.ZERO
	if _flashlight_shake_time > 0.0:
		_flashlight_shake_time -= delta
		var t := maxf(_flashlight_shake_time, 0.0)
		shake_offset = Vector3(
			randf_range(-1.0, 1.0) * _flashlight_shake_strength,
			randf_range(-1.0, 1.0) * _flashlight_shake_strength,
			0.0
		) * t
	else:
		_flashlight_shake_strength = 0.0

	# --- Aplicar posición/rotación final (base + bob + sway + kick + shake) ---
	var target_pos := _flashlight_rig_base_pos + bob_offset + _flashlight_kick_offset + shake_offset
	var target_rot := _flashlight_rig_base_rot + Vector3(_flashlight_sway.x, _flashlight_sway.y, 0.0) + bob_rot + _flashlight_kick_rot
	_flashlight_rig.position = _flashlight_rig.position.lerp(target_pos, clampf(12.0 * delta, 0.0, 1.0))
	_flashlight_rig.rotation = _flashlight_rig.rotation.lerp(target_rot, clampf(12.0 * delta, 0.0, 1.0))

# Aplica un pequeño retroceso/kick a la linterna (ataque/disparo).
func _flashlight_kick(strength: float = 1.0) -> void:
	_flashlight_kick_offset = Vector3(0.0, 0.02 * strength, 0.06 * strength)
	_flashlight_kick_rot = Vector3(deg_to_rad(-4.0 * strength), 0.0, 0.0)

# Aplica un pequeño shake a la linterna (impacto/daño).
func _flashlight_shake(strength: float = 0.015, duration: float = 0.12) -> void:
	_flashlight_shake_strength = strength
	_flashlight_shake_time = duration

# Crea una textura de ruido suave para el proyector de la linterna.
# Esto evita un círculo perfecto y da un haz más natural/irregular.
func _make_flashlight_projector_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.015
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	# Rampa de color: centro brillante, bordes suaves (tipo mancha de linterna).
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.9, 0.9, 0.9, 1.0),
		Color(0.35, 0.35, 0.35, 1.0),
		Color(0.0, 0.0, 0.0, 1.0),
	])
	tex.color_ramp = grad
	return tex

func _setup_flashlight() -> void:
	if camera == null:
		return

	# Contenedor (rig) para aplicar balanceo/sway sin mover la cámara.
	_flashlight_rig = Node3D.new()
	_flashlight_rig.name = "FlashlightRig"
	camera.add_child(_flashlight_rig)
	# Posición base del rig (simula linterna en mano).
	_flashlight_rig.position = Vector3(0.28, -0.35, -0.45)
	_flashlight_rig_base_pos = _flashlight_rig.position
	_flashlight_rig_base_rot = _flashlight_rig.rotation

	# Luz principal: SpotLight3D hijo del rig (apunta hacia donde mira el jugador).
	_flashlight = SpotLight3D.new()
	_flashlight.name = "Flashlight"
	# Color blanco ligeramente cálido.
	_flashlight.light_color = Color(1.0, 0.97, 0.9)
	# Energía objetivo (se anima al encender/apagar).
	_flashlight.light_energy = FLASHLIGHT_ENERGY
	# Rango y ángulo del cono.
	_flashlight.spot_range = 15.0
	_flashlight.spot_angle = 30.0
	# Atenuación suave para que el suelo reciba luz a distancia razonable.
	_flashlight.spot_attenuation = 0.8
	_flashlight.spot_angle_attenuation = 1.2
	# Sombras activadas para mejor aspecto.
	_flashlight.shadow_enabled = true
	# Asegurar que ilumina la capa 1 (terreno, mobs, árboles, etc.).
	_flashlight.light_cull_mask = 0xFFFFFFFF
	_flashlight.visible = false
	_flashlight_rig.add_child(_flashlight)
	# Offset local dentro del rig.
	_flashlight.position = Vector3(0.02, 0.05, -0.05)

	# Proyector de ruido suave para que el haz no sea un círculo perfecto.
	_flashlight.light_projector = _make_flashlight_projector_texture()

	# Halo/relleno tenue alrededor de la cámara para que el jugador no quede totalmente a oscuras.
	# (queda como hijo de la cámara, no del rig, para un relleno estable)
	_flashlight_fill = OmniLight3D.new()
	_flashlight_fill.name = "FlashlightFill"
	_flashlight_fill.light_color = Color(1.0, 0.97, 0.9)
	_flashlight_fill.light_energy = FLASHLIGHT_FILL_ENERGY
	_flashlight_fill.omni_range = 3.0
	_flashlight_fill.omni_attenuation = 1.2
	_flashlight_fill.shadow_enabled = false
	_flashlight_fill.light_cull_mask = 0xFFFFFFFF
	_flashlight_fill.visible = false
	camera.add_child(_flashlight_fill)
	_flashlight_fill.position = Vector3(0.0, -0.1, -0.2)

	# Modelo de linterna (si existe).
	if ResourceLoader.exists(FLASHLIGHT_MODEL_PATH):
		var scene: PackedScene = load(FLASHLIGHT_MODEL_PATH)
		if scene != null:
			_flashlight_model = scene.instantiate()
			_flashlight_model.name = "FlashlightModel"
			_flashlight_rig.add_child(_flashlight_model)
			# Posición/rotación para simular que la sostiene en la mano.
			_flashlight_model.position = Vector3(0.0, -0.2, -0.1)
			_flashlight_model.rotation_degrees = Vector3(-10, 20, 0)
			_flashlight_model.scale = Vector3(0.35, 0.35, 0.35)
			_flashlight_model.visible = false

	# Conectar a ciclo d?a/noche para auto-encendido.
	var day_night := get_tree().get_first_node_in_group("day_night")
	if day_night != null and day_night.has_signal("night_changed"):
		if not day_night.night_changed.is_connected(_on_night_changed_flashlight):
			day_night.night_changed.connect(_on_night_changed_flashlight)
		# Estado inicial.
		if "is_night" in day_night:
			_on_night_changed_flashlight(bool(day_night.is_night))

# Se llama cuando cambia d?a/noche.
func _on_night_changed_flashlight(is_night_now: bool) -> void:
	if is_night_now:
		# Auto encender de noche (si el jugador no la apag? manualmente).
		if not _flashlight_manual_off:
			_set_flashlight(true)
	else:
		# De d?a se apaga y se resetea override manual.
		_flashlight_manual_off = false
		_set_flashlight(false)

# Toggle manual con F.
func _toggle_flashlight_manual() -> void:
	_flashlight_enabled = not _flashlight_enabled
	_flashlight_manual_off = not _flashlight_enabled
	_set_flashlight(_flashlight_enabled)
	_show_message("Linterna: " + ("encendida" if _flashlight_enabled else "apagada"))

# Aplica estado de linterna con transición suave (lerp de energía en 0.15s).
func _set_flashlight(enabled: bool) -> void:
	_flashlight_enabled = enabled
	# Cancelar tween anterior si existe.
	if _flashlight_tween != null and is_instance_valid(_flashlight_tween):
		_flashlight_tween.kill()

	if enabled:
		# Encender con transición suave (0 -> energía objetivo).
		if _flashlight != null:
			_flashlight.visible = true
			_flashlight.light_energy = 0.0
		if _flashlight_fill != null:
			_flashlight_fill.visible = true
			_flashlight_fill.light_energy = 0.0
		_flashlight_tween = create_tween()
		_flashlight_tween.set_parallel(true)
		if _flashlight != null:
			_flashlight_tween.tween_property(_flashlight, "light_energy", FLASHLIGHT_ENERGY, 0.15)
		if _flashlight_fill != null:
			_flashlight_tween.tween_property(_flashlight_fill, "light_energy", FLASHLIGHT_FILL_ENERGY, 0.15)
	else:
		# Apagar con transición suave y ocultar al final.
		_flashlight_tween = create_tween()
		_flashlight_tween.set_parallel(true)
		if _flashlight != null:
			_flashlight_tween.tween_property(_flashlight, "light_energy", 0.0, 0.15)
		if _flashlight_fill != null:
			_flashlight_tween.tween_property(_flashlight_fill, "light_energy", 0.0, 0.15)
		_flashlight_tween.set_parallel(false)
		_flashlight_tween.tween_callback(func():
			if not _flashlight_enabled:
				if _flashlight != null:
					_flashlight.visible = false
				if _flashlight_fill != null:
					_flashlight_fill.visible = false
		)

	# El modelo se muestra/oculta al instante (acompaña el toggle).
	if _flashlight_model != null:
		_flashlight_model.visible = enabled and not _third_person

# Genera rastro al caminar (polvo en tierra, salpicadura en agua).
func _spawn_walk_trail_vfx(delta: float, direction: Vector3) -> void:
	_trail_timer -= delta
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed < 0.4 or direction == Vector3.ZERO:
		return
	if not is_on_floor():
		return
	if _trail_timer > 0.0:
		return
	_trail_timer = 0.28
	var vfx := get_node_or_null("/root/VFX")
	if vfx == null or not vfx.has_method("spawn_walk_trail"):
		return
	# Detectar si esta en agua (posicion bajo/igual al nivel del mar).
	var in_water := global_position.y <= float(WorldGenerator.SEA_LEVEL) + 0.6
	# Tambien considerar agua si el terreno en esta columna esta bajo el nivel del mar.
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm != null and cm.has_method("get_generator"):
		var gen = cm.get_generator()
		if gen != null:
			var surface_h := int(gen.get_height(int(floor(global_position.x)), int(floor(global_position.z))))
			if surface_h < WorldGenerator.SEA_LEVEL:
				in_water = true
	var pos := global_position + Vector3(0, 0.05, 0)
	if in_water:
		vfx.spawn_walk_trail(Vector3(pos.x, float(WorldGenerator.SEA_LEVEL) + 0.02, pos.z), "water")
	else:
		vfx.spawn_walk_trail(pos, "dirt")
