extends Node3D
# Generador de aldeas por plantillas (Jigsaw simple).
# - Determinista por semilla del mundo.
# - Se integra después de generar chunks (sin modificar terrain_manager/world_generator).
# - Genera aldeas en pradera/bosque, lejos del spawn y separadas entre sí.

@export var village_cell_chunks: int = 8 # 1 intento de aldea por celda de NxN chunks
@export var village_chance: float = 0.20 # Probabilidad por celda elegible (escasa)
@export var min_distance_from_spawn: float = 80.0
@export var min_distance_between_villages: float = 220.0
@export var max_buildings: int = 10
@export var debug_draw: bool = false

const PART_POZO := "res://scenes/village_parts/pozo_centro.tscn"
const PART_CASA_PEQUENA := "res://scenes/village_parts/casa_pequena.tscn"
const PART_CASA_GRANDE := "res://scenes/village_parts/casa_grande.tscn"
const PART_HERRERIA := "res://scenes/village_parts/herreria.tscn"
const PART_CARPINTERIA := "res://scenes/village_parts/carpinteria.tscn"
const PART_GRANJA := "res://scenes/village_parts/granja.tscn"
const PART_CAMINO_RECTO := "res://scenes/village_parts/camino_recto.tscn"
const PART_CAMINO_ESQUINA := "res://scenes/village_parts/camino_esquina.tscn"

var _rng := RandomNumberGenerator.new()
var _generated_cells: Dictionary = {} # "cx:cz" -> true
var _villages: Array[Dictionary] = [] # {cell, center, parts:[{path,pos,rot_y}]}
var _pending_cells: Array[Vector2i] = []
var _failed_cells: Dictionary = {} # cell_key -> next retry msec
var _failed_counts: Dictionary = {} # cell_key -> retries
var _pending_npc_spawns: Array[Dictionary] = [] # {pos, role, name, model_path, look_at}
var _debug_root: Node3D = null

var _ready_to_scan: bool = false

func _ready() -> void:
	add_to_group("village_generator")
	_debug_root = Node3D.new()
	_debug_root.name = "VillageDebug"
	add_child(_debug_root)
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.has_signal("peer_connected"):
		net.peer_connected.connect(_on_peer_connected)
	# Esperar a que SaveSystem cargue (si existe) antes de generar.
	call_deferred("_delayed_start")

func _delayed_start() -> void:
	await get_tree().create_timer(2.0).timeout
	_ready_to_scan = true
	_try_initial_scan()

func _process(_delta: float) -> void:
	if not _ready_to_scan:
		return
	# Escaneo ligero de chunks cargados.
	if _pending_cells.is_empty():
		_scan_loaded_chunks()
	_process_pending_cells(2)
	_process_pending_npc_spawns()
	_cleanup_far_npcs()

func _try_initial_scan() -> void:
	_scan_loaded_chunks()

func _on_peer_connected(id: int) -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net == null or not net.is_host:
		return
	# Enviar aldeas existentes al nuevo cliente.
	for v in _villages:
		rpc_id(id, "receive_village_rpc", v)

func _vec3_from_variant(v: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(v) == TYPE_VECTOR3:
		return v
	if typeof(v) == TYPE_DICTIONARY:
		var d: Dictionary = v
		return Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0)))
	return fallback

func _get_world_seed() -> int:
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.is_online:
		# Cliente: si aún no llegó seed, no generar.
		if not net.is_host and int(net.world_seed) == 0:
			return -1
		return int(net.world_seed)
	var cm := _get_chunk_manager()
	if cm != null and "world_seed" in cm:
		return int(cm.world_seed)
	return 1337

func _get_chunk_manager() -> Node:
	return get_tree().get_first_node_in_group("chunk_manager")

func _get_generator() -> WorldGenerator:
	var cm := _get_chunk_manager()
	if cm != null and cm.has_method("get_generator"):
		return cm.get_generator()
	return null

func _scan_loaded_chunks() -> void:
	var cm := _get_chunk_manager()
	if cm == null:
		return
	var seed := _get_world_seed()
	if seed < 0:
		return
	# terrain_manager guarda chunks en _chunks (privado), pero podemos inspeccionar hijos por nombre.
	for child in cm.get_children():
		if not (child is Node3D):
			continue
		var n := String(child.name)
		if not n.begins_with("Chunk_"):
			continue
		var parts := n.split("_")
		if parts.size() < 3:
			continue
		var cx := int(parts[1])
		var cz := int(parts[2])
		var cell := Vector2i(int(floor(float(cx) / float(village_cell_chunks))), int(floor(float(cz) / float(village_cell_chunks))))
		var key := _cell_key(cell)
		if _generated_cells.has(key):
			continue
		if _pending_cells.has(cell):
			continue
		# Solo evaluar celda cuando el chunk centro aproximado esté cargado.
		_pending_cells.append(cell)

