extends Node
# Genera props de naturaleza (rocas, arbustos, plantas, flores, troncos, etc.).

@export var max_props: int = 60
@export var spawn_interval: float = 3.0
@export var min_distance: float = 6.0
@export var max_distance: float = 45.0

var _timer: float = 0.5
var props_enabled: bool = true

func _apply_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	props_enabled = bool(gs.trees_enabled)
	spawn_interval = float(gs.tree_spawn_interval)
	if not props_enabled:
		max_props = 0
	elif spawn_interval >= 7.0:
		max_props = 20
	elif spawn_interval <= 2.0:
		max_props = 90
	else:
		max_props = 60

const BASE := "res://assets/Ultimate Nature Pack by Quaternius/FBX/"

const ROCKS := [
	"Rock_1.fbx","Rock_2.fbx","Rock_3.fbx","Rock_4.fbx","Rock_5.fbx","Rock_6.fbx","Rock_7.fbx",
	"Rock_Moss_1.fbx","Rock_Moss_2.fbx","Rock_Moss_3.fbx","Rock_Moss_4.fbx","Rock_Moss_5.fbx","Rock_Moss_6.fbx","Rock_Moss_7.fbx",
	"Rock_Snow_1.fbx","Rock_Snow_2.fbx","Rock_Snow_3.fbx","Rock_Snow_4.fbx","Rock_Snow_5.fbx","Rock_Snow_6.fbx","Rock_Snow_7.fbx",
]
const PLANTS := [
	"Plant_1.fbx","Plant_1_Big.fbx","Plant_2.fbx","Plant_2_Big.fbx","Plant_3.fbx","Plant_4.fbx","Plant_5.fbx",
	"Grass.fbx","Flowers.fbx","Wheat.fbx","Corn_1.fbx","Corn_2.fbx"
]
const BUSHES := [
	"Bush_1.fbx","Bush_2.fbx","BushBerries_1.fbx","BushBerries_2.fbx","Bush_Snow_1.fbx","Bush_Snow_2.fbx"
]
const WOOD := [
	"WoodLog.fbx","TreeStump.fbx","WoodLog_Moss.fbx","TreeStump_Moss.fbx","WoodLog_Snow.fbx","TreeStump_Snow.fbx"
]
const PALMS := [
	"PalmTree_1.fbx","PalmTree_2.fbx","PalmTree_3.fbx","PalmTree_4.fbx"
]
const CACTI := [
	"Cactus_1.fbx","Cactus_2.fbx","Cactus_3.fbx","Cactus_4.fbx","Cactus_5.fbx","CactusFlower_1.fbx","CactusFlowers_2.fbx","CactusFlowers_3.fbx","CactusFlowers_4.fbx","CactusFlowers_5.fbx"
]
const LILYPADS := [
	"Lilypad.fbx"
]

# Pastos usados como algas bajo el agua.
const ALGAE := [
	"Grass.fbx", "Grass_2.fbx", "Grass_Short.fbx"
]

func _process(delta: float) -> void:
	_apply_settings()
	if not props_enabled:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = spawn_interval

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return

	var props := get_tree().get_nodes_in_group("nature_prop")
	if props.size() >= max_props:
		return

	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	for i in range(10):
		var angle := randf() * TAU
		var dist := randf_range(min_distance, max_distance)
		var wx := int(floor(player.global_position.x + cos(angle) * dist))
		var wz := int(floor(player.global_position.z + sin(angle) * dist))
		var surface_y: int = gen.get_height(wx, wz)
		var biome: int = gen.get_biome(wx, wz)

		# En agua/oceano: colocar "algas" (grass) en el fondo marino.
		if surface_y <= WorldGenerator.SEA_LEVEL:
			# Solo en agua poco profunda para que se vea.
			if surface_y < WorldGenerator.SEA_LEVEL - 8:
				continue
			var algae := _pick_algae()
			if algae.is_empty():
				continue
			var apath: String = BASE + String(algae["file"])
			if not ResourceLoader.exists(apath):
				continue
			var apos := Vector3(float(wx) + 0.5, float(surface_y), float(wz) + 0.5)
			if _is_too_close(apos, 2.0):
				continue
			_spawn_prop(apath, apos, float(algae.get("scale", 1.0)))
			return

		var pick = _pick_prop(biome)
		if pick.is_empty():
			continue
		var path: String = BASE + String(pick["file"])
		if not ResourceLoader.exists(path):
			continue

		var pos := Vector3(float(wx) + 0.5, float(surface_y), float(wz) + 0.5)
		if _is_too_close(pos, 2.5):
			continue
		_spawn_prop(path, pos, float(pick.get("scale", 1.0)))
		return

