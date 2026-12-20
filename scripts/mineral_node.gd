extends StaticBody3D
# Nodo de mineral en el mundo (usa assets KayKit BlockBits).
# Al golpearlo con clic izquierdo, entrega el mineral al jugador.

@export var mineral_type: String = "hierro" # hierro, oro, diamante, cobre
@export var amount: int = 1
@export var max_hits: int = 3

var _hits: int = 0

# Rutas de modelos GLTF por tipo de mineral.
const MODEL_PATHS := {
	"hierro": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone_with_silver.gltf",
	"oro": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone_with_gold.gltf",
	"diamante": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone_dark.gltf",
	"cobre": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone_with_copper.gltf",
}

func _ready() -> void:
	add_to_group("mineral_node")
	_load_model()
	call_deferred("_snap_to_ground")

# Ajusta la posición al terreno.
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

# Carga el modelo 3D del mineral.
func _load_model() -> void:
	# Limpiar hijos visuales previos.
	for c in get_children():
		if c.name == "Model":
			c.queue_free()

	var path: String = MODEL_PATHS.get(mineral_type, MODEL_PATHS["hierro"])
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "Model"
	add_child(model)

	# Ajuste visual para diamante (tinte azulado).
	if mineral_type == "diamante":
		_tint_model(model, Color(0.4, 0.9, 1.0, 1.0))

# Aplica un tinte simple a las mallas del modelo.
func _tint_model(node: Node, color: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.2
			child.material_override = mat
		if child.get_child_count() > 0:
			_tint_model(child, color)

# Permite que el jugador lo "pique" con clic izquierdo.
func take_damage(_amount: float, attacker: Node = null) -> void:
	_hits += 1
	# Pequeño feedback visual.
	scale = Vector3(0.9, 0.9, 0.9)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.1)

	if _hits < max_hits:
		return

	# Entregar mineral al jugador.
	if attacker != null and attacker.has_method("add_item"):
		attacker.add_item(mineral_type, amount)
		# Tambi?n da piedra para recetas.
		attacker.add_item("piedra", 1)
		if attacker.has_method("_show_message"):
			attacker._show_message("Mineral obtenido: %s x%d (+1 piedra)" % [mineral_type, amount])
	queue_free()
