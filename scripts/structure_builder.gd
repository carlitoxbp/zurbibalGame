extends Node3D
# Constructor de estructuras r?pidas (pared, piso, techo, columna, marco).
# Se activa con G o desde UI.

@export var grid_size: float = 1.0
@export var place_range: float = 6.0

enum ShapeMode { WALL, FLOOR, ROOF, COLUMN, FRAME }

var active: bool = false
var shape_mode: int = ShapeMode.WALL
var size_x: int = 4
var size_y: int = 3
var size_z: int = 1

var _preview_root: Node3D = null

func _ready() -> void:
	add_to_group("structure_builder")
	_preview_root = Node3D.new()
	_preview_root.name = "StructurePreview"
	add_child(_preview_root)

func _process(_delta: float) -> void:
	if not active:
		_clear_preview()
		return
	_update_preview()

func toggle_active() -> void:
	active = not active
	if not active:
		_clear_preview()
		var p := _get_player()
		if p and p.has_method("_show_message"):
			p._show_message("Modo estructura: OFF")
	else:
		var p := _get_player()
		if p and p.has_method("_show_message"):
			p._show_message("Modo estructura: ON (%s). Clic der confirma, G cancela." % _shape_name())

func set_shape_mode(mode: int) -> void:
	shape_mode = mode

func set_dimensions(x: int, y: int, z: int) -> void:
	size_x = clampi(x, 1, 12)
	size_y = clampi(y, 1, 12)
	size_z = clampi(z, 1, 12)

func get_info_text() -> String:
	return "Estructura: %s (%dx%dx%d)" % [_shape_name(), size_x, size_y, size_z]

func _shape_name() -> String:
	match shape_mode:
		ShapeMode.WALL: return "Pared"
		ShapeMode.FLOOR: return "Piso"
		ShapeMode.ROOF: return "Techo"
		ShapeMode.COLUMN: return "Columna"
		ShapeMode.FRAME: return "Marco"
		_: return "Estructura"

# Calcula posiciones locales de la estructura.
func _get_structure_offsets() -> Array[Vector3]:
	var result: Array[Vector3] = []
	match shape_mode:
		ShapeMode.WALL:
			for y in range(size_y):
				for x in range(size_x):
					result.append(Vector3(x, y, 0))
		ShapeMode.FLOOR:
			for z in range(size_z):
				for x in range(size_x):
					result.append(Vector3(x, 0, z))
		ShapeMode.ROOF:
			for z in range(size_z):
				for x in range(size_x):
					result.append(Vector3(x, size_y - 1, z))
		ShapeMode.COLUMN:
			for y in range(size_y):
				result.append(Vector3(0, y, 0))
		ShapeMode.FRAME:
			for y in range(size_y):
				for x in range(size_x):
					var border := (x == 0 or x == size_x - 1 or y == 0 or y == size_y - 1)
					if border:
						result.append(Vector3(x, y, 0))
		_:
			result.append(Vector3.ZERO)
	return result

# Obtiene base de colocaci?n desde raycast.
func _get_base_position() -> Dictionary:
	var player := _get_player()
	if player == null or not ("camera" in player):
		return {}
	var camera: Camera3D = player.camera
	if camera == null:
		return {}
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var range := place_range
	# En 3ra persona, compensar cámara detrás del jugador.
	if "_third_person" in player and bool(player._third_person):
		range = place_range + camera.position.z + 1.0
		origin = (player as Node3D).global_position + Vector3(0, 1.2, 0)
	var end: Vector3 = origin + dir * range
	var world := camera.get_world_3d()
	if world == null:
		return {}
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [player]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	var raw := point + normal * (grid_size * 0.5)
	var base := Vector3(
		roundf(raw.x / grid_size) * grid_size,
		roundf(raw.y / grid_size) * grid_size,
		roundf(raw.z / grid_size) * grid_size
	)
	return {"base": base, "normal": normal}

func _update_preview() -> void:
	_clear_preview()
	var data := _get_base_position()
	if data.is_empty():
		return
	var base: Vector3 = data["base"]
	var player := _get_player()
	var item_id := _get_selected_item(player)
	var color := Color(0.3, 1.0, 0.3, 0.35)
	if item_id == "":
		color = Color(1.0, 0.3, 0.3, 0.35)

	var offsets := _get_structure_offsets()
	for off in offsets:
		var pos := base + off * grid_size
		var ghost := _make_ghost(Vector3(grid_size, grid_size, grid_size), color)
		ghost.global_position = pos
		_preview_root.add_child(ghost)

func _clear_preview() -> void:
	if _preview_root == null:
		return
	for c in _preview_root.get_children():
		c.queue_free()

