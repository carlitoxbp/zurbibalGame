class_name ChunkManager
extends Node3D
# Gestor de chunks del mundo voxel.
# - Carga/descarga chunks alrededor del jugador (radio configurable).
# - Genera datos y mallas en hilos secundarios (WorkerThreadPool).
# - Crea colisión estática por chunk (solo bloques sólidos).
# - Usa un material compartido con atlas de texturas.

# Radio de chunks alrededor del jugador.
@export var render_radius: int = 6
# Semilla del mundo.
@export var world_seed: int = 1337
# Máximo de chunks a instanciar por frame (para evitar tirones).
@export var max_chunks_per_frame: int = 2

# Referencia al generador del mundo.
var generator: WorldGenerator

# Diccionario de chunks cargados: Vector2i -> Dictionary con datos/nodos.
var _chunks: Dictionary = {}

# Conjunto de chunks que ya están en generación (para no duplicar tareas).
var _pending: Dictionary = {}

# Cola de resultados listos desde hilos (protegida por mutex).
var _completed_results: Array = []
var _mutex: Mutex = Mutex.new()

# Material compartido para todos los chunks (atlas de texturas).
var _material: StandardMaterial3D

# Referencia al jugador (para saber su posición).
var _player: Node3D = null

# Última posición de chunk del jugador (para detectar cambios).
var _last_player_chunk: Vector2i = Vector2i(999999, 999999)

# IDs de tareas en ejecución para poder esperar al salir.
var _task_ids: Array[int] = []
# Bandera para indicar que el gestor se está cerrando.
var _exiting: bool = false

# Debug de chunks (F4)
var _chunk_debug_enabled: bool = false
var _chunk_debug_root: Node3D = null

func _ready() -> void:
	# Registramos el gestor en un grupo para que otros nodos lo encuentren.
	add_to_group("chunk_manager")

	# Aplicar radio de chunks desde ajustes.
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and "chunk_render_radius" in gs:
		render_radius = clampi(int(gs.chunk_render_radius), 4, 16)

	# Usar semilla de red/configuracion (solo o multijugador).
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and "world_seed" in net:
		world_seed = int(net.world_seed)

	# Creamos el generador con la semilla configurada.
	generator = WorldGenerator.new(world_seed)
	print("[ChunkManager] Semilla del mundo: %d" % world_seed)

	# Creamos el material compartido con atlas procedural.
	_material = _create_atlas_material()

	# Buscamos al jugador en el grupo "player".
	_player = get_tree().get_first_node_in_group("player")

	# Carga inicial alrededor de la posición actual.
	_update_chunks(true)

func _process(_delta: float) -> void:
	# Actualizamos referencia al jugador si hace falta.
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")

	# Aplicamos resultados de chunks generados en hilos.
	_apply_completed_results()

	# Comprobamos si el jugador cambió de chunk.
	_update_chunks(false)

# Actualiza la carga/descarga de chunks según la posición del jugador.
func _update_chunks(force: bool) -> void:
	if _player == null:
		return

	var player_chunk := world_to_chunk(_player.global_position)
	if not force and player_chunk == _last_player_chunk:
		return
	_last_player_chunk = player_chunk

	# Determinamos qué chunks deberían estar cargados.
	var wanted: Dictionary = {}
	var to_load: Array[Vector2i] = []

	for dz in range(-render_radius, render_radius + 1):
		for dx in range(-render_radius, render_radius + 1):
			# Usamos distancia circular para que se vea más natural.
			if dx * dx + dz * dz > render_radius * render_radius:
				continue
			var pos := Vector2i(player_chunk.x + dx, player_chunk.y + dz)
			wanted[pos] = true
			if not _chunks.has(pos) and not _pending.has(pos):
				to_load.append(pos)

	# Ordenamos por distancia al jugador para cargar primero los más cercanos.
	to_load.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - player_chunk.x) * (a.x - player_chunk.x) + (a.y - player_chunk.y) * (a.y - player_chunk.y)
		var db: int = (b.x - player_chunk.x) * (b.x - player_chunk.x) + (b.y - player_chunk.y) * (b.y - player_chunk.y)
		return da < db
	)

	# Encolamos la generación de chunks faltantes.
	for pos in to_load:
		_enqueue_chunk_generation(pos)

	# Descargamos chunks que quedaron fuera del radio.
	var to_remove: Array[Vector2i] = []
	for key: Vector2i in _chunks.keys():
		if not wanted.has(key):
			to_remove.append(key)
	for key in to_remove:
		_unload_chunk(key)

