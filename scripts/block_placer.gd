extends Node3D
# Sistema de colocaci?n de bloques (modo bloque a bloque).
# - Raycast desde c?mara
# - Vista previa fantasma
# - Clic derecho coloca, clic izquierdo rompe (bloques colocados)

@export var place_range: float = 6.0
@export var grid_size: float = 1.0

const BUILDABLE_BLOCKS := {
	"bloque_tabla": {"color": Color(0.72, 0.52, 0.28, 1.0)},
	"bloque_piedra_labrada": {"color": Color(0.62, 0.62, 0.65, 1.0)},
	"bloque_madera": {"color": Color(0.45, 0.30, 0.15, 1.0)},
	"bloque_arena": {"color": Color(0.86, 0.78, 0.55, 1.0)},
	"tierra_furrow": {"color": Color(0.38, 0.24, 0.12, 1.0)},
}

var _ghost: Node3D = null
var _ghost_mesh: MeshInstance3D = null
var _ghost_visible := false
var _last_target_pos: Vector3 = Vector3.ZERO
var _last_has_target := false
var _last_normal: Vector3 = Vector3.UP

func _ready() -> void:
	add_to_group("block_placer")
	_create_ghost()

func _process(_delta: float) -> void:
	_update_preview()

func is_buildable_item(item_id: String) -> bool:
	return BUILDABLE_BLOCKS.has(item_id)

# Actualiza la vista previa fantasma.
func _update_preview() -> void:
	var player := _get_player()
	if player == null:
		_hide_ghost()
		return
	var item_id := _get_selected_item(player)
	if not is_buildable_item(item_id):
		_hide_ghost()
		return

	var hit := _raycast_from_camera()
	if hit.is_empty():
		_hide_ghost()
		return

	var pos := _get_place_position(hit)
	if not _can_place_at(pos, player):
		# Mostrar fantasma rojo si no se puede.
		_show_ghost(pos, item_id, false)
		_last_has_target = true
		_last_target_pos = pos
		_last_normal = hit.get("normal", Vector3.UP)
		return

	_show_ghost(pos, item_id, true)
	_last_has_target = true
	_last_target_pos = pos
	_last_normal = hit.get("normal", Vector3.UP)

# Intenta colocar bloque (clic derecho).
func try_place_selected() -> bool:
	var player := _get_player()
	if player == null:
		return false
	var item_id := _get_selected_item(player)
	if not is_buildable_item(item_id):
		return false
	if not player.has_method("get_item_count") or player.get_item_count(item_id) <= 0:
		_show_msg(player, "No tienes bloques de ese tipo.")
		return false

	var hit := _raycast_from_camera()
	if hit.is_empty():
		_show_msg(player, "Apunta a una superficie para colocar.")
		return false
	var pos := _get_place_position(hit)
	if not _can_place_at(pos, player):
		_show_msg(player, "No puedes colocar aqu? (ocupado o colisi?n).")
		return false

	_place_block(item_id, pos)
	player.add_item(item_id, -1)
	_show_msg(player, "Bloque colocado: %s" % ItemDatabase.get_item_name(item_id))
	return true

# Intenta romper bloque colocado (clic izquierdo).
func try_break_target() -> bool:
	var hit := _raycast_from_camera()
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider")
	if collider == null:
		return false
	# Solo romper bloques colocados por construcción.
	if collider is Node and collider.is_in_group("build_block"):
		var player := _get_player()
		if player == null:
			return false
		var tool := ""
		if "hotbar_slots" in player and "selected_slot" in player:
			tool = String(player.hotbar_slots[player.selected_slot])
		# Requiere pico o hacha para romper bloques colocados.
		if not ItemDatabase.is_pickaxe(tool) and not ItemDatabase.is_axe(tool):
			_show_msg(player, "Necesitas un pico o hacha para romper este bloque.")
			return true
		var block_item := ""
		if collider.has_meta("block_item_id"):
			block_item = String(collider.get_meta("block_item_id"))
		if block_item == "":
			block_item = "bloque_tabla"
		if player.has_method("add_item"):
			player.add_item(block_item, 1)
		_show_msg(player, "Bloque recogido: %s" % ItemDatabase.get_item_name(block_item))
		collider.queue_free()
		return true
	return false