# Crea un mesh fantasma semitransparente (sin depender de otras clases).
func _make_ghost(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_instance.material_override = mat
	return mesh_instance

# Confirma y coloca la estructura.
func confirm_build() -> bool:
	if not active:
		return false
	var player := _get_player()
	if player == null:
		return false
	var item_id := _get_selected_item(player)
	var placer := get_tree().get_first_node_in_group("block_placer")
	if placer == null or not placer.has_method("is_buildable_item") or not placer.is_buildable_item(item_id):
		if player.has_method("_show_message"):
			player._show_message("Selecciona un bloque construible en la hotbar.")
		return false

	var data := _get_base_position()
	if data.is_empty():
		if player.has_method("_show_message"):
			player._show_message("Apunta a una superficie para construir.")
		return false
	var base: Vector3 = data["base"]
	var offsets := _get_structure_offsets()
	var needed := offsets.size()
	if player.get_item_count(item_id) < needed:
		if player.has_method("_show_message"):
			player._show_message("No tienes suficientes bloques (%d/%d)." % [player.get_item_count(item_id), needed])
		return false

	# Validar todas las posiciones primero.
	for off in offsets:
		var pos := base + off * grid_size
		if not _can_place_at(pos, player):
			if player.has_method("_show_message"):
				player._show_message("No se puede construir: hay colisi?n u ocupaci?n.")
			return false

	# Colocar.
	for off in offsets:
		var pos := base + off * grid_size
		_place_block(item_id, pos)

	player.add_item(item_id, -needed)
	if player.has_method("_show_message"):
		player._show_message("Estructura construida: %s (%d bloques)" % [_shape_name(), needed])
	return true

func _can_place_at(pos: Vector3, player: Node) -> bool:
	# Evitar colisi?n con jugador.
	if player is Node3D:
		var ppos := (player as Node3D).global_position
		var player_min := ppos + Vector3(-0.4, 0.0, -0.4)
		var player_max := ppos + Vector3(0.4, 1.8, 0.4)
		var block_min := pos - Vector3(grid_size * 0.5, grid_size * 0.5, grid_size * 0.5)
		var block_max := pos + Vector3(grid_size * 0.5, grid_size * 0.5, grid_size * 0.5)
		if _aabb_intersects(player_min, player_max, block_min, block_max):
			return false

	for b in get_tree().get_nodes_in_group("build_block"):
		if b is Node3D and b.global_position.distance_to(pos) < (grid_size * 0.45):
			return false

	var vp := get_viewport()
	if vp == null or vp.world_3d == null:
		return false
	var space := vp.world_3d.direct_space_state
	if space == null:
		return false
	var params := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(grid_size * 0.95, grid_size * 0.95, grid_size * 0.95)
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, pos)
	params.collide_with_areas = false
	params.collide_with_bodies = true
	var hits := space.intersect_shape(params, 4)
	for h in hits:
		var c: Object = h.get("collider")
		if c == null:
			continue
		if c is Node and c.is_in_group("build_block"):
			return false
		if c is Node and (c.is_in_group("player") or c.is_in_group("enemy") or c.is_in_group("animal")):
			return false
	return true

func _aabb_intersects(min_a: Vector3, max_a: Vector3, min_b: Vector3, max_b: Vector3) -> bool:
	return (min_a.x <= max_b.x and max_a.x >= min_b.x) and (min_a.y <= max_b.y and max_a.y >= min_b.y) and (min_a.z <= max_b.z and max_a.z >= min_b.z)

func _place_block(item_id: String, pos: Vector3) -> void:
	var block := StaticBody3D.new()
	block.add_to_group("build_block")
	block.set_meta("block_item_id", item_id)
	block.name = "BuildBlock_%s" % item_id
	block.global_position = pos

	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(grid_size, grid_size, grid_size)
	mesh_instance.mesh = box
	var mat := StandardMaterial3D.new()
	var color := Color(0.72, 0.52, 0.28, 1.0)
	if item_id == "bloque_piedra_labrada":
		color = Color(0.62, 0.62, 0.65, 1.0)
	elif item_id == "bloque_madera":
		color = Color(0.45, 0.30, 0.15, 1.0)
	elif item_id == "bloque_arena":
		color = Color(0.86, 0.78, 0.55, 1.0)
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	block.add_child(mesh_instance)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(grid_size, grid_size, grid_size)
	col.shape = shape
	block.add_child(col)

	get_tree().current_scene.add_child(block)

func _get_player() -> Node:
	return get_tree().get_first_node_in_group("player")

func _get_selected_item(player: Node) -> String:
	if player == null:
		return ""
	if "hotbar_slots" in player and "selected_slot" in player:
		var slots = player.hotbar_slots
		var idx = int(player.selected_slot)
		if idx >= 0 and idx < slots.size():
			return String(slots[idx])
	return ""
