class_name BlockTypes
extends RefCounted
# Definición de tipos de bloques y sus propiedades.
# Aquí se centraliza la información de cada bloque: solidez, dureza, herramienta y drop.

# Tipos de herramienta requeridos para minar un bloque.
enum ToolType {
	NINGUNA = 0, # Se puede romper sin herramienta específica.
	MANO = 1,    # Se puede romper con la mano.
	PICO = 2,    # Requiere pico.
	PALA = 3,    # Requiere pala.
	HACHA = 4,   # Requiere hacha.
}

# IDs de bloques. AIRE debe ser 0 para representar espacio vacío.
enum {
	AIRE = 0,
	TIERRA = 1,
	HIERBA = 2,
	PIEDRA = 3,
	MADERA = 4,
	ARENA = 5,
	AGUA = 6,
	HIERRO = 7,
	ORO = 8,
	DIAMANTE = 9,
}

# Número total de tipos de bloque (incluye AIRE).
const BLOCK_COUNT: int = 10

# Tamaño del atlas de texturas en tiles (tiles por fila/columna).
const ATLAS_TILES: int = 4

# Datos por bloque: dureza, herramienta requerida y bloque que suelta al romperse.
# - hardness: tiempo/ resistencia relativa (0 = instantáneo / no aplicable).
# - tool: herramienta requerida (ToolType).
# - drop: ID del bloque que se obtiene al romperlo.
const DATA: Dictionary = {
	AIRE:     {"hardness": 0.0, "tool": ToolType.NINGUNA, "drop": AIRE,     "solid": false, "transparent": true,  "name": "Aire"},
	TIERRA:   {"hardness": 0.5, "tool": ToolType.PALA,    "drop": TIERRA,   "solid": true,  "transparent": false, "name": "Tierra"},
	HIERBA:   {"hardness": 0.6, "tool": ToolType.PALA,    "drop": TIERRA,   "solid": true,  "transparent": false, "name": "Hierba"},
	PIEDRA:   {"hardness": 1.5, "tool": ToolType.PICO,    "drop": PIEDRA,   "solid": true,  "transparent": false, "name": "Piedra"},
	MADERA:   {"hardness": 2.0, "tool": ToolType.HACHA,   "drop": MADERA,   "solid": true,  "transparent": false, "name": "Madera"},
	ARENA:    {"hardness": 0.5, "tool": ToolType.PALA,    "drop": ARENA,    "solid": true,  "transparent": false, "name": "Arena"},
	AGUA:     {"hardness": 0.0, "tool": ToolType.NINGUNA, "drop": AIRE,     "solid": false, "transparent": true,  "name": "Agua"},
	HIERRO:   {"hardness": 3.0, "tool": ToolType.PICO,    "drop": HIERRO,   "solid": true,  "transparent": false, "name": "Hierro"},
	ORO:      {"hardness": 3.0, "tool": ToolType.PICO,    "drop": ORO,      "solid": true,  "transparent": false, "name": "Oro"},
	DIAMANTE: {"hardness": 4.0, "tool": ToolType.PICO,    "drop": DIAMANTE, "solid": true,  "transparent": false, "name": "Diamante"},
}

# Índices de tile en el atlas (compatibilidad).
const TILE_DIRT: int = 0
const TILE_GRASS_TOP: int = 1
const TILE_GRASS_SIDE: int = 2
const TILE_STONE: int = 3
const TILE_WOOD: int = 4
const TILE_SAND: int = 5
const TILE_WATER: int = 6
const TILE_IRON: int = 7
const TILE_GOLD: int = 8
const TILE_DIAMOND: int = 9