func _pick_algae() -> Dictionary:
	# Algas: pastos cortos para simular vegetacion submarina.
	var file := String(ALGAE[randi() % ALGAE.size()])
	return {"file": file, "scale": randf_range(0.8, 1.4)}

func _pick_prop(biome: int) -> Dictionary:
	var roll := randf()
	match biome:
		WorldGenerator.Biome.MONTANA:
			if roll < 0.55:
				return {"file": ROCKS[randi() % ROCKS.size()], "scale": randf_range(1.0, 2.2)}
			elif roll < 0.75:
				return {"file": WOOD[randi() % WOOD.size()], "scale": 1.0}
			elif roll < 0.9:
				return {"file": PLANTS[randi() % PLANTS.size()], "scale": 1.0}
			else:
				return {"file": BUSHES[randi() % BUSHES.size()], "scale": 1.0}
		WorldGenerator.Biome.PRADERA:
			if roll < 0.2:
				return {"file": ROCKS[randi() % ROCKS.size()], "scale": randf_range(0.8, 1.4)}
			elif roll < 0.5:
				return {"file": PLANTS[randi() % PLANTS.size()], "scale": 1.0}
			elif roll < 0.7:
				return {"file": BUSHES[randi() % BUSHES.size()], "scale": 1.0}
			elif roll < 0.85:
				return {"file": WOOD[randi() % WOOD.size()], "scale": 1.0}
			else:
				return {"file": "Flowers.fbx", "scale": 1.0}
		WorldGenerator.Biome.BOSQUE:
			if roll < 0.2:
				return {"file": ROCKS[randi() % ROCKS.size()], "scale": randf_range(0.8, 1.6)}
			elif roll < 0.45:
				return {"file": PLANTS[randi() % PLANTS.size()], "scale": 1.0}
			elif roll < 0.7:
				return {"file": BUSHES[randi() % BUSHES.size()], "scale": 1.0}
			elif roll < 0.9:
				return {"file": WOOD[randi() % WOOD.size()], "scale": 1.0}
			else:
				return {"file": "Flowers.fbx", "scale": 1.0}
		WorldGenerator.Biome.PLAYA:
			if roll < 0.45:
				return {"file": ROCKS[randi() % ROCKS.size()], "scale": randf_range(0.8, 1.6)}
			elif roll < 0.7:
				return {"file": PALMS[randi() % PALMS.size()], "scale": 1.0}
			elif roll < 0.9:
				return {"file": CACTI[randi() % CACTI.size()], "scale": 0.9}
			else:
				return {"file": PLANTS[randi() % PLANTS.size()], "scale": 0.9}
		_:
			return {"file": ROCKS[0], "scale": 1.0}

func _is_too_close(pos: Vector3, min_dist: float) -> bool:
	for p in get_tree().get_nodes_in_group("nature_prop"):
		if p == null or not is_instance_valid(p):
			continue
		if p is Node3D and p.global_position.distance_to(pos) < min_dist:
			return true
	for t in get_tree().get_nodes_in_group("tree_node"):
		if t == null or not is_instance_valid(t):
			continue
		if t is Node3D and t.global_position.distance_to(pos) < min_dist:
			return true
	return false

func _spawn_prop(path: String, pos: Vector3, p_scale: float) -> void:
	var scene: PackedScene = load("res://scenes/NatureProp.tscn")
	if scene == null:
		return
	var prop := scene.instantiate()
	prop.set("prop_path", path)
	prop.set("prop_scale", p_scale)
	prop.global_position = pos
	prop.add_to_group("nature_prop")
	get_tree().current_scene.add_child(prop)