# Convierte una posición mundial a coordenadas de chunk.
func world_to_chunk(world_pos: Vector3) -> Vector2i:
	var cx: int = floori(world_pos.x / float(WorldGenerator.CHUNK_SIZE_X))
	var cz: int = floori(world_pos.z / float(WorldGenerator.CHUNK_SIZE_Z))
	return Vector2i(cx, cz)

# Encola la generación de un chunk en el WorkerThreadPool.
func _enqueue_chunk_generation(chunk_pos: Vector2i) -> void:
	_pending[chunk_pos] = true
	# Capturamos datos necesarios para el hilo.
	var pos: Vector2i = chunk_pos
	var seed_value: int = world_seed
	var task_id: int = WorkerThreadPool.add_task(func() -> void:
		_generate_chunk_thread(seed_value, pos)
	)
	_task_ids.append(task_id)

# Trabajo de generación ejecutado en un hilo secundario.
# Genera datos del chunk y construye los arrays de malla (CPU), sin tocar la escena.
# Se crea un generador local por tarea para evitar problemas de concurrencia.
func _generate_chunk_thread(seed_value: int, chunk_pos: Vector2i) -> void:
	var local_gen := WorldGenerator.new(seed_value)
	var data: PackedByteArray = local_gen.generate_chunk(chunk_pos.x, chunk_pos.y)
	var mesh_data: Dictionary = ChunkMesher.generate_mesh(data, chunk_pos, local_gen)

	# Si el gestor se está cerrando, no publicamos resultados.
	if _exiting:
		return

	# Guardamos el resultado de forma segura para el hilo principal.
	_mutex.lock()
	_completed_results.append({
		"pos": chunk_pos,
		"data": data,
		"mesh": mesh_data,
	})
	_mutex.unlock()

# Aplica en el hilo principal los chunks ya generados.
func _apply_completed_results() -> void:
	var count: int = 0
	while count < max_chunks_per_frame:
		_mutex.lock()
		if _completed_results.is_empty():
			_mutex.unlock()
			break
		var result: Dictionary = _completed_results.pop_front()
		_mutex.unlock()

		var pos: Vector2i = result["pos"]
		_pending.erase(pos)

		# Si el chunk ya no es necesario (jugador se alejó), lo descartamos.
		if not _is_chunk_wanted(pos):
			count += 1
			continue

		# Si ya existe (por seguridad), no lo duplicamos.
		if _chunks.has(pos):
			count += 1
			continue

		_create_chunk_node(pos, result["data"], result["mesh"])
		count += 1

# Comprueba si un chunk sigue dentro del radio deseado.
func _is_chunk_wanted(chunk_pos: Vector2i) -> bool:
	if _player == null:
		return true
	var player_chunk := world_to_chunk(_player.global_position)
	var dx: int = chunk_pos.x - player_chunk.x
	var dz: int = chunk_pos.y - player_chunk.y
	return (dx * dx + dz * dz) <= render_radius * render_radius

