class_name TerrainManager
extends Node3D
# Gestor de terreno low-poly procedural.
# Reemplaza el terreno voxel por una malla low-poly por chunks.
# Mantiene la interfaz usada por el resto del juego (get_generator, is_chunk_loaded_at).

@export var render_radius: int = 4
@export var world_seed: int = 1337
@export var max_chunks_per_frame: int = 1

# Tamaño de chunk en unidades del mundo.
const CHUNK_SIZE: int = 24
# Resolución de la malla por chunk (número de quads por lado).
const CHUNK_RES: int = 10

var generator: WorldGenerator
var _chunks: Dictionary = {}
var _pending: Dictionary = {}
var _completed_results: Array = []
var _mutex: Mutex = Mutex.new()
var _player: Node3D = null
var _last_player_chunk: Vector2i = Vector2i(999999, 999999)
var _task_ids: Array[int] = []
var _exiting: bool = false
var _seed_generation_id: int = 0

# Ediciones de terreno (altura por columna). Clave "x,z" -> int.
var _height_overrides: Dictionary = {}
var _overrides_mutex: Mutex = Mutex.new()
var _chunk_versions: Dictionary = {} # Vector2i -> int

func _ready() -> void:
	add_to_group("chunk_manager") # Compatibilidad con scripts existentes.
	# Usar semilla compartida en online.
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.is_online:
		world_seed = int(net.world_seed)
	generator = WorldGenerator.new(world_seed)
	_player = get_tree().get_first_node_in_group("player")
	_update_chunks(true)

var _seed_synced: bool = false

func _process(_delta: float) -> void:
	# En cliente online, esperar semilla del host antes de generar.
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.is_online and not net.is_host and not _seed_synced:
		if int(net.world_seed) != 0:
			world_seed = int(net.world_seed)
			generator = WorldGenerator.new(world_seed)
			_seed_synced = true
		else:
			return
	elif not _seed_synced:
		_seed_synced = true
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	_apply_completed_results()
	_update_chunks(false)

func _update_chunks(force: bool) -> void:
	if _player == null:
		return
	var player_chunk := world_to_chunk(_player.global_position)
	if not force and player_chunk == _last_player_chunk:
		return
	_last_player_chunk = player_chunk

	var wanted: Dictionary = {}
	var to_load: Array[Vector2i] = []
	for dz in range(-render_radius, render_radius + 1):
		for dx in range(-render_radius, render_radius + 1):
			if dx * dx + dz * dz > render_radius * render_radius:
				continue
			var pos := Vector2i(player_chunk.x + dx, player_chunk.y + dz)
			wanted[pos] = true
			if not _chunks.has(pos) and not _pending.has(pos):
				to_load.append(pos)

	to_load.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - player_chunk.x) * (a.x - player_chunk.x) + (a.y - player_chunk.y) * (a.y - player_chunk.y)
		var db: int = (b.x - player_chunk.x) * (b.x - player_chunk.x) + (b.y - player_chunk.y) * (b.y - player_chunk.y)
		return da < db
	)

	for pos in to_load:
		_enqueue_chunk_generation(pos)

	for key: Vector2i in _chunks.keys():
		if not wanted.has(key):
			_unload_chunk(key)

func world_to_chunk(world_pos: Vector3) -> Vector2i:
	return Vector2i(floori(world_pos.x / float(CHUNK_SIZE)), floori(world_pos.z / float(CHUNK_SIZE)))

func _enqueue_chunk_generation(chunk_pos: Vector2i) -> void:
	_pending[chunk_pos] = true
	var pos := chunk_pos
	var seed_value := world_seed
	var ver := int(_chunk_versions.get(pos, 0))
	var gen_id := _seed_generation_id
	_overrides_mutex.lock()
	var overrides_copy := _height_overrides.duplicate(true)
	_overrides_mutex.unlock()
	var task_id: int = WorkerThreadPool.add_task(func() -> void:
		_generate_chunk_thread(seed_value, pos, overrides_copy, ver, gen_id)
	)
	_task_ids.append(task_id)

