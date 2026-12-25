extends Node3D
# Fogata: modelo importado, luz y zona segura contra spawns.

const CAMPFIRE_TEXTURE := "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/fbx/Camp_fire/Texture/camp_fire.jpg"

func _ready() -> void:
	add_to_group("campfire")
	_apply_texture()
	_ensure_light()
	call_deferred("_snap_to_ground")
	call_deferred("_register_safe_zone")

func _apply_texture() -> void:
	# Aplicar textura al modelo importado (si existe).
	var model := get_node_or_null("CampfireModel")
	if model == null:
		return
	if not ResourceLoader.exists(CAMPFIRE_TEXTURE):
		return
	var tex := load(CAMPFIRE_TEXTURE) as Texture2D
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 1.0
	_apply_material_recursive(model, mat)

func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
			mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		_apply_material_recursive(child, mat)

func _ensure_light() -> void:
	# Si la escena ya trae luz, no duplicar.
	if get_node_or_null("CampfireLight") != null:
		return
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
func snap_to_ground() -> void:
	_snap_to_ground()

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
