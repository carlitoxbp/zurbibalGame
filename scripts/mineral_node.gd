extends StaticBody3D
# Nodo de mineral en el mundo (usa assets KayKit BlockBits).
# Al golpearlo con clic izquierdo, entrega el mineral al jugador.

@export var mineral_type: String = "hierro" # hierro, oro, diamante, cobre
@export var amount: int = 1
@export var max_hits: int = 3

var _hits: int = 0

# Modelo base importado para minerales (lingote/barra).
const MODEL_PATH := "res://assets/minerales/FBX.FBX"

# Texturas por mineral.
const MINERAL_TEXTURES := {
	"hierro": "res://assets/minerales/map_iron/Metal052C_4K-PNG_Color.png",
	"oro": "res://assets/minerales/map_gold/Metal048B_4K-PNG_Color.png",
	"cobre": "res://assets/minerales/map_cobre/Metal052C_4K-PNG_Color.png",
	"diamante": "res://assets/minerales/map_diamante/Metal052C_4K-PNG_Color.png",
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

	var path: String = MODEL_PATH
	if not ResourceLoader.exists(path):
		return
	var res := load(path)
	var model: Node3D = null
	if res is PackedScene:
		model = (res as PackedScene).instantiate() as Node3D
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		model = mi
	else:
		return
	if model == null:
		return
	model.name = "Model"
	add_child(model)
	# Escala visible para nodo en el mundo (mineable).
	model.scale = Vector3(0.35, 0.35, 0.35)
	model.position = Vector3(0, 0.1, 0)
	_apply_mineral_texture(model)

# Aplica textura según el mineral.
func _apply_mineral_texture(node: Node) -> void:
	var tex_path: String = String(MINERAL_TEXTURES.get(mineral_type, ""))
	if tex_path == "" or not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path)
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.35
	mat.metallic = 0.8
	if mineral_type == "diamante":
		mat.metallic = 0.2
		mat.roughness = 0.1
		mat.albedo_color = Color(0.7, 0.95, 1.0, 1.0)
	_apply_material_override(node, mat)

func _apply_material_override(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_override(child, mat)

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
