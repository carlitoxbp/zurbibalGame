class_name WorldGenerator
extends RefCounted
# Generador procedural del mundo.
# Crea datos de bloques por chunk usando FastNoiseLite (Perlin) para altura y biomas.
# También genera cuevas simples mediante ruido 3D.

# Tamaño de chunk (en bloques).
const CHUNK_SIZE_X: int = 16
const CHUNK_SIZE_Z: int = 16
const CHUNK_SIZE_Y: int = 64

# Nivel del mar (altura Y). Por debajo o igual se puede rellenar con agua.
const SEA_LEVEL: int = 18

# Biomas disponibles.
enum Biome {
	PRADERA = 0,
	BOSQUE = 1,
	PLAYA = 2,
	MONTANA = 3,
	OCEANO = 4,
}

# Semilla del mundo (configurable).
var seed: int = 1337

# Overrides de altura (ediciones de terreno). Clave "x,z" -> altura int.
var height_overrides: Dictionary = {}

# Ruido para la altura del terreno.
var _noise_height: FastNoiseLite
# Ruido para seleccionar biomas.
var _noise_biome: FastNoiseLite
# Ruido 3D para cuevas.
var _noise_caves: FastNoiseLite
# Ruido para detalle/variación adicional.
var _noise_detail: FastNoiseLite

func _init(world_seed: int = 1337) -> void:
	seed = world_seed
	_setup_noise()

# Cambia la semilla y reconfigura los ruidos.
# Nota: no regenera chunks; TerrainManager debe regenerar si se llama en runtime.
func set_seed(new_seed: int) -> void:
	seed = new_seed
	_setup_noise()

# Configura los ruidos con la semilla indicada.
func _setup_noise() -> void:
	_noise_height = FastNoiseLite.new()
	_noise_height.seed = seed
	_noise_height.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_height.frequency = 0.015
	_noise_height.fractal_octaves = 4
	_noise_height.fractal_gain = 0.5
	_noise_height.fractal_lacunarity = 2.0

	_noise_biome = FastNoiseLite.new()
	_noise_biome.seed = seed + 101
	_noise_biome.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_biome.frequency = 0.004
	_noise_biome.fractal_octaves = 2

	_noise_caves = FastNoiseLite.new()
	_noise_caves.seed = seed + 202
	_noise_caves.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_caves.frequency = 0.07
	_noise_caves.fractal_octaves = 2

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = seed + 303
	_noise_detail.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_detail.frequency = 0.05
	_noise_detail.fractal_octaves = 2

# Devuelve el bioma para una posición XZ del mundo.
func get_biome(wx: int, wz: int) -> int:
	var v: float = _noise_biome.get_noise_2d(float(wx), float(wz))
	# Mapeo simple por rangos del ruido [-1, 1].
	if v < -0.45:
		return Biome.OCEANO
	elif v < -0.25:
		return Biome.PLAYA
	elif v < 0.15:
		return Biome.PRADERA
	elif v < 0.45:
		return Biome.BOSQUE
	else:
		return Biome.MONTANA

# Calcula la altura del terreno (Y máxima sólida) para una columna XZ.
func get_height(wx: int, wz: int) -> int:
	var key := "%d,%d" % [wx, wz]
	if height_overrides.has(key):
		return int(height_overrides[key])
	return get_base_height(wx, wz)

func get_base_height(wx: int, wz: int) -> int:
	var biome: int = get_biome(wx, wz)
	var n: float = _noise_height.get_noise_2d(float(wx), float(wz))
	var detail: float = _noise_detail.get_noise_2d(float(wx), float(wz)) * 0.35

	match biome:
		Biome.OCEANO:
			# Fondo marino suave.
			return int(clamp(float(SEA_LEVEL - 7) + n * 2.0 + detail, 4.0, float(SEA_LEVEL - 1)))
		Biome.PLAYA:
			# Costa baja y suave.
			return int(clamp(float(SEA_LEVEL) + n * 1.5 + detail * 0.5, float(SEA_LEVEL - 1), float(SEA_LEVEL + 2)))
		Biome.PRADERA:
			return int(clamp(22.0 + n * 5.0 + detail * 2.0, 16.0, 34.0))
		Biome.BOSQUE:
			return int(clamp(24.0 + n * 6.0 + detail * 2.5, 17.0, 36.0))
		Biome.MONTANA:
			var mountain: float = pow(absf(n), 0.65) * 20.0
			if n < 0.0:
				mountain = -mountain * 0.3
			return int(clamp(30.0 + mountain + detail * 2.0, 24.0, 52.0))

	# Fallback seguro.
	return int(clamp(20.0 + n * 5.0, 10.0, 40.0))