func _generate_chunk_thread(seed_value: int, chunk_pos: Vector2i, overrides: Dictionary, version: int, gen_id: int) -> void:
	var local_gen := WorldGenerator.new(seed_value)
	local_gen.height_overrides = overrides
	var mesh_data := _build_chunk_mesh(local_gen, chunk_pos)
	if _exiting:
		return
	_mutex.lock()
	_completed_results.append({"pos": chunk_pos, "mesh": mesh_data, "version": version, "gen_id": gen_id})
	_mutex.unlock()

func _apply_completed_results() -> void:
	var count := 0
	while count < max_chunks_per_frame:
		_mutex.lock()
		if _completed_results.is_empty():
			_mutex.unlock()
			break
		var result: Dictionary = _completed_results.pop_front()
		_mutex.unlock()

		var pos: Vector2i = result["pos"]
		var ver := int(result.get("version", 0))
		var gen_id := int(result.get("gen_id", _seed_generation_id))
		# Ignorar resultados de una semilla/generacion anterior.
		if gen_id != _seed_generation_id:
			_pending.erase(pos)
			count += 1
			continue
		# Si hay una version mas nueva, descartar resultado viejo.
		if ver != int(_chunk_versions.get(pos, 0)):
			_pending.erase(pos)
			count += 1
			continue
		_pending.erase(pos)
		if not _is_chunk_wanted(pos):
			count += 1
			continue
		# Si ya existe (regeneración), reemplazar manteniendo colisión hasta tener el nuevo.
		if _chunks.has(pos):
			_unload_chunk(pos)
		_create_chunk_node(pos, result["mesh"])
		count += 1

func _is_chunk_wanted(chunk_pos: Vector2i) -> bool:
	if _player == null:
		return true
	var player_chunk := world_to_chunk(_player.global_position)
	var dx: int = chunk_pos.x - player_chunk.x
	var dz: int = chunk_pos.y - player_chunk.y
	return (dx * dx + dz * dz) <= render_radius * render_radius

func _unload_chunk(chunk_pos: Vector2i) -> void:
	if not _chunks.has(chunk_pos):
		return
	var entry: Dictionary = _chunks[chunk_pos]
	var node: Node3D = entry.get("node", null)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_chunks.erase(chunk_pos)

func _create_chunk_node(chunk_pos: Vector2i, mesh_data: Dictionary) -> void:
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_pos.x, chunk_pos.y]
	chunk_root.position = Vector3(chunk_pos.x * CHUNK_SIZE, 0, chunk_pos.y * CHUNK_SIZE)
	add_child(chunk_root)

	var arrays = mesh_data.get("arrays", null)
	if arrays != null:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		# Iluminacion normal (PER_PIXEL) para que la linterna/luces afecten al suelo.
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.roughness = 1.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(mi)

	# Agua como malla separada (evita z-fighting y permite material propio).
	var water_arrays = mesh_data.get("water_arrays", null)
	if water_arrays != null:
		var wmesh := ArrayMesh.new()
		wmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
		var wmat := StandardMaterial3D.new()
		wmat.vertex_color_use_as_albedo = true
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		wmat.roughness = 0.08
		wmat.metallic = 0.0
		wmat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		wmesh.surface_set_material(0, wmat)
		var wmi := MeshInstance3D.new()
		wmi.name = "Water"
		wmi.mesh = wmesh
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(wmi)

	var collision_faces: PackedVector3Array = mesh_data.get("collision_faces", PackedVector3Array())
	if not collision_faces.is_empty():
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(collision_faces)
		col.shape = shape
		body.add_child(col)
		chunk_root.add_child(body)