# Coloca un bloque en el mundo.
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
	var color: Color = BUILDABLE_BLOCKS.get(item_id, {}).get("color", Color(0.7, 0.7, 0.7, 1.0))
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	block.add_child(mesh_instance)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(grid_size, grid_size, grid_size)
	col.shape = shape
	block.add_child(col)

	# Guardar item id como propiedad script-less via metadata y un script simple no necesario.
	block.set_script(null)
	# Usamos metadata para identificar.
	block.set_meta("block_item_id", item_id)

	# Para poder leer block_item_id como propiedad desde otros scripts, a?adimos un script ligero inline no es posible.
	# Usamos un Node con metadata + grupo; try_break_target ya lee metadata.

	get_tree().current_scene.add_child(block)

	# Ajuste: adjuntar referencia por metadata.
	block.set_meta("block_item_id", item_id)

# Comprueba si se puede colocar.
func _can_place_at(pos: Vector3, player: Node) -> bool:
	# Evitar colisi?n con jugador.
	if player is Node3D:
		var ppos := (player as Node3D).global_position
		# Caja simple del jugador.
		var player_min := ppos + Vector3(-0.4, 0.0, -0.4)
		var player_max := ppos + Vector3(0.4, 1.8, 0.4)
		var block_min := pos - Vector3(grid_size * 0.5, grid_size * 0.5, grid_size * 0.5)
		var block_max := pos + Vector3(grid_size * 0.5, grid_size * 0.5, grid_size * 0.5)
		if _aabb_intersects(player_min, player_max, block_min, block_max):
			return false

	# Evitar ocupar bloque ya colocado.
	for b in get_tree().get_nodes_in_group("build_block"):
		if b is Node3D and b.global_position.distance_to(pos) < (grid_size * 0.45):
			return false

	# Evitar colocar dentro de colisiones s?lidas (terreno/otros).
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
		# Ignorar terreno/est?ticos del mundo para permitir colocar sobre el suelo.
		# (la posici?n ya se calcula adyacente a la cara golpeada)
		if c is Node and (c.is_in_group("player") or c.is_in_group("enemy") or c.is_in_group("animal")):
			return false
	return true

func _aabb_intersects(min_a: Vector3, max_a: Vector3, min_b: Vector3, max_b: Vector3) -> bool:
	return (min_a.x <= max_b.x and max_a.x >= min_b.x) and (min_a.y <= max_b.y and max_a.y >= min_b.y) and (min_a.z <= max_b.z and max_a.z >= min_b.z)

# Raycast desde c?mara.
func _raycast_from_camera() -> Dictionary:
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
	if player.has_method("get") and bool(player.get("_third_person")):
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
	return space.intersect_ray(query)

# Calcula posici?n de colocaci?n (adyacente a la cara apuntada), en grilla.
func _get_place_position(hit: Dictionary) -> Vector3:
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	# Peque?o offset hacia afuera de la superficie.
	var raw := point + normal * (grid_size * 0.5)
	return Vector3(
		roundf(raw.x / grid_size) * grid_size,
		roundf(raw.y / grid_size) * grid_size,
		roundf(raw.z / grid_size) * grid_size
	)

func _create_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.name = "GhostPreview"
	add_child(_ghost)
	_ghost_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(grid_size, grid_size, grid_size)
	_ghost_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 1.0, 0.3, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_mesh.material_override = mat
	_ghost.add_child(_ghost_mesh)
	_ghost.visible = false

func _show_ghost(pos: Vector3, item_id: String, can_place: bool) -> void:
	if _ghost == null:
		return
	_ghost.visible = true
	_ghost.global_position = pos
	var mat := _ghost_mesh.material_override as StandardMaterial3D
	if mat != null:
		var base: Color = BUILDABLE_BLOCKS.get(item_id, {}).get("color", Color(0.7,0.7,0.7,1.0))
		if can_place:
			mat.albedo_color = Color(base.r, base.g, base.b, 0.35)
		else:
			mat.albedo_color = Color(1.0, 0.2, 0.2, 0.35)

func _hide_ghost() -> void:
	if _ghost != null:
		_ghost.visible = false
	_last_has_target = false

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

func _show_msg(player: Node, text: String) -> void:
	if player != null and player.has_method("_show_message"):
		player._show_message(text)