func _process_pending_cells(max_count: int) -> void:
	var count := 0
	while count < max_count and not _pending_cells.is_empty():
		var cell: Vector2i = _pending_cells.pop_front()
		var key := _cell_key(cell)
		if _generated_cells.has(key):
			continue
		_try_generate_village_for_cell(cell)
		count += 1

func _cell_key(cell: Vector2i) -> String:
	return "%d:%d" % [cell.x, cell.y]

func _try_generate_village_for_cell(cell: Vector2i) -> void:
	var seed := _get_world_seed()
	if seed < 0:
		return
	var key := _cell_key(cell)
	if _generated_cells.has(key):
		return
	var now_ms := Time.get_ticks_msec()
	if _failed_cells.has(key) and int(_failed_cells[key]) > now_ms:
		return

	# En multijugador: solo el host decide/genera; clientes reciben por RPC.
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.is_online and not net.is_host:
		return

	_rng.seed = _hash_seed(seed, cell.x, cell.y)
	# Decidir si esta celda tendrá aldea.
	var roll := _rng.randf()
	if roll > village_chance:
		_generated_cells[key] = true
		return

	var cm := _get_chunk_manager()
	if cm == null:
		return
	var chunk_size := 24
	if "CHUNK_SIZE" in cm:
		chunk_size = int(cm.CHUNK_SIZE)

	var gen := _get_generator()
	if gen == null:
		return

	var cell_origin_chunk := Vector2i(cell.x * village_cell_chunks, cell.y * village_cell_chunks)
	var center := Vector3.ZERO
	var found := false
	# Probar varias posiciones dentro de la celda.
	for _i in range(8):
		var center_chunk := cell_origin_chunk + Vector2i(_rng.randi_range(1, village_cell_chunks - 2), _rng.randi_range(1, village_cell_chunks - 2))
		var candidate := Vector3(center_chunk.x * chunk_size + chunk_size * 0.5, 0, center_chunk.y * chunk_size + chunk_size * 0.5)
		if _is_valid_village_center(candidate, gen):
			center = candidate
			found = true
			break
	if not found:
		_generated_cells[key] = true # no hay sitio válido en esta celda
		return

	var village := _build_village_layout(cell, center, gen)
	if village.is_empty() or (village.get("parts", []) as Array).size() < 1:
		# Reintentar mas tarde (evita bucle infinito/spam).
		var fails := int(_failed_counts.get(key, 0)) + 1
		_failed_counts[key] = fails
		if fails >= 3:
			_generated_cells[key] = true # rendirse para no colgar el juego
			_failed_cells.erase(key)
			print("[VillageGenerator] Aldea omitida en celda %s (terreno no apto)" % str(cell))
			return
		_failed_cells[key] = Time.get_ticks_msec() + 5000
		print("[VillageGenerator] Aldea incompleta en celda %s (reintento en 5s)" % str(cell))
		return
	_failed_cells.erase(key)
	_failed_counts.erase(key)
	# Marcar antes de instanciar para evitar duplicados.
	_generated_cells[key] = true
	_villages.append(village)
	_instantiate_village(village)
	print("[VillageGenerator] Aldea generada en celda %s centro %s (%d piezas)" % [str(cell), str(center), (village.get("parts", []) as Array).size()])
	# Sincronizar a clientes.
	var net2 := get_node_or_null("/root/NetworkManager")
	if net2 != null and net2.is_online and net2.is_host:
		rpc("receive_village_rpc", village)

func _is_chunk_loaded(chunk_pos: Vector2i) -> bool:
	var cm := _get_chunk_manager()
	if cm == null:
		return false
	# terrain_manager usa _chunks privado, pero crea nodos hijos Chunk_x_z
	return cm.get_node_or_null("Chunk_%d_%d" % [chunk_pos.x, chunk_pos.y]) != null

func _is_valid_village_center(center: Vector3, gen: WorldGenerator) -> bool:
	# Distancia al spawn/jugador inicial aproximado.
	var spawn := Vector3(8, 0, 8)
	if center.distance_to(spawn) < min_distance_from_spawn:
		return false

	# Separacion con otras aldeas.
	for v in _villages:
		var c := _vec3_from_variant(v.get("center", Vector3.ZERO), Vector3.ZERO)
		if c.distance_to(center) < min_distance_between_villages:
			return false

	# No agua / no oceano (solo centro; no se exige zona plana).
	var h := gen.get_height(int(center.x), int(center.z))
	if h <= WorldGenerator.SEA_LEVEL + 1:
		return false
	return true

func _is_area_flat(center: Vector3, radius: int, gen: WorldGenerator, max_delta: float) -> bool:
	var base_h := gen.get_height(int(center.x), int(center.z))
	for z in range(-radius, radius + 1, 2):
		for x in range(-radius, radius + 1, 2):
			var h := gen.get_height(int(center.x) + x, int(center.z) + z)
			if abs(float(h - base_h)) > max_delta:
				return false
			if h <= WorldGenerator.SEA_LEVEL + 1:
				return false
	return true

