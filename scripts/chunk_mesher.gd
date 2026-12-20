class_name ChunkMesher
extends RefCounted
# Generador de malla para chunks usando Greedy Meshing.
# Genera solo caras exteriores visibles y también produce la malla de colisión
# (solo para bloques sólidos).

# Genera los datos de malla de un chunk.
# Devuelve un Dictionary con:
# - "arrays": Array para ArrayMesh (o null si está vacío)
# - "collision_faces": PackedVector3Array de vértices de triángulos para colisión
static func generate_mesh(chunk_data: PackedByteArray, chunk_pos: Vector2i, generator: WorldGenerator) -> Dictionary:
	# Arrays de la malla visual.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	# Caras de colisión (solo bloques sólidos), como lista de vértices de triángulos.
	var collision_faces := PackedVector3Array()

	# Dimensiones del chunk.
	var sx: int = WorldGenerator.CHUNK_SIZE_X
	var sy: int = WorldGenerator.CHUNK_SIZE_Y
	var sz: int = WorldGenerator.CHUNK_SIZE_Z

	# Offset mundial del chunk (en bloques).
	var origin_x: int = chunk_pos.x * sx
	var origin_z: int = chunk_pos.y * sz

	# Recorremos los 3 ejes (0=X, 1=Y, 2=Z).
	for axis in range(3):
		# Definimos los ejes secundarios u y v de forma explícita.
		var u_axis: int = 0
		var v_axis: int = 0
		if axis == 0:
			u_axis = 1 # Y
			v_axis = 2 # Z
		elif axis == 1:
			u_axis = 0 # X
			v_axis = 2 # Z
		else:
			u_axis = 0 # X
			v_axis = 1 # Y

		var dims: Array[int] = [sx, sy, sz]
		var du_size: int = dims[u_axis]
		var dv_size: int = dims[v_axis]
		var d_size: int = dims[axis]

		# Iteramos las dos direcciones de la normal (+1 y -1).
		for dir in [1, -1]:
			# Máscara 2D para greedy meshing.
			var mask := PackedInt32Array()
			mask.resize(du_size * dv_size)

			# Recorremos cada "rebanada" a lo largo del eje principal.
			for d in range(d_size):
				# Construimos la máscara para esta rebanada.
				for iv in range(dv_size):
					for iu in range(du_size):
						var pos := _coords(axis, u_axis, v_axis, d, iu, iv)
						var x: int = pos.x
						var y: int = pos.y
						var z: int = pos.z

						var block_id: int = WorldGenerator.get_block_in_chunk(chunk_data, x, y, z)
						if block_id == -1:
							block_id = BlockTypes.AIRE

						# Bloque vecino en la dirección de la normal.
						var nx: int = x
						var ny: int = y
						var nz: int = z
						if axis == 0:
							nx += dir
						elif axis == 1:
							ny += dir
						else:
							nz += dir

						var neighbor_id: int = _get_block(chunk_data, nx, ny, nz, origin_x, origin_z, generator)

						var mask_val: int = 0
						if _should_render_face(block_id, neighbor_id):
							mask_val = block_id
						mask[iu + iv * du_size] = mask_val

				# Greedy meshing sobre la máscara.
				var iv2: int = 0
				while iv2 < dv_size:
					var iu2: int = 0
					while iu2 < du_size:
						var m: int = mask[iu2 + iv2 * du_size]
						if m == 0:
							iu2 += 1
							continue

						# Calculamos el ancho del rectángulo.
						var width: int = 1
						while (iu2 + width) < du_size and mask[(iu2 + width) + iv2 * du_size] == m:
							width += 1

						# Calculamos la altura del rectángulo.
						var height: int = 1
						var done: bool = false
						while (iv2 + height) < dv_size and not done:
							for k in range(width):
								if mask[(iu2 + k) + (iv2 + height) * du_size] != m:
									done = true
									break
							if not done:
								height += 1

						# Emitimos el quad para este rectángulo fusionado.
						_emit_quad(
							vertices, normals, uvs, indices, collision_faces,
							axis, u_axis, v_axis, dir, d, iu2, iv2, width, height, m
						)

						# Limpiamos la máscara en la zona fusionada.
						for dvv in range(height):
							for duu in range(width):
								mask[(iu2 + duu) + (iv2 + dvv) * du_size] = 0

						iu2 += width
					iv2 += 1

	# Si no hay geometría, devolvemos arrays vacíos/nulos.
	if vertices.is_empty():
		return {"arrays": null, "collision_faces": collision_faces}

	# Construimos el array para ArrayMesh.
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	return {"arrays": arrays, "collision_faces": collision_faces}

# Convierte índices (axis, u_axis, v_axis, d, iu, iv) a coordenadas locales de chunk (x,y,z).
static func _coords(axis: int, u_axis: int, v_axis: int, d: int, iu: int, iv: int) -> Vector3i:
	var arr: Array[int] = [0, 0, 0]
	arr[axis] = d
	arr[u_axis] = iu
	arr[v_axis] = iv
	return Vector3i(arr[0], arr[1], arr[2])