func _is_cave(wx: int, wy: int, wz: int, surface_height: int) -> bool:
	# No cavar cerca de la superficie ni muy abajo del todo para evitar agujeros feos.
	if wy <= 2:
		return false
	if wy >= surface_height - 2:
		return false
	# No generar cuevas bajo el agua cerca del nivel del mar para simplificar.
	if surface_height <= SEA_LEVEL and wy <= SEA_LEVEL:
		return false
	var n: float = _noise_caves.get_noise_3d(float(wx), float(wy) * 1.2, float(wz))
	# Umbral: valores altos crean cavidades.
	return n > 0.62

# Devuelve el bloque de una posición del mundo (coordenadas globales de bloque).
# Esta función es determinista y se usa tanto para generar chunks como para consultar bordes.
func get_block_world(wx: int, wy: int, wz: int) -> int:
	# Fuera de límites verticales: aire.
	if wy < 0 or wy >= CHUNK_SIZE_Y:
		return BlockTypes.AIRE

	var surface: int = get_height(wx, wz)
	var biome: int = get_biome(wx, wz)

	# Sobre la superficie: aire (o agua si está bajo el nivel del mar).
	if wy > surface:
		if wy <= SEA_LEVEL:
			return BlockTypes.AGUA
		return BlockTypes.AIRE

	# Bloque superficial.
	if wy == surface:
		# Si la superficie está bajo el agua, ponemos arena.
		if surface < SEA_LEVEL - 1:
			return BlockTypes.ARENA
		if surface <= SEA_LEVEL + 1 and biome == Biome.PLAYA:
			return BlockTypes.ARENA
		if biome == Biome.MONTANA and surface > SEA_LEVEL + 18:
			return BlockTypes.PIEDRA
		if biome == Biome.PLAYA or biome == Biome.OCEANO:
			return BlockTypes.ARENA
		return BlockTypes.HIERBA

	# Subsuelo cercano a la superficie.
	if wy >= surface - 3:
		# Cuevas (no en el subsuelo inmediato si está muy expuesto, pero dejamos regla general).
		if _is_cave(wx, wy, wz, surface):
			return BlockTypes.AIRE
		if biome == Biome.PLAYA or biome == Biome.OCEANO or surface <= SEA_LEVEL + 1:
			return BlockTypes.ARENA
		return BlockTypes.TIERRA

	# Piedra profunda.
	if _is_cave(wx, wy, wz, surface):
		return BlockTypes.AIRE

	# Generación simple de menas según profundidad.
	var ore_roll: float = _ore_noise(wx, wy, wz)
	if wy < 12 and ore_roll > 0.82:
		return BlockTypes.DIAMANTE
	if wy < 24 and ore_roll > 0.74:
		return BlockTypes.ORO
	if wy < 40 and ore_roll > 0.66:
		return BlockTypes.HIERRO

	return BlockTypes.PIEDRA

# Ruido determinista auxiliar para decidir menas (basado en ruido 3D).
func _ore_noise(wx: int, wy: int, wz: int) -> float:
	# Reutilizamos el ruido de detalle con un offset para variar el patrón.
	var n: float = _noise_detail.get_noise_3d(float(wx) * 1.7, float(wy) * 2.1, float(wz) * 1.7)
	return (n + 1.0) * 0.5