func _build_village_layout(cell: Vector2i, center: Vector3, gen: WorldGenerator) -> Dictionary:
	var placed: Array[Dictionary] = []
	var chunk_size := 16
	var cm := _get_chunk_manager()
	if cm != null and "CHUNK_SIZE" in cm:
		chunk_size = int(cm.CHUNK_SIZE)
	# Usar 2 chunks: 1 estructura por chunk.
	var base_chunk := Vector2i(floori(center.x / float(chunk_size)), floori(center.z / float(chunk_size)))
	var chunk_offsets := [Vector2i(0,0), Vector2i(1,0)]

	for co in chunk_offsets:
		var chunk: Vector2i = base_chunk + co
		var origin_x: int = chunk.x * chunk_size
		var origin_z: int = chunk.y * chunk_size
		# Posicion aleatoria dentro del chunk (evitar centro exacto y bordes).
		var rx := _rng.randi_range(2, chunk_size - 3)
		var rz := _rng.randi_range(2, chunk_size - 3)
		# Evitar el centro exacto del chunk.
		if rx == chunk_size / 2:
			rx += 2
		if rz == chunk_size / 2:
			rz -= 2
		var pos := Vector3(float(origin_x + rx), 0.0, float(origin_z + rz))
		var found_pos := _find_nearby_ground(pos, gen, 6)
		if found_pos == Vector3.INF:
			continue
		pos = found_pos

		var path := PART_CASA_PEQUENA
		var rot := float(_rng.randi_range(0, 3) * 90)
		var part_data := _place_part_layout(path, pos, rot, gen)
		if part_data.is_empty():
			continue
		var aabb: AABB = part_data.get("aabb", AABB())
		if not _is_part_placement_valid_basic(aabb, placed, gen):
			continue
		part_data["aabb"] = aabb
		placed.append(part_data)

	if placed.size() < 1:
		return {}

	return {
		"cell": {"x": cell.x, "y": cell.y},
		"center": {"x": center.x, "y": center.y, "z": center.z},
		"parts": _parts_to_save(placed),
	}

func _find_nearby_ground(pos: Vector3, gen: WorldGenerator, radius: int) -> Vector3:
	# Busca una posición no-agua cercana; no exige planitud.
	var best := Vector3.INF
	var best_dist := 999999.0
	for z in range(-radius, radius + 1, 4):
		for x in range(-radius, radius + 1, 4):
			var wx := pos.x + float(x)
			var wz := pos.z + float(z)
			var h := float(gen.get_height(int(floor(wx)), int(floor(wz))))
			if h <= WorldGenerator.SEA_LEVEL + 1:
				continue
			# Permitir cualquier bioma mientras no sea agua.
			var d := float(x * x + z * z)
			if d < best_dist:
				best_dist = d
				best = Vector3(wx, h, wz)
	return best

func _is_part_placement_valid_basic(aabb: AABB, placed: Array[Dictionary], gen: WorldGenerator) -> bool:
	for p in placed:
		var other: AABB = p.get("aabb", AABB())
		var a := aabb.grow(-0.2)
		if a.intersects(other.grow(-0.2)):
			return false
	# Solo rechazar agua (centro).
	var cx := aabb.position.x + aabb.size.x * 0.5
	var cz := aabb.position.z + aabb.size.z * 0.5
	var ch := float(gen.get_height(int(floor(cx)), int(floor(cz))))
	if ch <= WorldGenerator.SEA_LEVEL + 1:
		return false
	return true

func _part_priority_for_need(path: String, placed: Array[Dictionary]) -> int:
	# Priorizar talleres faltantes para que la aldea tenga NPCs.
	var has := {}
	for p in placed:
		has[String(p.get("path", ""))] = true
	if path in [PART_HERRERIA, PART_CARPINTERIA, PART_GRANJA] and not has.has(path):
		return 0
	if path in [PART_CASA_PEQUENA, PART_CASA_GRANDE]:
		return 1
	if path == PART_CAMINO_RECTO:
		return 2
	if path == PART_CAMINO_ESQUINA:
		return 3
	return 4

func _candidates_for_connector(conn: Dictionary) -> Array[String]:
	var t := String(conn.get("type", "path"))
	if t == "path":
		# Mezcla de caminos y edificios para que no salgan solo caminos.
		return [PART_CASA_PEQUENA, PART_CASA_GRANDE, PART_HERRERIA, PART_CARPINTERIA, PART_GRANJA, PART_CAMINO_RECTO, PART_CAMINO_ESQUINA]
	return [PART_CAMINO_RECTO]

func _can_use_part(path: String, placed: Array[Dictionary]) -> bool:
	var counts := {}
	for p in placed:
		var k := String(p.get("path", ""))
		counts[k] = int(counts.get(k, 0)) + 1
	var c := int(counts.get(path, 0))
	match path:
		PART_HERRERIA:
			return c < 1
		PART_CARPINTERIA:
			return c < 1
		PART_GRANJA:
			return c < 1
		PART_POZO:
			return c < 1
		PART_CASA_GRANDE:
			var total_houses := int(counts.get(PART_CASA_GRANDE, 0)) + int(counts.get(PART_CASA_PEQUENA, 0))
			return total_houses < 3
		PART_CASA_PEQUENA:
			var total_houses := int(counts.get(PART_CASA_GRANDE, 0)) + int(counts.get(PART_CASA_PEQUENA, 0))
			return total_houses < 3
		PART_CAMINO_RECTO:
			return c < 6
		PART_CAMINO_ESQUINA:
			return c < 3
	return true

