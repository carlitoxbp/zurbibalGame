extends StaticBody3D
# Bloque decorativo basado en assets KayKit BlockBits.
# Sirve para mostrar/usar los bloques del pack (suelo, piedra, madera, etc.) en el mundo.

@export var block_kind: String = "dirt"

# Catálogo de modelos GLTF disponibles.
const MODELS := {
	"dirt": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/dirt.gltf",
	"grass": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/grass.gltf",
	"dirt_with_grass": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/dirt_with_grass.gltf",
	"stone": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone.gltf",
	"stone_dark": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/stone_dark.gltf",
	"sand": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/sand_A.gltf",
	"gravel": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/gravel.gltf",
	"wood": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/wood.gltf",
	"bricks": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/bricks_A.gltf",
	"water": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/water.gltf",
	"lava": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/lava.gltf",
	"snow": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/snow.gltf",
	"metal": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/metal.gltf",
	"glass": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/glass.gltf",
	"tree": "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/tree.gltf",
}

func _ready() -> void:
	_load_model()
	call_deferred("_snap_to_ground")

# Carga el modelo GLTF del bloque.
func _load_model() -> void:
	var path: String = MODELS.get(block_kind, MODELS["dirt"])
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "Model"
	add_child(model)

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