# Devuelve los tiles [arriba, abajo, lado] para un tipo de bloque (compatibilidad).
static func get_tiles(block_id: int) -> Array[int]:
	match block_id:
		TIERRA:
			return [TILE_DIRT, TILE_DIRT, TILE_DIRT]
		HIERBA:
			return [TILE_GRASS_TOP, TILE_DIRT, TILE_GRASS_SIDE]
		PIEDRA:
			return [TILE_STONE, TILE_STONE, TILE_STONE]
		MADERA:
			return [TILE_WOOD, TILE_WOOD, TILE_WOOD]
		ARENA:
			return [TILE_SAND, TILE_SAND, TILE_SAND]
		AGUA:
			return [TILE_WATER, TILE_WATER, TILE_WATER]
		HIERRO:
			return [TILE_IRON, TILE_IRON, TILE_IRON]
		ORO:
			return [TILE_GOLD, TILE_GOLD, TILE_GOLD]
		DIAMANTE:
			return [TILE_DIAMOND, TILE_DIAMOND, TILE_DIAMOND]
		_:
			return [TILE_DIRT, TILE_DIRT, TILE_DIRT]

# UVs directos en la textura KayKit (block_bits_texture.png, paleta 1024x1024).
# Devuelve Rect2 (x,y,w,h) en espacio UV 0..1 para la cara solicitada.
# Usamos pequeñas regiones para que el bloque se vea con color/textura del pack.
static func get_uv_rect_kaykit(block_id: int, normal: Vector3) -> Rect2:
	var top := Vector2(0.0, 0.0)
	var side := Vector2(0.0, 0.0)
	var bottom := Vector2(0.0, 0.0)

	match block_id:
		TIERRA:
			top = Vector2(0.62, 0.10); side = top; bottom = top # marrón tierra
		HIERBA:
			top = Vector2(0.38, 0.78); side = Vector2(0.62, 0.10); bottom = Vector2(0.62, 0.10) # verde arriba, tierra lados
		PIEDRA:
			top = Vector2(0.25, 0.12); side = top; bottom = top # gris piedra
		MADERA:
			top = Vector2(0.75, 0.10); side = Vector2(0.75, 0.10); bottom = top # marrón madera
		ARENA:
			top = Vector2(0.88, 0.10); side = top; bottom = top # arena clara
		AGUA:
			top = Vector2(0.05, 0.78); side = top; bottom = top # azul agua
		HIERRO:
			top = Vector2(0.12, 0.12); side = Vector2(0.25, 0.12); bottom = Vector2(0.25, 0.12) # plata sobre piedra
		ORO:
			top = Vector2(0.25, 0.30); side = Vector2(0.25, 0.12); bottom = Vector2(0.25, 0.12) # dorado sobre piedra
		DIAMANTE:
			top = Vector2(0.05, 0.86); side = Vector2(0.25, 0.12); bottom = Vector2(0.25, 0.12) # azul sobre piedra
		_:
			top = Vector2(0.62, 0.10); side = top; bottom = top

	var p: Vector2 = side
	if normal.y > 0.5:
		p = top
	elif normal.y < -0.5:
		p = bottom

	# Región pequeña de la textura para evitar mezclar colores del atlas.
	var size := 0.04
	return Rect2(p.x, p.y, size, size)

# Indica si el bloque es sólido (tiene colisión y ocluye caras).
static func is_solid(block_id: int) -> bool:
	if not DATA.has(block_id):
		return false
	return DATA[block_id]["solid"]

# Indica si el bloque es transparente (no ocluye caras vecinas).
static func is_transparent(block_id: int) -> bool:
	if not DATA.has(block_id):
		return true
	return DATA[block_id]["transparent"]

# Devuelve la dureza del bloque.
static func get_hardness(block_id: int) -> float:
	if not DATA.has(block_id):
		return 0.0
	return float(DATA[block_id]["hardness"])

# Devuelve la herramienta requerida.
static func get_tool(block_id: int) -> int:
	if not DATA.has(block_id):
		return ToolType.NINGUNA
	return int(DATA[block_id]["tool"])

# Devuelve el ID del bloque que suelta al romperse.
static func get_drop(block_id: int) -> int:
	if not DATA.has(block_id):
		return AIRE
	return int(DATA[block_id]["drop"])

# Devuelve el nombre legible del bloque.
static func get_block_name(block_id: int) -> String:
	if not DATA.has(block_id):
		return "Desconocido"
	return String(DATA[block_id]["name"])