# Obtiene un bloque para meshing: usa datos del chunk si está dentro, o el generador si está fuera.
static func _get_block(chunk_data: PackedByteArray, x: int, y: int, z: int, origin_x: int, origin_z: int, generator: WorldGenerator) -> int:
	# Vertical fuera del mundo.
	if y < 0 or y >= WorldGenerator.CHUNK_SIZE_Y:
		return BlockTypes.AIRE
	# Dentro del chunk.
	if x >= 0 and x < WorldGenerator.CHUNK_SIZE_X and z >= 0 and z < WorldGenerator.CHUNK_SIZE_Z:
		return int(chunk_data[WorldGenerator._index(x, y, z)])
	# Fuera del chunk: consultamos al generador (determinista, seguro para hilos).
	var wx: int = origin_x + x
	var wz: int = origin_z + z
	return generator.get_block_world(wx, y, wz)

# Decide si hay que dibujar una cara entre el bloque actual y el vecino.
static func _should_render_face(block_id: int, neighbor_id: int) -> bool:
	if block_id == BlockTypes.AIRE:
		return false
	# Bloques sólidos: se dibujan si el vecino no es sólido.
	if BlockTypes.is_solid(block_id):
		return not BlockTypes.is_solid(neighbor_id)
	# Bloques transparentes no sólidos (agua): se dibujan contra aire.
	if block_id == BlockTypes.AGUA:
		return neighbor_id == BlockTypes.AIRE
	return false

# Emite un quad fusionado (greedy) a los arrays de malla.
static func _emit_quad(
		vertices: PackedVector3Array,
		normals: PackedVector3Array,
		uvs: PackedVector2Array,
		indices: PackedInt32Array,
		collision_faces: PackedVector3Array,
		axis: int,
		u_axis: int,
		v_axis: int,
		dir: int,
		d: int,
		iu: int,
		iv: int,
		width: int,
		height: int,
		block_id: int
	) -> void:
	# Normal de la cara.
	var normal := Vector3.ZERO
	normal[axis] = float(dir)

	# Esquina base del quad.
	var p_arr: Array[float] = [0.0, 0.0, 0.0]
	p_arr[axis] = float(d + (1 if dir > 0 else 0))
	p_arr[u_axis] = float(iu)
	p_arr[v_axis] = float(iv)
	var p := Vector3(p_arr[0], p_arr[1], p_arr[2])

	# Vectores de extensión del quad.
	var du_arr: Array[float] = [0.0, 0.0, 0.0]
	du_arr[u_axis] = float(width)
	var du_vec := Vector3(du_arr[0], du_arr[1], du_arr[2])

	var dv_arr: Array[float] = [0.0, 0.0, 0.0]
	dv_arr[v_axis] = float(height)
	var dv_vec := Vector3(dv_arr[0], dv_arr[1], dv_arr[2])

	# Construimos 4 esquinas.
	var v1 := p
	var v2 := p + du_vec
	var v3 := p + du_vec + dv_vec
	var v4 := p + dv_vec

	# UVs según el tipo de bloque y la cara.
	var uv_rect: Rect2 = _get_uv_rect(block_id, normal)
	# Repetimos la textura según el tamaño del quad (tiling por bloque).
	var uv1 := Vector2(uv_rect.position.x, uv_rect.position.y)
	var uv2p := Vector2(uv_rect.position.x + uv_rect.size.x * float(width), uv_rect.position.y)
	var uv3 := Vector2(uv_rect.position.x + uv_rect.size.x * float(width), uv_rect.position.y + uv_rect.size.y * float(height))
	var uv4 := Vector2(uv_rect.position.x, uv_rect.position.y + uv_rect.size.y * float(height))

	# Aseguramos winding correcto según la normal deseada.
	# Calculamos la normal geométrica y la comparamos con la normal esperada.
	var geom_normal: Vector3 = (v2 - v1).cross(v4 - v1)
	if geom_normal.dot(normal) < 0.0:
		# Invertimos el winding (intercambiamos v2/v4 y sus UVs).
		var tmp := v2
		v2 = v4
		v4 = tmp
		var tmp_uv := uv2p
		uv2p = uv4
		uv4 = tmp_uv

	var base_index: int = vertices.size()

	vertices.append(v1)
	vertices.append(v2)
	vertices.append(v3)
	vertices.append(v4)

	normals.append(normal)
	normals.append(normal)
	normals.append(normal)
	normals.append(normal)

	uvs.append(uv1)
	uvs.append(uv2p)
	uvs.append(uv3)
	uvs.append(uv4)

	# Dos triángulos por quad.
	indices.append(base_index + 0)
	indices.append(base_index + 1)
	indices.append(base_index + 2)
	indices.append(base_index + 0)
	indices.append(base_index + 2)
	indices.append(base_index + 3)

	# Colisión solo para bloques sólidos.
	if BlockTypes.is_solid(block_id):
		collision_faces.append(v1)
		collision_faces.append(v2)
		collision_faces.append(v3)
		collision_faces.append(v1)
		collision_faces.append(v3)
		collision_faces.append(v4)

# Devuelve el rectángulo UV para una cara de un bloque.
# Usa la textura KayKit (block_bits_texture.png) como atlas.
static func _get_uv_rect(block_id: int, normal: Vector3) -> Rect2:
	return BlockTypes.get_uv_rect_kaykit(block_id, normal)