func _place_part_layout(path: String, pos: Vector3, rot_y_deg: float, gen: WorldGenerator) -> Dictionary:
	var scene: PackedScene = load(path)
	if scene == null:
		return {}
	var temp := scene.instantiate()
	if not (temp is Node3D):
		temp.queue_free()
		return {}
	var node := temp as Node3D
	node.position = pos
	node.rotation_degrees.y = rot_y_deg
	# Ajustar Y al terreno (mínimo dentro del AABB aprox).
	var y := _get_ground_y_for_part(node, gen)
	node.position.y = y

	var aabb := _get_part_aabb(node)
	var connectors := _extract_connectors(node)
	var data := {
		"path": path,
		"pos": node.position,
		"rot_y": rot_y_deg,
		"size": node.get("size") if "size" in node else aabb.size,
		"aabb": aabb,
		"connectors": connectors,
		"role": String(node.get("role")) if "role" in node else "ninguno",
		"beds": int(node.get("beds")) if "beds" in node else 0,
		"scene": path,
	}
	node.free()
	return data

func _try_fit_part_to_connector(part_path: String, conn: Dictionary, placed: Array[Dictionary], gen: WorldGenerator) -> Dictionary:
	var scene: PackedScene = load(part_path)
	if scene == null:
		return {}
	var temp := scene.instantiate()
	if not (temp is Node3D):
		temp.queue_free()
		return {}
	var node := temp as Node3D
	var local_connectors := _extract_connectors(node)
	if local_connectors.is_empty():
		node.free()
		return {}

	var conn_dir: Vector3 = conn.get("dir", Vector3(0, 0, 1))
	var conn_pos: Vector3 = conn.get("pos", Vector3.ZERO)
	var conn_type := String(conn.get("type", "path"))

	# Intentar con cada conector de la pieza.
	for i in range(local_connectors.size()):
		var lc: Dictionary = local_connectors[i]
		if String(lc.get("type", "path")) != conn_type:
			continue
		# Rotación necesaria para que el conector local mire opuesto al conector existente.
		var local_dir: Vector3 = lc.get("dir", Vector3(0, 0, 1))
		var desired_dir := -conn_dir
		var rot_y := _rotation_deg_to_align(local_dir, desired_dir)
		# Aplicar rotación temporal y calcular offset.
		node.rotation_degrees = Vector3(0, rot_y, 0)
		node.position = Vector3.ZERO
		var lc_world := node.to_global(lc.get("pos", Vector3.ZERO))
		var target_pos := conn_pos - lc_world
		target_pos.y = 0
		node.position = target_pos

		# Ajustar al terreno.
		var y := _get_ground_y_for_part(node, gen)
		node.position.y = y

		# Validar.
		var aabb := _get_part_aabb(node)
		if not _is_part_placement_valid(node, aabb, placed, gen):
			continue

		# Quitar el conector usado para no reabrirlo.
		var new_connectors := _extract_connectors(node)
		var filtered: Array[Dictionary] = []
		for j in range(new_connectors.size()):
			if j == i:
				continue
			filtered.append(new_connectors[j])

		var data := {
			"path": part_path,
			"pos": node.position,
			"rot_y": rot_y,
			"size": node.get("size") if "size" in node else aabb.size,
			"aabb": aabb,
			"connectors": filtered,
			"role": String(node.get("role")) if "role" in node else "ninguno",
			"beds": int(node.get("beds")) if "beds" in node else 0,
		}
		node.free()
		return data

	node.free()
	return {}

func _rotation_deg_to_align(from_dir: Vector3, to_dir: Vector3) -> float:
	var a := atan2(from_dir.x, from_dir.z)
	var b := atan2(to_dir.x, to_dir.z)
	return rad_to_deg(b - a)