# Genera los datos de un chunk completo y los devuelve como PackedByteArray.
# Índice: x + z * CHUNK_SIZE_X + y * CHUNK_SIZE_X * CHUNK_SIZE_Z
func generate_chunk(chunk_x: int, chunk_z: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(CHUNK_SIZE_X * CHUNK_SIZE_Y * CHUNK_SIZE_Z)

	var origin_x: int = chunk_x * CHUNK_SIZE_X
	var origin_z: int = chunk_z * CHUNK_SIZE_Z

	for y in range(CHUNK_SIZE_Y):
		for z in range(CHUNK_SIZE_Z):
			for x in range(CHUNK_SIZE_X):
				var wx: int = origin_x + x
				var wz: int = origin_z + z
				var block_id: int = get_block_world(wx, y, wz)
				var idx: int = _index(x, y, z)
				data[idx] = block_id

	# Decoración simple: árboles en bioma bosque.
	_place_trees(data, chunk_x, chunk_z)

	return data

# Calcula el índice lineal dentro del array del chunk.
static func _index(x: int, y: int, z: int) -> int:
	return x + z * CHUNK_SIZE_X + y * CHUNK_SIZE_X * CHUNK_SIZE_Z

# Obtiene un bloque del array de chunk de forma segura.
static func get_block_in_chunk(data: PackedByteArray, x: int, y: int, z: int) -> int:
	if x < 0 or x >= CHUNK_SIZE_X or y < 0 or y >= CHUNK_SIZE_Y or z < 0 or z >= CHUNK_SIZE_Z:
		return -1 # Fuera del chunk (señal para consultar al generador).
	return int(data[_index(x, y, z)])

# Escribe un bloque en el array de chunk (si está dentro de límites).
static func set_block_in_chunk(data: PackedByteArray, x: int, y: int, z: int, block_id: int) -> void:
	if x < 0 or x >= CHUNK_SIZE_X or y < 0 or y >= CHUNK_SIZE_Y or z < 0 or z >= CHUNK_SIZE_Z:
		return
	data[_index(x, y, z)] = block_id

# Coloca árboles simples en el bioma bosque.
# Se hace de forma determinista usando una función hash sobre la posición.
func _place_trees(data: PackedByteArray, chunk_x: int, chunk_z: int) -> void:
	var origin_x: int = chunk_x * CHUNK_SIZE_X
	var origin_z: int = chunk_z * CHUNK_SIZE_Z

	for z in range(2, CHUNK_SIZE_Z - 2):
		for x in range(2, CHUNK_SIZE_X - 2):
			var wx: int = origin_x + x
			var wz: int = origin_z + z
			var biome: int = get_biome(wx, wz)
			if biome != Biome.BOSQUE:
				continue
			# Probabilidad baja y determinista de árbol.
			if not _is_tree_spot(wx, wz):
				continue
			var surface: int = get_height(wx, wz)
			if surface <= SEA_LEVEL or surface >= CHUNK_SIZE_Y - 6:
				continue
			# Confirmar que el bloque superficial es hierba.
			if get_block_in_chunk(data, x, surface, z) != BlockTypes.HIERBA:
				continue
			# Tronco (3-4 bloques de madera).
			var trunk_h: int = 3 + (abs(wx * 31 + wz * 17) % 2)
			for i in range(1, trunk_h + 1):
				set_block_in_chunk(data, x, surface + i, z, BlockTypes.MADERA)
			# Copa simple de hojas (usamos HIERBA como hoja simple para no añadir otro bloque).
			var top_y: int = surface + trunk_h
			for dy in range(0, 2):
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						var lx: int = x + dx
						var ly: int = top_y + dy
						var lz: int = z + dz
						if lx < 0 or lx >= CHUNK_SIZE_X or lz < 0 or lz >= CHUNK_SIZE_Z or ly >= CHUNK_SIZE_Y:
							continue
						# Forma redondeada simple.
						if abs(dx) == 2 and abs(dz) == 2:
							continue
						if get_block_in_chunk(data, lx, ly, lz) == BlockTypes.AIRE:
							set_block_in_chunk(data, lx, ly, lz, BlockTypes.HIERBA)
			# Copa superior más pequeña.
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var lx: int = x + dx
					var ly: int = top_y + 2
					var lz: int = z + dz
					if lx < 0 or lx >= CHUNK_SIZE_X or lz < 0 or lz >= CHUNK_SIZE_Z or ly >= CHUNK_SIZE_Y:
						continue
					if get_block_in_chunk(data, lx, ly, lz) == BlockTypes.AIRE:
						set_block_in_chunk(data, lx, ly, lz, BlockTypes.HIERBA)

# Decide de forma determinista si una columna debe tener un árbol.
func _is_tree_spot(wx: int, wz: int) -> bool:
	var h: int = int(abs((wx * 73856093) ^ (wz * 19349663) ^ (seed * 83492791)))
	return (h % 29) == 0
