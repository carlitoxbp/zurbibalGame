extends Area3D
# Objeto recogible del mundo (bayas, hongos, carne cruda, items tirados, etc.).
# Al tocar al jugador, se añade al inventario y desaparece.
# Soporta lanzamiento con velocidad (throw_velocity) y metadata del stack.

# Tipo de item que otorga.
@export var item_id: String = "bayas"
# Cantidad que otorga.
@export var amount: int = 1
# Metadata del stack (durabilidad, datos de pez, etc.).
@export var metadata: Dictionary = {}

# Rotación visual simple.
@export var rotate_speed: float = 2.0
# Velocidad inicial al lanzar el item al suelo.
@export var throw_velocity: Vector3 = Vector3.ZERO
# Tiempo antes de permitir recoger un item lanzado (evita recogerlo al instante).
@export var pickup_delay: float = 0.55

var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _collect_enabled: bool = true
var _landed: bool = false

func _ready() -> void:
	# Conectamos la señal de colisión por código para evitar dependencia en .tscn.
	body_entered.connect(_on_body_entered)
	# Ajustamos color según tipo.
	_apply_visual()
	_velocity = throw_velocity
	_collect_enabled = _velocity.length_squared() < 0.01
	_landed = _collect_enabled
	if not _collect_enabled:
		monitoring = false
		call_deferred("_snap_to_ground_if_static")
	else:
		call_deferred("_snap_to_ground")

func _snap_to_ground_if_static() -> void:
	# Los items lanzados simulan su caída; solo los estáticos se ajustan al spawn.
	if _landed:
		_snap_to_ground()

func _physics_process(delta: float) -> void:
	# Giro suave para que sea fácil de ver.
	rotate_y(rotate_speed * delta)
	_age += delta
	if not _collect_enabled and _age >= pickup_delay:
		_collect_enabled = true
		monitoring = true
	if _landed:
		return
	# Gravedad simple y apoyo sobre la superficie del terreno.
	_velocity.y -= 14.0 * delta
	global_position += _velocity * delta
	var gen := _get_generator()
	if gen != null:
		var wx := int(floor(global_position.x))
		var wz := int(floor(global_position.z))
		var surface_y := float(gen.get_height(wx, wz)) + 0.4
		if global_position.y <= surface_y:
			global_position.y = surface_y
			_velocity = Vector3.ZERO
			_landed = true
	elif _age > 2.0:
		_velocity = Vector3.ZERO
		_landed = true

func _on_body_entered(body: Node) -> void:
	if body == null or not _collect_enabled:
		return
	if not body.is_in_group("player"):
		return
	if body.has_method("add_item"):
		body.add_item(item_id, amount, metadata)
	if body.has_method("_show_message"):
		body._show_message("Recogiste %s x%d" % [_display_name(), amount])
	queue_free()

func _get_generator() -> WorldGenerator:
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return null
	return chunk_manager.get_generator() as WorldGenerator

# Nombre legible del item.
func _display_name() -> String:
	var db_name := ItemDatabase.get_item_name(item_id)
	if db_name != "" and db_name != item_id:
		return db_name.to_lower()
	match item_id:
		"bayas": return "bayas"
		"hongos": return "hongos"
		"carne_cruda": return "carne cruda"
		"carne_cocida": return "carne cocida"
		"antorcha": return "antorcha"
		"fibra": return "fibra"
		"palo": return "palo"
		"cuerda": return "cuerda"
		"cana_pescar": return "caña de pescar"
		"hueso": return "hueso"
		"trigo": return "trigo"
		"zanahoria": return "zanahoria"
		_:
			if item_id.begins_with("pez_"):
				return item_id.replace("pez_", "pez ").replace("_", " ")
			return item_id

# Ajusta el color del mesh según el tipo de item.
func _apply_visual() -> void:
	var mesh_instance := get_node_or_null("MeshInstance3D")
	if mesh_instance == null or not (mesh_instance is MeshInstance3D):
		return
	var mat := StandardMaterial3D.new()
	match item_id:
		"bayas":
			mat.albedo_color = Color(0.9, 0.2, 0.3, 1.0)
		"hongos":
			mat.albedo_color = Color(0.8, 0.4, 0.2, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.4, 0.2, 0.8, 1.0)
			mat.emission_energy_multiplier = 0.8
		"carne_cruda":
			mat.albedo_color = Color(0.75, 0.25, 0.25, 1.0)
		"carne_cocida":
			mat.albedo_color = Color(0.45, 0.25, 0.12, 1.0)
		"antorcha":
			mat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
		"fibra":
			mat.albedo_color = Color(0.4, 0.8, 0.3, 1.0)
		"palo":
			mat.albedo_color = Color(0.55, 0.35, 0.15, 1.0)
		"cuerda":
			mat.albedo_color = Color(0.85, 0.8, 0.6, 1.0)
		"cana_pescar":
			mat.albedo_color = Color(0.6, 0.45, 0.2, 1.0)
		"hueso":
			mat.albedo_color = Color(0.9, 0.9, 0.85, 1.0)
		"trigo":
			mat.albedo_color = Color(0.95, 0.85, 0.25, 1.0)
		"zanahoria":
			mat.albedo_color = Color(1.0, 0.55, 0.1, 1.0)
		_:
			if item_id.begins_with("pez_"):
				mat.albedo_color = Color(0.3, 0.6, 1.0, 1.0)
			else:
				mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mesh_instance.material_override = mat

# Coloca el pickup sobre la superficie del terreno.
func _snap_to_ground() -> void:
	var gen := _get_generator()
	if gen == null:
		return
	var wx: int = int(floor(global_position.x))
	var wz: int = int(floor(global_position.z))
	var surface_y: int = gen.get_height(wx, wz)
	global_position.y = float(surface_y) + 0.6
