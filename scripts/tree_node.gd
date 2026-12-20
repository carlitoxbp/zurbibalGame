extends StaticBody3D
# Árbol destructible (asset Quaternius).
# Al recibir daño suficiente se destruye y entrega madera al jugador.

@export var tree_type: String = "common" # common, birch, pine, dead
@export var max_health: float = 40.0
@export var wood_amount: int = 3

var health: float = 40.0

# Modelos por tipo.
const MODELS := {
	"common": [
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/CommonTree_1.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/CommonTree_2.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/CommonTree_3.fbx",
	],
	"birch": [
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/BirchTree_1.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/BirchTree_2.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/BirchTree_3.fbx",
	],
	"pine": [
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/PineTree_1.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/PineTree_2.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/PineTree_3.fbx",
	],
	"dead": [
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/CommonTree_Dead_1.fbx",
		"res://assets/Ultimate Nature Pack by Quaternius/FBX/CommonTree_Dead_2.fbx",
	],
}

func _ready() -> void:
	add_to_group("tree_node")
	health = max_health
	_load_model()
	call_deferred("_snap_to_ground")

# Carga un modelo aleatorio del tipo.
func _load_model() -> void:
	var list: Array = MODELS.get(tree_type, MODELS["common"])
	var path: String = String(list[randi() % list.size()])
	if not ResourceLoader.exists(path):
		# Fallback a common.
		path = MODELS["common"][0]
		if not ResourceLoader.exists(path):
			return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model := scene.instantiate()
	model.name = "Model"
	add_child(model)

	# Escala razonable para lowpoly.
	model.scale = Vector3(2.2, 2.2, 2.2)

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

# Recibe daño del jugador.
func take_damage(amount: float, attacker: Node = null) -> void:
	health -= amount
	# Feedback visual.
	scale = Vector3(0.95, 0.95, 0.95)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.08)

	if health > 0.0:
		return

	# Dar madera al jugador.
	if attacker != null and attacker.has_method("add_item"):
		attacker.add_item("madera", wood_amount)
		if attacker.has_method("_show_message"):
			attacker._show_message("Conseguiste madera x%d" % wood_amount)
	queue_free()