# Construye la malla low-poly de un chunk.
func _build_chunk_mesh(gen: WorldGenerator, chunk_pos: Vector2i) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var collision := PackedVector3Array()

	var step: float = float(CHUNK_SIZE) / float(CHUNK_RES)
	var origin_x: int = chunk_pos.x * CHUNK_SIZE
	var origin_z: int = chunk_pos.y * CHUNK_SIZE

	for z in range(CHUNK_RES):
		for x in range(CHUNK_RES):
			var x0: float = float(x) * step
			var z0: float = float(z) * step
			var x1: float = x0 + step
			var z1: float = z0 + step

			var p00 := _point(gen, origin_x, origin_z, x0, z0)
			var p10 := _point(gen, origin_x, origin_z, x1, z0)
			var p01 := _point(gen, origin_x, origin_z, x0, z1)
			var p11 := _point(gen, origin_x, origin_z, x1, z1)

			# Dos triángulos por quad (low poly).
			_add_tri(vertices, normals, colors, indices, collision, p00, p10, p11, gen, origin_x, origin_z)
			_add_tri(vertices, normals, colors, indices, collision, p00, p11, p01, gen, origin_x, origin_z)

	# Faldas laterales para evitar ver el vacío en bordes/lomas y cerrar colisión.
	_add_chunk_skirts(gen, origin_x, origin_z, step, vertices, normals, colors, indices, collision)

	# Agua plana por chunk (si hay zona bajo nivel de mar).
	var has_water := false
	for z in range(CHUNK_RES + 1):
		for x in range(CHUNK_RES + 1):
			var wx := origin_x + int(float(x) * float(CHUNK_SIZE) / float(CHUNK_RES))
			var wz := origin_z + int(float(z) * float(CHUNK_SIZE) / float(CHUNK_RES))
			if gen.get_height(wx, wz) <= WorldGenerator.SEA_LEVEL + 1:
				has_water = true
				break
		if has_water:
			break
	var water_arrays = null
	if has_water:
		water_arrays = _build_water_plane(gen, origin_x, origin_z)

	if vertices.is_empty() and water_arrays == null:
		return {"arrays": null, "collision_faces": collision, "water_arrays": null}
	var arrays = null
	if not vertices.is_empty():
		arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
	return {"arrays": arrays, "collision_faces": collision, "water_arrays": water_arrays}

func _point(gen: WorldGenerator, origin_x: int, origin_z: int, local_x: float, local_z: float) -> Vector3:
	var wx := origin_x + int(floor(local_x))
	var wz := origin_z + int(floor(local_z))
	var h := float(gen.get_height(wx, wz))
	# Hundir terreno submarino para evitar z-fighting y "dientes" atravesando el agua.
	var sea := float(WorldGenerator.SEA_LEVEL)
	if h <= sea:
		h = minf(h, sea - 1.2)
	return Vector3(local_x, h, local_z)

func _add_tri(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, collision: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, gen: WorldGenerator, origin_x: int, origin_z: int) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal == Vector3.ZERO:
		normal = Vector3.UP
	var center := (a + b + c) / 3.0
	var wx := origin_x + int(floor(center.x))
	var wz := origin_z + int(floor(center.z))
	var color := _color_for_point(gen, wx, wz, center.y)

	var base := vertices.size()
	vertices.append(a); vertices.append(b); vertices.append(c)
	normals.append(normal); normals.append(normal); normals.append(normal)
	colors.append(color); colors.append(color); colors.append(color)
	indices.append(base); indices.append(base + 1); indices.append(base + 2)
	# Colisión.
	collision.append(a); collision.append(b); collision.append(c)

