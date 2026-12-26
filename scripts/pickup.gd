extends Area3D
# Objeto recogible del mundo (bayas, hongos, carne, herramientas, bloques, etc.).
# Al tocar al jugador, se añade al inventario y desaparece.
# Soporta lanzamiento con velocidad (throw_velocity) y metadata del stack.
# Visual: modelo 3D del item (si existe) que flota y gira como en Minecraft.

# Tipo de item que otorga.
@export var item_id: String = "bayas"
# Cantidad que otorga.
@export var amount: int = 1
# Metadata del stack (durabilidad, datos de pez, etc.).
@export var metadata: Dictionary = {}

# Rotación visual.
@export var rotate_speed: float = 2.0
# Velocidad inicial al lanzar el item al suelo.
@export var throw_velocity: Vector3 = Vector3.ZERO
# Tiempo antes de permitir recoger un item lanzado (evita recogerlo al instante).
@export var pickup_delay: float = 0.55
# Amplitud del flotado (bob) en metros.
@export var bob_amplitude: float = 0.12
# Velocidad del flotado.
@export var bob_speed: float = 2.6
# Tiempo antes de desaparecer si nadie lo recoge.
@export var despawn_seconds: float = 60.0

var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _collect_enabled: bool = true
var _landed: bool = false
var _bob_time: float = 0.0
var _visual_base_y: float = 0.0
var _visual: Node3D = null

# Modelos 3D por item (se usa el que exista).
const ITEM_MODELS := {
	"bayas": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/cherry_2.glb",
	"hongos": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/mushroom_1a.glb",
	"carne_cruda": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/meat_1.glb",
	"carne_cocida": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/meat_2.glb",
	"carne_dragon": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/meat_3.glb",
	"zanahoria": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/carrot_1.glb",
	"manzana": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/apple_1a.glb",
	"trigo": "res://assets/Ultimate Nature Pack by Quaternius/FBX/Wheat.fbx",
	"pan": "res://assets/AmiPolyGon_Food_Free_Pack/GLB/bread_2b.glb",
	"palo": "res://assets/AmiPolyGon_Food_Free_Pack/FBX/stick.obj",
	"hueso": "res://assets/AmiPolyGon_Food_Free_Pack/FBX/Bone.fbx",
	"cana_pescar": "res://assets/FreshwaterAngler_LowPoly_v1.0/exports/glb/SM_Gear_FishingRod.glb",
	"antorcha": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/torch.gltf",
	# Minerales (recojibles/arrojados).
	"hierro": "res://assets/minerales/FBX.FBX",
	"oro": "res://assets/minerales/FBX.FBX",
	"cobre": "res://assets/minerales/FBX.FBX",
	"diamante": "res://assets/minerales/map_diamante/Diamond.obj",
	# Herramientas/armas.
	"espada": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Sword.fbx",
	"espada_grande": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Sword_Big.fbx",
	"daga": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Dagger.fbx",
	"lanza": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Spear.fbx",
	"arco": "res://assets/Medieval Weapons Pack by Quaternius/FBX/Bow_Wooden.fbx",
	"hacha_madera": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/axe.gltf",
	"hacha_piedra": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/axe.gltf",
	"pico_madera": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
	"pico_piedra": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
	"pico_hierro": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/pickaxe.gltf",
	"pala_madera": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/shovel.gltf",
	"pala_piedra": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/shovel.gltf",
	"pala_hierro": "res://assets/KayKit_RPGToolsBits_1.0_FREE/Assets/gltf/shovel.gltf",
}

# Texturas por mineral (se aplican sobre el modelo de lingote).
const MINERAL_TEXTURES := {
	"hierro": "res://assets/minerales/map_iron/Metal052C_4K-PNG_Color.png",
	"oro": "res://assets/minerales/map_gold/Metal048B_4K-PNG_Color.png",
	"cobre": "res://assets/minerales/map_cobre/Metal052C_4K-PNG_Color.png",
}

func _ready() -> void:
	# Conectamos la señal de colisión por código para evitar dependencia en .tscn.
	body_entered.connect(_on_body_entered)
	# Ajustamos visual (modelo o forma).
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
	# Desaparecer tras un tiempo si no se recoge.
	despawn_seconds -= delta
	if despawn_seconds <= 0.0:
		queue_free()
		return
	if not _collect_enabled and _age >= pickup_delay:
		_collect_enabled = true
		monitoring = true
	if not _landed:
		# Gravedad simple y apoyo sobre la superficie del terreno.
		_velocity.y -= 14.0 * delta
		global_position += _velocity * delta
		var gen := _get_generator()
		if gen != null:
			var wx := int(floor(global_position.x))
			var wz := int(floor(global_position.z))
			var surface_y := float(gen.get_height(wx, wz)) + 0.45
			if global_position.y <= surface_y:
				global_position.y = surface_y
				_velocity = Vector3.ZERO
				_landed = true
		elif _age > 2.0:
			_velocity = Vector3.ZERO
			_landed = true
	# Flotado tipo Minecraft cuando está en el suelo.
	if _landed and _visual != null and is_instance_valid(_visual):
		_bob_time += delta * bob_speed
		_visual.position.y = _visual_base_y + sin(_bob_time) * bob_amplitude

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

