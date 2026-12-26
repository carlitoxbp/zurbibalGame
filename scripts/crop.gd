extends Node3D
# Cultivo plantado en tierra labrada.
# Crece por etapas con el tiempo y se puede cosechar al madurar.

@export var crop_type: String = "trigo" # trigo | zanahoria
@export var stage: int = 0
@export var growth_elapsed: float = 0.0

# Segundos por etapa (Minecraft-like simplificado).
const SECONDS_PER_STAGE := 180.0 # ~3 min por etapa

const CROP_DEFS := {
	"trigo": {
		"max_stage": 3,
		"seed": "semilla_trigo",
		"harvest_item": "trigo",
		"harvest_min": 1,
		"harvest_max": 2,
		"seed_min": 1,
		"seed_max": 3,
	},
	"zanahoria": {
		"max_stage": 2,
		"seed": "semilla_zanahoria",
		"harvest_item": "zanahoria",
		"harvest_min": 1,
		"harvest_max": 2,
		"seed_min": 1,
		"seed_max": 2,
	},
}

var _mesh: MeshInstance3D = null
var _body: StaticBody3D = null

func _ready() -> void:
	add_to_group("crop")
	_ensure_nodes()
	_refresh_visual()

func _ensure_nodes() -> void:
	_mesh = get_node_or_null("MeshInstance3D")
	if _mesh == null:
		_mesh = MeshInstance3D.new()
		_mesh.name = "MeshInstance3D"
		add_child(_mesh)
	_body = get_node_or_null("HitBody")
	if _body == null:
		_body = StaticBody3D.new()
		_body.name = "HitBody"
		add_child(_body)
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.6, 0.8, 0.6)
		col.shape = shape
		col.position = Vector3(0, 0.4, 0)
		_body.add_child(col)

func _process(delta: float) -> void:
	if is_mature():
		return
	# Crece de dia o con luz cercana (simplificado: siempre crece, mas lento de noche).
	var mult := 1.0
	if _is_night():
		mult = 0.35
	growth_elapsed += delta * mult
	if growth_elapsed >= SECONDS_PER_STAGE:
		growth_elapsed = 0.0
		stage += 1
		_refresh_visual()

func is_mature() -> bool:
	var def: Dictionary = CROP_DEFS.get(crop_type, CROP_DEFS["trigo"])
	return stage >= int(def.get("max_stage", 3))

func get_max_stage() -> int:
	var def: Dictionary = CROP_DEFS.get(crop_type, CROP_DEFS["trigo"])
	return int(def.get("max_stage", 3))

func _is_night() -> bool:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn != null and ("is_night" in dn):
		return bool(dn.is_night)
	return false

func _refresh_visual() -> void:
	if _mesh == null:
		return
	var max_stage := get_max_stage()
	var t := float(clampi(stage, 0, max_stage)) / float(maxi(1, max_stage))

	# Modelo low-poly simple por altura/etapa.
	var h := lerpf(0.2, 0.9, t)
	var w := lerpf(0.12, 0.35, t)
	var box := BoxMesh.new()
	box.size = Vector3(w, h, w)
	_mesh.mesh = box
	_mesh.position = Vector3(0, h * 0.5, 0)

	var mat := StandardMaterial3D.new()
	if crop_type == "zanahoria":
		# Verde arriba, naranja al madurar.
		mat.albedo_color = Color(0.2, 0.65, 0.2).lerp(Color(0.95, 0.55, 0.15), t * 0.8)
	else:
		# Trigo: verde -> amarillo.
		mat.albedo_color = Color(0.25, 0.7, 0.2).lerp(Color(0.9, 0.8, 0.25), t)
	mat.roughness = 1.0
	_mesh.material_override = mat

	# Actualizar colision al tamano visual.
	if _body != null:
		var col := _body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if col != null and col.shape is BoxShape3D:
			var shape := col.shape as BoxShape3D
			shape.size = Vector3(maxf(w, 0.4), maxf(h, 0.4), maxf(w, 0.4))
			col.position = Vector3(0, maxf(h * 0.5, 0.2), 0)

# Golpe/click: cosechar.
func take_damage(_amount: float, attacker: Node = null) -> void:
	harvest(attacker)

func harvest(attacker: Node = null) -> void:
	var def: Dictionary = CROP_DEFS.get(crop_type, CROP_DEFS["trigo"])
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("add_item"):
		if is_mature():
			var seed_count := randi_range(int(def.get("seed_min", 1)), int(def.get("seed_max", 2)))
			var item_count := randi_range(int(def.get("harvest_min", 1)), int(def.get("harvest_max", 2)))
			attacker.add_item(String(def.get("seed", "semilla_trigo")), seed_count)
			attacker.add_item(String(def.get("harvest_item", "trigo")), item_count)
			if attacker.has_method("_show_message"):
				attacker._show_message("Cosechaste %s" % crop_type)
		else:
			# Si no esta maduro, devuelve 1 semilla.
			attacker.add_item(String(def.get("seed", "semilla_trigo")), 1)
			if attacker.has_method("_show_message"):
				attacker._show_message("Cultivo inmaduro: recuperaste 1 semilla")
	queue_free()

func get_save_data() -> Dictionary:
	return {
		"crop_type": crop_type,
		"stage": stage,
		"growth_elapsed": growth_elapsed,
		"pos": [global_position.x, global_position.y, global_position.z],
	}

func load_from_data(data: Dictionary) -> void:
	crop_type = String(data.get("crop_type", crop_type))
	stage = int(data.get("stage", stage))
	growth_elapsed = float(data.get("growth_elapsed", growth_elapsed))
	_refresh_visual()