func _color_for_point(gen: WorldGenerator, wx: int, wz: int, y: float) -> Color:
	var biome: int = gen.get_biome(wx, wz)
	# Agua/costa.
	if y <= float(WorldGenerator.SEA_LEVEL + 1):
		return Color(0.85, 0.78, 0.55) # arena/costa
	match biome:
		WorldGenerator.Biome.PRADERA:
			return Color(0.32, 0.62, 0.28)
		WorldGenerator.Biome.BOSQUE:
			return Color(0.22, 0.48, 0.20)
		WorldGenerator.Biome.PLAYA:
			return Color(0.88, 0.82, 0.58)
		WorldGenerator.Biome.OCEANO:
			return Color(0.82, 0.76, 0.52) # fondo arenoso
		WorldGenerator.Biome.MONTANA:
			if y > float(WorldGenerator.SEA_LEVEL + 20):
				return Color(0.62, 0.62, 0.65) # roca alta
			return Color(0.45, 0.52, 0.35)
		_:
			return Color(0.3, 0.6, 0.3)

func _add_chunk_skirts(gen: WorldGenerator, origin_x: int, origin_z: int, step: float, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, collision: PackedVector3Array) -> void:
	var bottom_y := 0.0
	# Borde norte (z=0)
	for i in range(CHUNK_RES):
		var x0 := float(i) * step
		var x1 := x0 + step
		var z := 0.0
		var p0 := _point(gen, origin_x, origin_z, x0, z)
		var p1 := _point(gen, origin_x, origin_z, x1, z)
		var b0 := Vector3(p0.x, bottom_y, p0.z)
		var b1 := Vector3(p1.x, bottom_y, p1.z)
		_add_tri_raw(vertices, normals, colors, indices, collision, p1, p0, b0, Color(0.35, 0.28, 0.20))
		_add_tri_raw(vertices, normals, colors, indices, collision, p1, b0, b1, Color(0.35, 0.28, 0.20))
	# Borde sur (z=CHUNK_SIZE)
	for i in range(CHUNK_RES):
		var x0 := float(i) * step
		var x1 := x0 + step
		var z := float(CHUNK_SIZE)
		var p0 := _point(gen, origin_x, origin_z, x0, z)
		var p1 := _point(gen, origin_x, origin_z, x1, z)
		var b0 := Vector3(p0.x, bottom_y, p0.z)
		var b1 := Vector3(p1.x, bottom_y, p1.z)
		_add_tri_raw(vertices, normals, colors, indices, collision, p0, p1, b1, Color(0.35, 0.28, 0.20))
		_add_tri_raw(vertices, normals, colors, indices, collision, p0, b1, b0, Color(0.35, 0.28, 0.20))
	# Borde oeste (x=0)
	for i in range(CHUNK_RES):
		var z0 := float(i) * step
		var z1 := z0 + step
		var x := 0.0
		var p0 := _point(gen, origin_x, origin_z, x, z0)
		var p1 := _point(gen, origin_x, origin_z, x, z1)
		var b0 := Vector3(p0.x, bottom_y, p0.z)
		var b1 := Vector3(p1.x, bottom_y, p1.z)
		_add_tri_raw(vertices, normals, colors, indices, collision, p0, p1, b1, Color(0.35, 0.28, 0.20))
		_add_tri_raw(vertices, normals, colors, indices, collision, p0, b1, b0, Color(0.35, 0.28, 0.20))
	# Borde este (x=CHUNK_SIZE)
	for i in range(CHUNK_RES):
		var z0 := float(i) * step
		var z1 := z0 + step
		var x := float(CHUNK_SIZE)
		var p0 := _point(gen, origin_x, origin_z, x, z0)
		var p1 := _point(gen, origin_x, origin_z, x, z1)
		var b0 := Vector3(p0.x, bottom_y, p0.z)
		var b1 := Vector3(p1.x, bottom_y, p1.z)
		_add_tri_raw(vertices, normals, colors, indices, collision, p1, p0, b0, Color(0.35, 0.28, 0.20))
		_add_tri_raw(vertices, normals, colors, indices, collision, p1, b0, b1, Color(0.35, 0.28, 0.20))

