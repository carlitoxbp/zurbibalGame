extends Area3D
# Objeto recogible del mundo (bayas, hongos, carne cruda, etc.).
# Al tocar al jugador, se añade al inventario y desaparece.

# Tipo de item que otorga.
@export var item_id: String = "bayas"
# Cantidad que otorga.
@export var amount: int = 1

# Rotación visual simple.
@export var rotate_speed: float = 2.0

func _ready() -> void:
	# Conectamos la señal de colisión por código para evitar dependencia en .tscn.
	body_entered.connect(_on_body_entered)
	# Ajustamos color según tipo.
	_apply_visual()
	# Ajustamos al suelo si hay generador disponible.
	call_deferred("_snap_to_ground")

func _process(delta: float) -> void:
	# Giro suave para que sea fácil de ver.
	rotate_y(rotate_speed * delta)

func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	if not body.is_in_group("player"):
		return
	if body.has_method("add_item"):
		body.add_item(item_id, amount)
	if body.has_method("_show_message"):
		body._show_message("Recogiste %s x%d" % [_display_name(), amount])
	queue_free()

# Nombre legible del item.
func _display_name() -> String:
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
			# Peces u otros items.
			if item_id.begins_with("pez_"):
				mat.albedo_color = Color(0.3, 0.6, 1.0, 1.0)
			else:
				mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mesh_instance.material_override = mat

# Coloca el pickup sobre la superficie del terreno.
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
	global_position.y = float(surface_y) + 0.6