# Crea los nodos de escena para un chunk (malla + colisión estática).
func _create_chunk_node(chunk_pos: Vector2i, data: PackedByteArray, mesh_data: Dictionary) -> void:
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_pos.x, chunk_pos.y]
	chunk_root.position = Vector3(
		chunk_pos.x * WorldGenerator.CHUNK_SIZE_X,
		0,
		chunk_pos.y * WorldGenerator.CHUNK_SIZE_Z
	)
	add_child(chunk_root)

	# Malla visual.
	var arrays = mesh_data.get("arrays", null)
	var mesh_instance: MeshInstance3D = null
	if arrays != null:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _material)
		mesh_instance = MeshInstance3D.new()
		mesh_instance.name = "Mesh"
		mesh_instance.mesh = mesh
		# Sin sombras para evitar bordes/cuadrados entre chunks.
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(mesh_instance)

	# Colisión estática por chunk (solo bloques sólidos).
	var collision_faces: PackedVector3Array = mesh_data.get("collision_faces", PackedVector3Array())
	var static_body: StaticBody3D = null
	if not collision_faces.is_empty():
		static_body = StaticBody3D.new()
		static_body.name = "StaticBody"
		var collision_shape := CollisionShape3D.new()
		collision_shape.name = "CollisionShape"
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(collision_faces)
		collision_shape.shape = shape
		static_body.add_child(collision_shape)
		chunk_root.add_child(static_body)

	# Guardamos la referencia del chunk.
	_chunks[chunk_pos] = {
		"data": data,
		"node": chunk_root,
		"mesh_instance": mesh_instance,
		"static_body": static_body,
	}

# Descarga un chunk: libera nodos y lo quita del diccionario.
func _unload_chunk(chunk_pos: Vector2i) -> void:
	if not _chunks.has(chunk_pos):
		return
	var entry: Dictionary = _chunks[chunk_pos]
	var node: Node3D = entry.get("node", null)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_chunks.erase(chunk_pos)
	if _chunk_debug_enabled:
		_rebuild_chunk_debug()

# Crea el material compartido para el terreno voxel.
# Usa la textura de KayKit BlockBits para que el mundo se vea con ese estilo.


func is_chunk_loaded_at_world(world_pos: Vector3) -> bool:
	var cp := world_to_chunk(world_pos)
	return _chunks.has(cp)
func toggle_chunk_debug() -> void:
	_chunk_debug_enabled = not _chunk_debug_enabled
	if _chunk_debug_enabled:
		_rebuild_chunk_debug()
		print("[ChunkManager] Debug chunks: ON")
	else:
		_clear_chunk_debug()
		print("[ChunkManager] Debug chunks: OFF")

func _clear_chunk_debug() -> void:
	if _chunk_debug_root != null and is_instance_valid(_chunk_debug_root):
		_chunk_debug_root.queue_free()
	_chunk_debug_root = null

func _rebuild_chunk_debug() -> void:
	_clear_chunk_debug()
	if not _chunk_debug_enabled:
		return
	_chunk_debug_root = Node3D.new()
	_chunk_debug_root.name = "ChunkDebugRoot"
	add_child(_chunk_debug_root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.0, 1.0) # amarillo
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var sx := WorldGenerator.CHUNK_SIZE_X
	var sz := WorldGenerator.CHUNK_SIZE_Z
	var sy := WorldGenerator.CHUNK_SIZE_Y

	for key in _chunks.keys():
		var cp: Vector2i = key
		var origin := Vector3(cp.x * sx, 0, cp.y * sz)
		var mi := MeshInstance3D.new()
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINES)

		# Marco superior del chunk (borde horizontal superior).
		_add_line(im, origin + Vector3(0,sy,0), origin + Vector3(sx,sy,0))
		_add_line(im, origin + Vector3(sx,sy,0), origin + Vector3(sx,sy,sz))
		_add_line(im, origin + Vector3(sx,sy,sz), origin + Vector3(0,sy,sz))
		_add_line(im, origin + Vector3(0,sy,sz), origin + Vector3(0,sy,0))

		# Divisiones verticales de secciones (cada 16 bloques) y esquinas completas.
		var step := 16
		var y := 0
		while y <= sy:
			# marco horizontal por seccion
			_add_line(im, origin + Vector3(0,y,0), origin + Vector3(sx,y,0))
			_add_line(im, origin + Vector3(sx,y,0), origin + Vector3(sx,y,sz))
			_add_line(im, origin + Vector3(sx,y,sz), origin + Vector3(0,y,sz))
			_add_line(im, origin + Vector3(0,y,sz), origin + Vector3(0,y,0))
			y += step

		# Lineas verticales en las esquinas
		_add_line(im, origin + Vector3(0,0,0), origin + Vector3(0,sy,0))
		_add_line(im, origin + Vector3(sx,0,0), origin + Vector3(sx,sy,0))
		_add_line(im, origin + Vector3(sx,0,sz), origin + Vector3(sx,sy,sz))
		_add_line(im, origin + Vector3(0,0,sz), origin + Vector3(0,sy,sz))

		im.surface_end()
		mi.mesh = im
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_chunk_debug_root.add_child(mi)