func _extract_connectors(node: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in node.find_children("*", "Marker3D", true, false):
		if c.has_meta("connector_dir") or c.has_meta("connector_type") or c.is_in_group("village_connector"):
			var dir: Vector3 = c.get_meta("connector_dir", Vector3(0, 0, 1))
			var ctype := String(c.get_meta("connector_type", "path"))
			# Convertir a espacio local de la pieza.
			var local_pos: Vector3 = node.to_local((c as Node3D).global_position)
			var local_dir: Vector3 = (node.global_transform.basis.inverse() * ((c as Node3D).global_transform.basis * dir)).normalized()
			out.append({"pos": local_pos, "dir": local_dir, "type": ctype})
	return out

func _append_connectors(open_connectors: Array[Dictionary], part_data: Dictionary) -> void:
	var pos: Vector3 = part_data.get("pos", Vector3.ZERO)
	var rot_y := float(part_data.get("rot_y", 0.0))
	var basis := Basis(Vector3.UP, deg_to_rad(rot_y))
	for c in part_data.get("connectors", []):
		var lp: Vector3 = c.get("pos", Vector3.ZERO)
		var ld: Vector3 = c.get("dir", Vector3(0, 0, 1))
		open_connectors.append({
			"pos": pos + basis * lp,
			"dir": (basis * ld).normalized(),
			"type": String(c.get("type", "path")),
			"used": false
		})

func _get_part_aabb(node: Node3D) -> AABB:
	if node.has_method("get_global_aabb"):
		return node.get_global_aabb()
	var size: Vector3 = node.get("size") if "size" in node else Vector3(4, 3, 4)
	var half := size * 0.5
	var local_aabb := AABB(Vector3(-half.x, 0.0, -half.z), size)
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	for p in [
		local_aabb.position,
		local_aabb.position + Vector3(size.x, 0, 0),
		local_aabb.position + Vector3(0, size.y, 0),
		local_aabb.position + Vector3(0, 0, size.z),
		local_aabb.position + Vector3(size.x, size.y, 0),
		local_aabb.position + Vector3(size.x, 0, size.z),
		local_aabb.position + Vector3(0, size.y, size.z),
		local_aabb.position + size,
	]:
		var wp: Vector3 = node.global_transform * p
		min_v = min_v.min(wp)
		max_v = max_v.max(wp)
	return AABB(min_v, max_v - min_v)

func _is_part_placement_valid(node: Node3D, aabb: AABB, placed: Array[Dictionary], gen: WorldGenerator) -> bool:
	# Solapamiento.
	for p in placed:
		var other: AABB = p.get("aabb", AABB())
		var a := aabb.grow(-0.35)
		if a.intersects(other.grow(-0.35)):
			return false

	# Agua: rechazar solo si el centro está en agua/nivel mar.
	var cx := aabb.position.x + aabb.size.x * 0.5
	var cz := aabb.position.z + aabb.size.z * 0.5
	var ch := float(gen.get_height(int(floor(cx)), int(floor(cz))))
	if ch <= WorldGenerator.SEA_LEVEL + 1:
		return false
	return true

func _get_ground_y_for_part(node: Node3D, gen: WorldGenerator) -> float:
	var aabb := _get_part_aabb(node)
	# Muestrear base y usar altura mínima para evitar flotar.
	var min_h := 99999.0
	var max_h := -99999.0
	var sx := 4
	var sz := 4
	for zi in range(sz + 1):
		for xi in range(sx + 1):
			var wx := aabb.position.x + (float(xi) / float(sx)) * aabb.size.x
			var wz := aabb.position.z + (float(zi) / float(sz)) * aabb.size.z
			var h := float(gen.get_height(int(floor(wx)), int(floor(wz))))
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
	# Base en mínimo; la plataforma visual compensará desnivel.
	return min_h - 0.05

func _instantiate_village(village: Dictionary) -> void:
	var container := Node3D.new()
	container.name = "Village_%s_%s" % [str(village["cell"]["x"]), str(village["cell"]["y"])]
	add_child(container)

	for p in village.get("parts", []):
		var path := String(p.get("path", ""))
		var scene: PackedScene = load(path)
		if scene == null:
			continue
		var inst := scene.instantiate() as Node3D
		if inst == null:
			continue
		var posd: Dictionary = p.get("pos", {})
		inst.position = Vector3(float(posd.get("x", 0)), float(posd.get("y", 0)), float(posd.get("z", 0)))
		inst.rotation_degrees.y = float(p.get("rot_y", 0.0))
		container.add_child(inst)

		# Plataforma/base para desnivel.
		_add_support_platform(inst)

		# NPC por rol.
		_spawn_role_npc_for_part(inst)
		# Fogata + 3 aldeanos ambient (sin crafteo).
		_spawn_campfire_group_for_part(inst)

		# Debug.
		if debug_draw:
			_add_debug_for_part(inst)

	# Sin decoraciones random (solo estructuras de bloques).

func _spawn_village_decorations(container: Node3D, village: Dictionary) -> void:
	var centerd: Dictionary = village.get("center", {})
	var center := Vector3(float(centerd.get("x", 0)), float(centerd.get("y", 0)), float(centerd.get("z", 0)))
	var gen := _get_generator()
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash_seed(_get_world_seed(), int(center.x), int(center.z))
	var count := rng.randi_range(6, 12)
	for i in range(count):
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(3.0, 12.0)
		var pos := center + Vector3(cos(ang) * dist, 0, sin(ang) * dist)
		if gen != null:
			pos.y = float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
		var kind := rng.randi_range(0, 3)
		var deco := Node3D.new()
		deco.name = "Deco_%d" % i
		container.add_child(deco)
		deco.global_position = pos
		# Solo cubos 1x1 tipo bloques existentes.
		match kind:
			0:
				# Cajón (tabla)
				_add_cube(deco, Vector3(0,0.5,0), Color(0.72,0.52,0.28,1.0))
			1:
				# Pilar de madera
				_add_cube(deco, Vector3(0,0.5,0), Color(0.45,0.30,0.15,1.0))
				_add_cube(deco, Vector3(0,1.5,0), Color(0.45,0.30,0.15,1.0))
			2:
				# Montón de piedra
				_add_cube(deco, Vector3(0,0.5,0), Color(0.62,0.62,0.65,1.0))
				_add_cube(deco, Vector3(1,0.5,0), Color(0.62,0.62,0.65,1.0))
			_:
				# Saco/arena
				_add_cube(deco, Vector3(0,0.5,0), Color(0.86,0.78,0.55,1.0))

func _add_cube(parent: Node3D, local_pos: Vector3, color: Color) -> void:
	var box := CSGBox3D.new()
	box.size = Vector3(1, 1, 1)
	box.position = local_pos
	box.use_collision = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	box.material = mat
	parent.add_child(box)


func _parts_to_save(placed: Array[Dictionary]) -> Array:
	var out: Array = []
	for p in placed:
		var pos: Vector3 = p.get("pos", Vector3.ZERO)
		out.append({
			"path": String(p.get("path", "")),
			"pos": {"x": pos.x, "y": pos.y, "z": pos.z},
			"rot_y": float(p.get("rot_y", 0.0)),
			"role": String(p.get("role", "ninguno")),
			"beds": int(p.get("beds", 0)),
		})
	return out
func _add_support_platform(part: Node3D) -> void:
	var gen := _get_generator()
	if gen == null:
		return
	var size: Vector3 = part.get("size") if "size" in part else Vector3(4, 3, 4)
	# Calcular desnivel bajo la pieza.
	var base_y := part.global_position.y
	var max_h := -99999.0
	var min_h := 99999.0
	for zi in range(5):
		for xi in range(5):
			var wx := part.global_position.x - size.x * 0.5 + size.x * (float(xi) / 4.0)
			var wz := part.global_position.z - size.z * 0.5 + size.z * (float(zi) / 4.0)
			var h := float(gen.get_height(int(floor(wx)), int(floor(wz))))
			max_h = maxf(max_h, h)
			min_h = minf(min_h, h)
	if max_h - min_h < 0.5:
		return
	var platform := CSGBox3D.new()
	platform.name = "SupportPlatform"
	platform.use_collision = true
	platform.size = Vector3(size.x + 0.4, max(0.4, (base_y - min_h) + 0.4), size.z + 0.4)
	platform.position = Vector3(0, -platform.size.y * 0.5 + 0.05, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.34, 0.22, 1.0)
	mat.roughness = 1.0
	platform.material = mat
	part.add_child(platform)


func _spawn_campfire_group_for_part(part: Node3D) -> void:
	var gen := _get_generator()
	var campfire := Node3D.new()
	campfire.set_script(load("res://scripts/campfire.gd"))
	campfire.name = "Campfire"
	# Colocar fogata cerca de la estructura (fuera de la puerta).
	campfire.position = Vector3(2.5, 0.0, 3.5)
	part.add_child(campfire)
	if gen != null:
		var cgp := campfire.global_position
		campfire.global_position = Vector3(cgp.x, float(gen.get_height(int(floor(cgp.x)), int(floor(cgp.z)))), cgp.z)

	# 3 NPCs ambient repartidos por el area/chunk alrededor de la estructura.
	# Se generan cuando el jugador esté cerca (evita caer al vacio antes de que cargue el terreno).
	var npc_models := [
		"res://assets/NPC/King/King.fbx",
		"res://assets/NPC/Animated Woman-nIItLV9nxS/Formal.fbx",
		"res://assets/NPC/Animated Woman-nIItLV9nxS/Formal.fbx"
	]
	var npc_names := ["Aldeano", "Viajera", "Vecina"]
	# Probabilidad baja de que aparezca una bruja en la aldea.
	var witch_index := -1
	if randf() < 0.12:
		witch_index = randi() % 3
	var offsets := [
		Vector3(-4.5, 0.0, 4.5),
		Vector3(5.5, 0.0, -2.5),
		Vector3(-2.0, 0.0, -5.0)
	]
	for i in range(3):
		var local_pos: Vector3 = offsets[i]
		var world_pos := part.to_global(local_pos)
		if gen != null:
			world_pos.y = float(gen.get_height(int(floor(world_pos.x)), int(floor(world_pos.z))))
		var role := "aldeano"
		var npc_name: String = npc_names[i % npc_names.size()]
		var model_path: String = npc_models[i % npc_models.size()]
		if i == witch_index:
			role = "bruja"
			npc_name = "Bruja"
			model_path = "res://assets/NPC/Witch/Witch.fbx"
		_pending_npc_spawns.append({
			"pos": world_pos,
			"role": role,
			"name": npc_name,
			"model_path": model_path,
			"look_at": campfire.global_position
		})


func _process_pending_npc_spawns() -> void:
	if _pending_npc_spawns.is_empty():
		return
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	var chunk_size := 16
	var cm := _get_chunk_manager()
	if cm != null and "CHUNK_SIZE" in cm:
		chunk_size = int(cm.CHUNK_SIZE)
	var max_dist := float(chunk_size * 1)

	var remaining: Array[Dictionary] = []
	for item in _pending_npc_spawns:
		var pos: Vector3 = item.get("pos", Vector3.ZERO)
		var near := false
		for p in players:
			if p is Node3D and (p as Node3D).global_position.distance_to(pos) <= max_dist:
				near = true
				break
		if not near:
			remaining.append(item)
			continue
		# Esperar a que el chunk del NPC este cargado (con colision/piso).
		if cm != null and cm.has_method("is_chunk_loaded_at_world"):
			if not cm.is_chunk_loaded_at_world(pos):
				remaining.append(item)
				continue

		# Evitar duplicados por rol/posicion.
		if _npc_already_exists(String(item.get("role", "aldeano")), pos):
			continue

		_spawn_npc_direct(item)
	_pending_npc_spawns = remaining

# Retira del mundo los NPCs que ya no están cerca del jugador
# (para ahorrar memoria). Cuando el jugador se acerque de nuevo,
# el NPC reaparece (su definición vuelve a _pending_npc_spawns).
func _cleanup_far_npcs() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	var nearest: Vector3 = Vector3.INF
	for p in players:
		if p is Node3D:
			nearest = (p as Node3D).global_position
	var far: Array = []
	for n in get_tree().get_nodes_in_group("npc"):
		if n == null or not (n is CharacterBody3D):
			continue
		var npc: CharacterBody3D = n
		var def: Dictionary = npc.village_npc_def
		if typeof(def) != TYPE_DICTIONARY or def.is_empty():
			continue
		if nearest.distance_to(npc.global_position) > NPC_DESPAWN_DISTANCE:
			far.append(n)
	# Liberar los NPC lejos y devolver sus definiciones a la cola de aparición.
	for n in far:
		var npc2: CharacterBody3D = n
		var def2: Dictionary = npc2.village_npc_def
		n.queue_free()
		n.remove_from_group("npc")
		if not _pending_npc_spawns.has(def2):
			_pending_npc_spawns.append(def2)

func _npc_already_exists(role: String, pos: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("npc"):
		if n == null or not (n is Node3D):
			continue
		var n3 := n as Node3D
		if role != "aldeano" and n.has_method("get_role") and String(n.get_role()) == role:
			return true
		if n3.global_position.distance_to(pos) < 1.5:
			return true
	return false
func _spawn_role_npc_for_part(part: Node3D) -> void:
	var role := String(part.get("role")) if "role" in part else "ninguno"
	if role == "" or role == "ninguno":
		return
	var spawn_points := []
	if part.has_method("get_spawn_points"):
		spawn_points = part.get_spawn_points()
	var pos := part.global_position + Vector3(0, 0.2, 0)
	if not spawn_points.is_empty() and spawn_points[0] is Node3D:
		pos = (spawn_points[0] as Node3D).global_position
	var gen := _get_generator()
	if gen != null:
		pos.y = float(gen.get_height(int(floor(pos.x)), int(floor(pos.z))))
	# Generar NPC cuando el jugador este cerca (evita caida al vacio).
	_pending_npc_spawns.append({
		"pos": pos,
		"role": role,
		"name": _role_display_name(role),
		"model_path": _role_model_path(role),
		"look_at": Vector3.INF
	})

# Distancia a la que un NPC se considera "lejos" y se retira del mundo.
const NPC_DESPAWN_DISTANCE := 25.0

func _spawn_npc_direct(item: Dictionary) -> void:
	var npc_name := String(item.get("name", "Aldeano"))
	var role := String(item.get("role", "aldeano"))
	var model_path := String(item.get("model_path", ""))
	var pos: Vector3 = Vector3(item.get("pos", Vector3.ZERO)) + Vector3(0, 0.5, 0)
	var look_at_pos: Variant = item.get("look_at", Vector3.INF)
	var npc := CharacterBody3D.new()
	npc.set_script(load("res://scripts/npc.gd"))
	npc.name = "NPC_%s" % role
	npc.npc_name = npc_name
	npc.npc_role = role
	npc.model_path = model_path
	npc.village_npc_def = item
	get_tree().current_scene.add_child(npc)
	npc.global_position = pos
	if look_at_pos is Vector3 and look_at_pos != Vector3.INF:
		var target: Vector3 = look_at_pos
		target.y = npc.global_position.y
		if npc.global_position.distance_to(target) > 0.01:
			npc.look_at(target, Vector3.UP)
			npc.rotation.x = 0
			npc.rotation.z = 0

func _role_display_name(role: String) -> String:
	match role:
		"herrero": return "Herrero"
		"carpintero": return "Carpintero"
		"granjero": return "Granjero"
		_: return "Aldeano"

func _role_model_path(role: String) -> String:
	match role:
		"herrero":
			return "res://assets/NPC/Worker by Quaternius - Yg2bQZO6Hj/Worker.fbx"
		"carpintero":
			return "res://assets/NPC/Hooded Adventurer by Quaternius - y9KWOVG21R/Medieval.fbx"
		"granjero":
			return "res://assets/NPC/Farmer by Quaternius - 7pn3R6hPvE/Farmer.fbx"
		_:
			return "res://assets/NPC/Farmer by Quaternius - 7pn3R6hPvE/Farmer.fbx"

func _hash_seed(world_seed: int, x: int, y: int) -> int:
	var v := int(world_seed)
	v = v ^ (x * 73856093)
	v = v ^ (y * 19349663)
	return abs(v)

@rpc("authority", "reliable")
func receive_village_rpc(village: Dictionary) -> void:
	# Cliente recibe aldea generada por host.
	if typeof(village) != TYPE_DICTIONARY:
		return
	var cell_d: Dictionary = village.get("cell", {})
	var key := _cell_key(Vector2i(int(cell_d.get("x", 0)), int(cell_d.get("y", 0))))
	if _generated_cells.has(key):
		return
	_generated_cells[key] = true
	_villages.append(village)
	_instantiate_village(village)
	print("[VillageGenerator] Aldea recibida por red en celda %s" % key)

# --- Guardado / carga ---
const VILLAGE_LAYOUT_VERSION := 10

func get_save_data() -> Array:
	# Guardar con versión de layout para poder invalidar aldeas viejas.
	var out: Array = []
	for v in _villages:
		if typeof(v) != TYPE_DICTIONARY:
			continue
		var vd: Dictionary = (v as Dictionary).duplicate(true)
		vd["layout_version"] = VILLAGE_LAYOUT_VERSION
		out.append(vd)
	return out

func load_from_save_data(villages_data: Array) -> void:
	# Cargar aldeas guardadas (evita regeneración distinta).
	for v in villages_data:
		if typeof(v) != TYPE_DICTIONARY:
			continue
		# Ignorar layouts viejos o incompletos (aldeas con 1 sola estructura).
		if int((v as Dictionary).get("layout_version", 0)) < VILLAGE_LAYOUT_VERSION:
			continue
		var parts_arr: Array = (v as Dictionary).get("parts", [])
		if parts_arr.size() < 1:
			continue
		var cell_d: Dictionary = v.get("cell", {})
		var key := _cell_key(Vector2i(int(cell_d.get("x", 0)), int(cell_d.get("y", 0))))
		if _generated_cells.has(key):
			continue
		_generated_cells[key] = true
		_villages.append(v)
		_instantiate_village(v)

# --- Debug (F10) ---
func toggle_debug() -> void:
	debug_draw = not debug_draw
	_refresh_debug()
	print("[VillageGenerator] Debug aldeas: %s | aldeas=%d | celdas_generadas=%d | pendientes=%d | seed=%d" % ["ON" if debug_draw else "OFF", _villages.size(), _generated_cells.size(), _pending_cells.size(), _get_world_seed()])
	if _villages.is_empty():
		print("[VillageGenerator] No hay aldeas aún. Muévete para cargar chunks o espera al escaneo.")

# Genera una aldea de prueba cerca de una posición (para debug).
func debug_spawn_near(pos: Vector3) -> bool:
	var gen := _get_generator()
	if gen == null:
		return false
	var center := pos + Vector3(18, 0, 18)
	var cell := Vector2i(9999, int(randf() * 1000))
	var village := _build_village_layout(cell, center, gen)
	if village.is_empty():
		return false
	_villages.append(village)
	_instantiate_village(village)
	print("[VillageGenerator] Aldea DEBUG generada cerca de %s" % str(center))
	return true

func _refresh_debug() -> void:
	for c in _debug_root.get_children():
		c.queue_free()
	if not debug_draw:
		return
	# Dibujar AABBs simples por cada pieza instanciada.
	for village_node in get_children():
		if not (village_node is Node3D):
			continue
		if String(village_node.name) == "VillageDebug":
			continue
		for part in village_node.get_children():
			if part is Node3D and ("size" in part):
				_add_debug_for_part(part)

func _add_debug_for_part(part: Node3D) -> void:
	var size: Vector3 = part.get("size") if "size" in part else Vector3(4, 3, 4)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 1.0, 0.2, 0.15)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = Vector3(0, size.y * 0.5, 0)
	part.add_child(mi)

	# Conectores.
	if part.has_method("get_connectors"):
		for c in part.get_connectors():
			var cm := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.2
			s.height = 0.4
			cm.mesh = s
			var m2 := StandardMaterial3D.new()
			m2.albedo_color = Color(1, 0.8, 0.1, 1)
			m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cm.material_override = m2
			cm.global_position = (c as Node3D).global_position
			_debug_root.add_child(cm)
