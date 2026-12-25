extends Node3D
# Fogata de aldea: luz fuerte y bloquea spawns de monstruos cerca.

const CAMPFIRE_MODEL := "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/fbx/Camp_fire/Obj/camp_fire.fbx"

func _ready() -> void:
	add_to_group("campfire")
	_load_model()
	_setup_light()
	call_deferred("_snap_to_ground")
	call_deferred("_register_safe_zone")

func _load_model() -> void:
	if not ResourceLoader.exists(CAMPFIRE_MODEL):
		# Fallback simple.
		var box := CSGBox3D.new()
		box.size = Vector3(0.8, 0.4, 0.8)
		box.position = Vector3(0, 0.2, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.2, 0.1)
		box.material = mat
		add_child(box)
		return
	var scene := load(CAMPFIRE_MODEL) as PackedScene
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "CampfireModel"
	add_child(model)
	# Ajuste simple (depende del asset).
	model.scale = Vector3(1.2, 1.2, 1.2)

func _setup_light() -> void:
	var light := OmniLight3D.new()
	light.name = "CampfireLight"
	light.light_color = Color(1.0, 0.72, 0.35)
	light.light_energy = 10.0
	light.omni_range = 28.0
	light.omni_attenuation = 0.9
	light.shadow_enabled = false
	light.position = Vector3(0, 1.2, 0)
	add_child(light)

# Ajusta la fogata al suelo para que no quede flotando.
func _snap_to_ground() -> void:
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm == null or not cm.has_method("get_generator"):
		return
	var gen: WorldGenerator = cm.get_generator()
	if gen == null:
		return
	var wx := int(floor(global_position.x))
	var wz := int(floor(global_position.z))
	var surface_y := float(gen.get_height(wx, wz))
	global_position.y = surface_y

func _register_safe_zone() -> void:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("register_campfire"):
		gm.register_campfire(global_position)

func _exit_tree() -> void:
	var gm := get_tree().get_first_node_in_group("game_manager")
	if gm != null and gm.has_method("unregister_campfire"):
		gm.unregister_campfire(global_position)