func _add_line(im: ImmediateMesh, a: Vector3, b: Vector3) -> void:
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
func _create_atlas_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var texture_path := "res://assets/KayKit_BlockBits_1.0_FREE/Assets/gltf/block_bits_texture.png"
	var texture: Texture2D = null
	if ResourceLoader.exists(texture_path):
		texture = load(texture_path)
	else:
		# Fallback: atlas procedural si falta el asset.
		texture = _build_atlas_texture()

	mat.albedo_texture = texture
	# Filtro nearest para estilo voxel nítido.
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Ajustes básicos.
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat

# Construye un atlas de texturas simple por código (sin archivos externos).
func _build_atlas_texture() -> ImageTexture:
	var tiles: int = BlockTypes.ATLAS_TILES
	var tile_size: int = 16
	var img_size: int = tiles * tile_size
	var image := Image.create(img_size, img_size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	# Dibujamos cada tile con un patrón simple.
	_draw_tile(image, BlockTypes.TILE_DIRT, Color(0.55, 0.35, 0.2), true)
	_draw_tile(image, BlockTypes.TILE_GRASS_TOP, Color(0.28, 0.72, 0.28), true)
	_draw_tile_grass_side(image, BlockTypes.TILE_GRASS_SIDE)
	_draw_tile(image, BlockTypes.TILE_STONE, Color(0.55, 0.55, 0.58), true)
	_draw_tile(image, BlockTypes.TILE_WOOD, Color(0.45, 0.30, 0.15), true)
	_draw_tile(image, BlockTypes.TILE_SAND, Color(0.86, 0.80, 0.55), true)
	_draw_tile_water(image, BlockTypes.TILE_WATER)
	_draw_tile_ore(image, BlockTypes.TILE_IRON, Color(0.78, 0.62, 0.52))
	_draw_tile_ore(image, BlockTypes.TILE_GOLD, Color(0.95, 0.82, 0.25))
	_draw_tile_ore(image, BlockTypes.TILE_DIAMOND, Color(0.35, 0.90, 0.95))

	var texture := ImageTexture.create_from_image(image)
	return texture

# Dibuja un tile sólido con leve ruido para que no sea plano.
func _draw_tile(image: Image, tile_index: int, base_color: Color, add_noise: bool) -> void:
	var tiles: int = BlockTypes.ATLAS_TILES
	var tile_size: int = 16
	var ox: int = (tile_index % tiles) * tile_size
	var oy: int = int(tile_index / tiles) * tile_size
	for y in range(tile_size):
		for x in range(tile_size):
			var c: Color = base_color
			if add_noise:
				# Variación determinista pequeña para dar textura.
				var n: float = fmod(float((x * 73 + y * 151 + tile_index * 31) % 100) / 100.0, 1.0)
				var variation: float = (n - 0.5) * 0.08
				c = Color(clampf(c.r + variation, 0.0, 1.0), clampf(c.g + variation, 0.0, 1.0), clampf(c.b + variation, 0.0, 1.0), 1.0)
			image.set_pixel(ox + x, oy + y, c)

# Dibuja el tile lateral de hierba (verde arriba, tierra abajo).
func _draw_tile_grass_side(image: Image, tile_index: int) -> void:
	var tiles: int = BlockTypes.ATLAS_TILES
	var tile_size: int = 16
	var ox: int = (tile_index % tiles) * tile_size
	var oy: int = int(tile_index / tiles) * tile_size
	for y in range(tile_size):
		for x in range(tile_size):
			var n: float = fmod(float((x * 73 + y * 151 + tile_index * 31) % 100) / 100.0, 1.0)
			var variation: float = (n - 0.5) * 0.08
			var c: Color
			if y < 4:
				# Franja superior verde (hierba).
				c = Color(0.28, 0.72, 0.28)
			elif y < 6:
				# Transición.
				c = Color(0.40, 0.52, 0.22)
			else:
				# Tierra.
				c = Color(0.55, 0.35, 0.2)
			c = Color(clampf(c.r + variation, 0.0, 1.0), clampf(c.g + variation, 0.0, 1.0), clampf(c.b + variation, 0.0, 1.0), 1.0)
			image.set_pixel(ox + x, oy + y, c)

# Dibuja el tile de agua (azul semitransparente visualmente, pero opaco en textura).
func _draw_tile_water(image: Image, tile_index: int) -> void:
	var tiles: int = BlockTypes.ATLAS_TILES
	var tile_size: int = 16
	var ox: int = (tile_index % tiles) * tile_size
	var oy: int = int(tile_index / tiles) * tile_size
	for y in range(tile_size):
		for x in range(tile_size):
			var n: float = fmod(float((x * 41 + y * 97 + 13) % 100) / 100.0, 1.0)
			var variation: float = (n - 0.5) * 0.06
			var c := Color(0.15 + variation, 0.40 + variation, 0.85, 0.85)
			image.set_pixel(ox + x, oy + y, c)

# Dibuja un tile de mena (piedra con motas de color).
func _draw_tile_ore(image: Image, tile_index: int, ore_color: Color) -> void:
	var tiles: int = BlockTypes.ATLAS_TILES
	var tile_size: int = 16
	var ox: int = (tile_index % tiles) * tile_size
	var oy: int = int(tile_index / tiles) * tile_size
	for y in range(tile_size):
		for x in range(tile_size):
			var n: float = fmod(float((x * 73 + y * 151 + tile_index * 31) % 100) / 100.0, 1.0)
			var variation: float = (n - 0.5) * 0.08
			var base := Color(0.55 + variation, 0.55 + variation, 0.58 + variation, 1.0)
			# Motas de mineral en un patrón determinista.
			var speck: float = fmod(float((x * 27 + y * 53 + tile_index * 19) % 100) / 100.0, 1.0)
			var c: Color = base
			if speck > 0.72:
				c = Color(clampf(ore_color.r + variation, 0.0, 1.0), clampf(ore_color.g + variation, 0.0, 1.0), clampf(ore_color.b + variation, 0.0, 1.0), 1.0)
			image.set_pixel(ox + x, oy + y, c)

# Devuelve el generador (útil para otros nodos).
func get_generator() -> WorldGenerator:
	return generator

# Indica si el chunk que contiene una posición mundial ya está cargado.
func is_chunk_loaded_at(world_pos: Vector3) -> bool:
	var pos := world_to_chunk(world_pos)
	return _chunks.has(pos)

# Al salir, esperamos a que terminen las tareas pendientes para evitar errores.
func _exit_tree() -> void:
	_exiting = true
	for task_id in _task_ids:
		if WorkerThreadPool.is_task_completed(task_id):
			continue
		WorkerThreadPool.wait_for_task_completion(task_id)
	_task_ids.clear()