func _add_tri_raw(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, collision: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length() < 0.001:
		normal = Vector3.UP
	else:
		normal = normal.normalized()
	var start_index := vertices.size()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	normals.append(normal)
	normals.append(normal)
	normals.append(normal)
	colors.append(color)
	colors.append(color)
	colors.append(color)
	indices.append(start_index)
	indices.append(start_index + 1)
	indices.append(start_index + 2)
	collision.append(a)
	collision.append(b)
	collision.append(c)

# Construye el agua del chunk solo donde el terreno esta bajo/igual al nivel del mar.
# Esto evita cubrir tierra con agua y reduce "islas falsas" por el plano completo.
func _build_water_plane(gen: WorldGenerator, origin_x: int, origin_z: int) -> Array:
	var y := float(WorldGenerator.SEA_LEVEL) + 0.12
	var step: float = float(CHUNK_SIZE) / float(CHUNK_RES)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var color := Color(0.16, 0.46, 0.86, 0.78)
	var n := Vector3.UP

	for z in range(CHUNK_RES):
		for x in range(CHUNK_RES):
			var x0 := float(x) * step
			var z0 := float(z) * step
			var x1 := x0 + step
			var z1 := z0 + step
			# Alturas reales del terreno en las esquinas de la celda.
			var h00 := gen.get_height(origin_x + int(floor(x0)), origin_z + int(floor(z0)))
			var h10 := gen.get_height(origin_x + int(floor(x1)), origin_z + int(floor(z0)))
			var h01 := gen.get_height(origin_x + int(floor(x0)), origin_z + int(floor(z1)))
			var h11 := gen.get_height(origin_x + int(floor(x1)), origin_z + int(floor(z1)))
			# Dibujar agua si alguna esquina esta en/bajo nivel del mar.
			# El terreno por encima del agua la tapara naturalmente en la costa.
			if mini(mini(h00, h10), mini(h01, h11)) > WorldGenerator.SEA_LEVEL:
				continue
			var base := vertices.size()
			vertices.append(Vector3(x0, y, z0))
			vertices.append(Vector3(x1, y, z0))
			vertices.append(Vector3(x1, y, z1))
			vertices.append(Vector3(x0, y, z1))
			normals.append(n); normals.append(n); normals.append(n); normals.append(n)
			colors.append(color); colors.append(color); colors.append(color); colors.append(color)
			indices.append(base); indices.append(base + 1); indices.append(base + 2)
			indices.append(base); indices.append(base + 2); indices.append(base + 3)

	if vertices.is_empty():
		return []
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays

# Cambia la semilla y regenera todo el terreno (runtime/cargar partida).
func set_world_seed(new_seed: int) -> void:
	if new_seed == world_seed and not _chunks.is_empty():
		return
	world_seed = int(new_seed)
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and "world_seed" in net:
		net.world_seed = world_seed
	_seed_generation_id += 1
	generator = WorldGenerator.new(world_seed)
	# Limpiar resultados viejos de hilos.
	_mutex.lock()
	_completed_results.clear()
	_mutex.unlock()
	_pending.clear()
	_chunk_versions.clear()
	# Eliminar chunks actuales.
	for key in _chunks.keys():
		var entry: Dictionary = _chunks[key]
		var node: Node3D = entry.get("node", null)
		if node != null and is_instance_valid(node):
			node.queue_free()
	_chunks.clear()
	_last_player_chunk = Vector2i(999999, 999999)
	_update_chunks(true)

func get_generator() -> WorldGenerator:
	# Mantener overrides sincronizados para consultas (altura/spawn).
	_overrides_mutex.lock()
	generator.height_overrides = _height_overrides.duplicate(true)
	_overrides_mutex.unlock()
	return generator

func dig_terrain(world_pos: Vector3, radius: int = 1, amount: int = 1) -> bool:
	# Baja el terreno en una pequeña zona (alineada a la grilla real del mesh).
	# Usa puntos muestreados del terreno para que el cambio sí se vea.
	var changed_chunks: Dictionary = {}
	var changed := false

	# Encontrar el punto de muestra más cercano en la grilla del chunk.
	var step := float(CHUNK_SIZE) / float(CHUNK_RES)
	var origin_chunk := world_to_chunk(world_pos)
	var origin_x := origin_chunk.x * CHUNK_SIZE
	var origin_z := origin_chunk.y * CHUNK_SIZE
	var local_x := clampf(world_pos.x - float(origin_x), 0.0, float(CHUNK_SIZE))
	var local_z := clampf(world_pos.z - float(origin_z), 0.0, float(CHUNK_SIZE))
	var center_ix := int(clamp(round(local_x / step), 0, CHUNK_RES))
	var center_iz := int(clamp(round(local_z / step), 0, CHUNK_RES))

	_overrides_mutex.lock()
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var ix := center_ix + dx
			var iz := center_iz + dz
			# Permitir salir del chunk (afecta vecino) usando coords mundo reales.
			var sample_local_x := float(ix) * step
			var sample_local_z := float(iz) * step
			var wx := origin_x + int(floor(sample_local_x))
			var wz := origin_z + int(floor(sample_local_z))
			var key := "%d,%d" % [wx, wz]
			var base_h := int(generator.get_base_height(wx, wz))
			var current_h := int(_height_overrides.get(key, base_h))
			# Limitar excavación para evitar agujeros infinitos.
			if current_h <= 2:
				continue
			_height_overrides[key] = current_h - amount
			changed = true
			var cp := world_to_chunk(Vector3(wx, 0, wz))
			changed_chunks[cp] = true
			# Si está en borde de chunk, regenerar también vecino.
			_mark_neighbor_chunks_for_border(wx, wz, changed_chunks)
	# Mantener copia en generator principal.
	generator.height_overrides = _height_overrides.duplicate(true)
	_overrides_mutex.unlock()

	if not changed:
		return false

	for chunk_pos in changed_chunks.keys():
		_regenerate_chunk(chunk_pos as Vector2i)
	return true

func _mark_neighbor_chunks_for_border(wx: int, wz: int, changed_chunks: Dictionary) -> void:
	# Si el punto cae justo en borde de chunk, refrescar chunks vecinos para evitar huecos.
	var local_x := posmod(wx, CHUNK_SIZE)
	var local_z := posmod(wz, CHUNK_SIZE)
	var cp := world_to_chunk(Vector3(wx, 0, wz))
	changed_chunks[cp] = true
	if local_x <= 1:
		changed_chunks[Vector2i(cp.x - 1, cp.y)] = true
	if local_x >= CHUNK_SIZE - 2:
		changed_chunks[Vector2i(cp.x + 1, cp.y)] = true
	if local_z <= 1:
		changed_chunks[Vector2i(cp.x, cp.y - 1)] = true
	if local_z >= CHUNK_SIZE - 2:
		changed_chunks[Vector2i(cp.x, cp.y + 1)] = true

func _regenerate_chunk(chunk_pos: Vector2i) -> void:
	# Invalidar versión para descartar resultados viejos.
	_chunk_versions[chunk_pos] = int(_chunk_versions.get(chunk_pos, 0)) + 1
	# No descargar el chunk viejo aquí: se reemplaza cuando llegue el nuevo
	# para evitar que el jugador caiga al vacío.
	_pending.erase(chunk_pos)
	# Si está cerca del jugador, regenerar ahora.
	if _is_chunk_wanted(chunk_pos):
		_enqueue_chunk_generation(chunk_pos)

func is_chunk_loaded_at(world_pos: Vector3) -> bool:
	return _chunks.has(world_to_chunk(world_pos))

func _exit_tree() -> void:
	_exiting = true
	for task_id in _task_ids:
		if not WorkerThreadPool.is_task_completed(task_id):
			WorkerThreadPool.wait_for_task_completion(task_id)
	_task_ids.clear()