# Ajusta la representación visual: modelo 3D si existe, si no una forma coloreada.
func _apply_visual() -> void:
	var mesh_instance := get_node_or_null("MeshInstance3D") as MeshInstance3D
	# Nodo contenedor para el visual (permite bobbing independiente).
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	# Bloques colocables: cubo pequeño.
	if item_id.begins_with("bloque_"):
		if mesh_instance != null:
			mesh_instance.visible = false
		_build_block_visual()
		return

	# Intentar cargar modelo 3D.
	var model_path := _get_model_path()
	if model_path != "" and ResourceLoader.exists(model_path):
		var res := load(model_path)
		if res is PackedScene:
			if mesh_instance != null:
				mesh_instance.visible = false
			var model := (res as PackedScene).instantiate() as Node3D
			if model != null:
				_visual.add_child(model)
				_fit_model(model)
				return
		elif res is Mesh:
			# Algunos .obj se importan como Mesh (no PackedScene).
			if mesh_instance != null:
				mesh_instance.visible = false
			var mi := MeshInstance3D.new()
			mi.mesh = res as Mesh
			_visual.add_child(mi)
			_fit_model(mi)
			return

	# Fallback: esfera/cubo coloreado según item.
	if mesh_instance != null:
		# Mover la malla existente dentro del visual para que flote.
		mesh_instance.reparent(_visual)
		mesh_instance.visible = true
		_apply_color_to_mesh(mesh_instance)
		_visual_base_y = mesh_instance.position.y
	else:
		_build_fallback_mesh()

func _get_model_path() -> String:
	if ITEM_MODELS.has(item_id):
		return String(ITEM_MODELS[item_id])
	# Pescados: usar un modelo genérico de carne/pez si no hay uno específico.
	if item_id.begins_with("pez_"):
		# No hay modelo de pez en assets; fallback a esfera coloreada.
		return ""
	return ""

# Escala/centra el modelo para que se vea como drop de Minecraft.
func _fit_model(model: Node3D) -> void:
	# Tamaño base para recojibles.
	var s := 0.9
	# Ajustes para modelos pequeños.
	if item_id in ["palo", "bayas", "hongos"]:
		s = 2.2
	model.scale = Vector3(s, s, s)
	# Centrar aproximado (levantar un poco).
	model.position = Vector3(0, 0.1, 0)
	model.rotation_degrees = Vector3(0, 0, 0)
	_visual_base_y = model.position.y
	# Aplicar textura específica para minerales (mismo modelo, distinto material).
	_apply_mineral_texture(model)

# Aplica textura/colores según el mineral (mismo modelo de lingote, distinto material).
func _apply_mineral_texture(node: Node) -> void:
	if not MINERAL_TEXTURES.has(item_id):
		return
	var tex_path: String = String(MINERAL_TEXTURES[item_id])
	if not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path)
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.35
	mat.metallic = 0.8
	if item_id == "diamante":
		mat.metallic = 0.2
		mat.roughness = 0.1
		mat.albedo_color = Color(0.7, 0.95, 1.0, 1.0)
	_apply_material_override(node, mat)

func _apply_material_override(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_override(child, mat)

# Construye un cubo pequeño para bloques.
func _build_block_visual() -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.35, 0.35)
	mi.mesh = box
	mi.position = Vector3(0, 0.2, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _color_for_item()
	mi.material_override = mat
	_visual.add_child(mi)
	_visual_base_y = mi.position.y

# Construye una esfera de fallback.
func _build_fallback_mesh() -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	mi.mesh = sphere
	mi.position = Vector3(0, 0.2, 0)
	_apply_color_to_mesh(mi)
	_visual.add_child(mi)
	_visual_base_y = mi.position.y

func _apply_color_to_mesh(mesh_instance: MeshInstance3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _color_for_item()
	match item_id:
		"hongos":
			mat.emission_enabled = true
			mat.emission = Color(0.4, 0.2, 0.8, 1.0)
			mat.emission_energy_multiplier = 0.8
	mesh_instance.material_override = mat

func _color_for_item() -> Color:
	match item_id:
		"bayas": return Color(0.9, 0.2, 0.3, 1.0)
		"hongos": return Color(0.8, 0.4, 0.2, 1.0)
		"carne_cruda": return Color(0.75, 0.25, 0.25, 1.0)
		"carne_cocida": return Color(0.45, 0.25, 0.12, 1.0)
		"antorcha": return Color(1.0, 0.8, 0.3, 1.0)
		"fibra": return Color(0.4, 0.8, 0.3, 1.0)
		"palo": return Color(0.55, 0.35, 0.15, 1.0)
		"cuerda": return Color(0.85, 0.8, 0.6, 1.0)
		"cana_pescar": return Color(0.6, 0.45, 0.2, 1.0)
		"hueso": return Color(0.9, 0.9, 0.85, 1.0)
		"trigo": return Color(0.95, 0.85, 0.25, 1.0)
		"zanahoria": return Color(1.0, 0.55, 0.1, 1.0)
		"madera", "tablas", "bloque_tabla", "bloque_madera":
			return Color(0.55, 0.35, 0.18, 1.0)
		"piedra", "bloque_piedra_labrada":
			return Color(0.6, 0.6, 0.62, 1.0)
		"hierro":
			return Color(0.75, 0.75, 0.78, 1.0)
		"carbon":
			return Color(0.2, 0.2, 0.2, 1.0)
		"arena", "bloque_arena":
			return Color(0.9, 0.82, 0.55, 1.0)
		_:
			if item_id.begins_with("pez_"):
				return Color(0.3, 0.6, 1.0, 1.0)
			return Color(1.0, 1.0, 1.0, 1.0)

# Coloca el pickup sobre la superficie del terreno.
func _snap_to_ground() -> void:
	var gen := _get_generator()
	if gen == null:
		return
	var wx: int = int(floor(global_position.x))
	var wz: int = int(floor(global_position.z))
	var surface_y: int = gen.get_height(wx, wz)
	global_position.y = float(surface_y) + 0.45
