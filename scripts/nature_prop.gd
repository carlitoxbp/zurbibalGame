extends Node3D
# Prop de naturaleza (roca, arbusto, flor, tronco, etc.) usando assets Quaternius.

@export var prop_path: String = ""
@export var prop_scale: float = 1.0
@export var random_yaw: bool = true

func _ready() -> void:
	add_to_group("nature_prop")
	_load_model()
	call_deferred("_snap_to_ground")

# Carga el modelo FBX del prop.
func _load_model() -> void:
	if prop_path == "" or not ResourceLoader.exists(prop_path):
		return
	var scene: PackedScene = load(prop_path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "Model"
	add_child(model)
	model.scale = Vector3(prop_scale, prop_scale, prop_scale)
	if random_yaw:
		rotation_degrees.y = randf() * 360.0

	# Colisión simple para rocas/troncos (para que no se atraviesen tanto).
	var lower := prop_path.to_lower()
	if lower.contains("/rock_") or lower.contains("woodlog") or lower.contains("treestump"):
		_add_simple_collision(lower)

# Añade colisión básica + destructible.
func _add_simple_collision(lower_path: String) -> void:
	var body := StaticBody3D.new()
	body.name = "PropBody"
	body.set_script(load("res://scripts/destructible_prop.gd"))
	add_child(body)

	var is_wood := lower_path.contains("woodlog") or lower_path.contains("treestump")
	body.is_wood = is_wood
	body.add_to_group("destructible")
	if is_wood:
		body.add_to_group("tree_node")
		body.drop_item = "madera"
		body.drop_amount = 2
		body.max_health = 25.0
	else:
		body.drop_item = "piedra"
		body.drop_amount = 2
		body.max_health = 30.0
	body.health = body.max_health

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.7 * prop_scale
	col.shape = shape
	col.position = Vector3(0, 0.5 * prop_scale, 0)
	body.add_child(col)

# Ajusta al terreno.
func _snap_to_ground() -> void:
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return
	var wx: int = int(floor(global_position.x))
	var wz: int = int(floor(global_position.z))
	var surface_y: int = gen.get_height(wx, wz)
	global_position.y = float(surface_y)
