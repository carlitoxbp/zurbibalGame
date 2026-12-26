class_name ItemDatabase
extends RefCounted
# Base de datos de ?tems (estilo simple tipo Minecraft).
# Define propiedades b?sicas: nombre, tipo, icono, durabilidad, da?o/velocidad, descripci?n.

enum ItemType { RECURSO, HERRAMIENTA, CONSUMIBLE, COLOCABLE }

const ITEMS := {
	# Recursos
	"madera": {
		"id": "madera",
		"nombre": "Madera",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/wood.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Tronco de madera. Sirve para craftear tablas y combustible b?sico."
	},
	"tablas": {
		"id": "tablas",
		"nombre": "Tablas",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/wood.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Tablas de madera procesada."
	},
	"palo": {
		"id": "palo",
		"nombre": "Palo",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/stick.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Palo de madera para herramientas."
	},
	"piedra": {
		"id": "piedra",
		"nombre": "Piedra",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/stone.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Piedra com?n."
	},
	"hierro": {
		"id": "hierro",
		"nombre": "Hierro",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/ingot.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Mineral de hierro."
	},
	"fibra": {
		"id": "fibra",
		"nombre": "Fibra",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/grass.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Fibra vegetal (hierba/ca?a)."
	},
	"cuerda": {
		"id": "cuerda",
		"nombre": "Cuerda",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/fishhook.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Cuerda hecha de fibra."
	},

	# Herramientas - picos
	"pico_madera": {
		"id": "pico_madera",
		"nombre": "Pico de madera",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/pickaxe.png",
		"durabilidad": 40,
		"danio": 2.0,
		"velocidad": 1.0, # multiplicador de minado
		"descripcion": "Pico b?sico. Permite picar piedra/minerales lentamente."
	},
	"pico_piedra": {
		"id": "pico_piedra",
		"nombre": "Pico de piedra",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/pickaxe.png",
		"durabilidad": 80,
		"danio": 3.0,
		"velocidad": 2.0,
		"descripcion": "Pico de piedra. Mina m?s r?pido."
	},
	"pico_hierro": {
		"id": "pico_hierro",
		"nombre": "Pico de hierro",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/pickaxe.png",
		"durabilidad": 160,
		"danio": 4.0,
		"velocidad": 4.0,
		"descripcion": "Pico de hierro. Mina mucho m?s r?pido."
	},
	"pala_madera": {
		"id": "pala_madera",
		"nombre": "Pala de madera",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/shovel.png",
		"durabilidad": 60,
		"danio": 1.2,
		"velocidad": 1.2,
		"descripcion": "Pala basica para cavar tierra."
	},
	"pala_piedra": {
		"id": "pala_piedra",
		"nombre": "Pala de piedra",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/shovel.png",
		"durabilidad": 120,
		"danio": 1.8,
		"velocidad": 1.6,
		"descripcion": "Pala resistente para cavar."
	},
	"pala_hierro": {
		"id": "pala_hierro",
		"nombre": "Pala de hierro",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/shovel.png",
		"durabilidad": 180,
		"danio": 2.5,
		"velocidad": 2.0,
		"descripcion": "Pala potente para cavar rapido."
	},

	# Herramientas - hachas
	"hacha_madera": {
		"id": "hacha_madera",
		"nombre": "Hacha de madera",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/axe.png",
		"durabilidad": 40,
		"danio": 5.0,
		"velocidad": 1.5,
		"descripcion": "Hacha básica para talar y también hace daño a mobs."
	},
	"hacha_piedra": {
		"id": "hacha_piedra",
		"nombre": "Hacha de piedra",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/axe.png",
		"durabilidad": 80,
		"danio": 7.0,
		"velocidad": 2.5,
		"descripcion": "Hacha de piedra para talar y hacer buen daño a mobs."
	},

	# Colocables / herramientas especiales
	"antorcha": {
		"id": "antorcha",
		"nombre": "Antorcha",
		"tipo": ItemType.COLOCABLE,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/6-buildings/torch.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Ilumina el ?rea (radio ~8 bloques) y evita spawns cerca."
	},
	"cana_pescar": {
		"id": "cana_pescar",
		"nombre": "Caña de pescar",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/fishing-rod.png",
		"durabilidad": 30,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Permite pescar al apuntar al agua con clic derecho."
	},
	"bote": {
		"id": "bote",
		"nombre": "Bote",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/chest.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Colócalo en el agua para navegar (clic derecho)."
	},
	"cebo": {
		"id": "cebo",
		"nombre": "Cebo",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Cebo para pescar (hecho con carne y cuerda)."
	},
	# Armas
	"espada": {
		"id": "espada",
		"nombre": "Espada",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/sword.png",
		"durabilidad": 100,
		"danio": 8.0,
		"velocidad": 1.0,
		"descripcion": "Espada de una mano para combate."
	},
	"espada_grande": {
		"id": "espada_grande",
		"nombre": "Espada grande",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/sword.png",
		"durabilidad": 140,
		"danio": 12.0,
		"velocidad": 0.9,
		"descripcion": "Espada de dos manos, mucho daño."
	},
	"daga": {
		"id": "daga",
		"nombre": "Daga",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/dagger.png",
		"durabilidad": 80,
		"danio": 6.0,
		"velocidad": 1.2,
		"descripcion": "Daga rápida para combate cercano."
	},
	"lanza": {
		"id": "lanza",
		"nombre": "Lanza",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/spear.png",
		"durabilidad": 90,
		"danio": 9.0,
		"velocidad": 1.0,
		"descripcion": "Lanza de largo alcance."
	},
	"arco": {
		"id": "arco",
		"nombre": "Arco",
		"tipo": ItemType.HERRAMIENTA,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/bow.png",
		"durabilidad": 120,
		"danio": 6.0,
		"velocidad": 1.0,
		"descripcion": "Dispara flechas. Mantén clic derecho para cargar más distancia."
	},
	"flecha": {
		"id": "flecha",
		"nombre": "Flecha",
		"tipo": ItemType.RECURSO,
		"icono": "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/3-gear/arrow.png",
		"durabilidad": 0,
		"danio": 0.0,
		"velocidad": 1.0,
		"descripcion": "Munición para el arco."
	},

	# Consumibles existentes
	"bayas": {"id":"bayas","nombre":"Bayas","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/apple.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Comida simple. Restaura hambre."},
	"hongos": {"id":"hongos","nombre":"Hongos","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/grass.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Hongo comestible."},
	"carne_cruda": {"id":"carne_cruda","nombre":"Carne cruda","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Mejor cocinarla antes de comer."},
	"carne_cocida": {"id":"carne_cocida","nombre":"Carne cocida","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat-cooked.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Restaura bastante hambre."},
	"carne_dragon": {"id":"carne_dragon","nombre":"Carne de dragón","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat-cooked.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Carne legendaria. Cura toda la vida."},
	"hueso": {"id":"hueso","nombre":"Hueso","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/1-game/skull.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"?til para domesticar lobos."},
	"trigo": {"id":"trigo","nombre":"Trigo","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/flower-02.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Sirve para domesticar animales de granja."},
	"zanahoria": {"id":"zanahoria","nombre":"Zanahoria","tipo":ItemType.CONSUMIBLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/carrot.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Comida y domesticaci?n de caballos."},
	"carbon": {"id":"carbon","nombre":"Carb?n","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/stone.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Combustible para antorchas."},
	"arena": {"id":"arena","nombre":"Arena","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/stone.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Arena suelta."},

	# Bloques construibles
	"bloque_tabla": {"id":"bloque_tabla","nombre":"Bloque de tabla","tipo":ItemType.COLOCABLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/12-misc/square.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Bloque de tablas para construir."},
	"bloque_piedra_labrada": {"id":"bloque_piedra_labrada","nombre":"Piedra labrada","tipo":ItemType.COLOCABLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/12-misc/square.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Bloque de piedra labrada para construir."},
	"bloque_madera": {"id":"bloque_madera","nombre":"Bloque de madera","tipo":ItemType.COLOCABLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/12-misc/square.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Bloque de tronco/madera para construir."},
	"bloque_arena": {"id":"bloque_arena","nombre":"Bloque de arena compacta","tipo":ItemType.COLOCABLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/12-misc/square.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Bloque de arena compacta para construir."},

	# Agricultura
	"azada_madera": {"id":"azada_madera","nombre":"Azada de madera","tipo":ItemType.HERRAMIENTA,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/shovel.png","durabilidad":60,"danio":1.0,"velocidad":1.0,"descripcion":"Sirve para labrar tierra y preparar cultivos."},
	"azada_piedra": {"id":"azada_piedra","nombre":"Azada de piedra","tipo":ItemType.HERRAMIENTA,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/shovel.png","durabilidad":120,"danio":1.5,"velocidad":1.0,"descripcion":"Azada mas resistente para labrar tierra."},
	"tierra_furrow": {"id":"tierra_furrow","nombre":"Tierra labrada","tipo":ItemType.COLOCABLE,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/grass.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Tierra preparada para sembrar semillas."},
	"semilla_trigo": {"id":"semilla_trigo","nombre":"Semilla de trigo","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/grain.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Semilla para plantar trigo en tierra labrada."},
	"semilla_zanahoria": {"id":"semilla_zanahoria","nombre":"Semilla de zanahoria","tipo":ItemType.RECURSO,"icono":"res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/carrot.png","durabilidad":0,"danio":0.0,"velocidad":1.0,"descripcion":"Semilla para plantar zanahorias en tierra labrada."},
}

static func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})

static func get_item_name(id: String) -> String:
	if ITEMS.has(id):
		return String(ITEMS[id].get("nombre", id))
	return id

static func get_item_icon(id: String) -> String:
	if ITEMS.has(id):
		return String(ITEMS[id].get("icono", ""))
	return ""

static func is_tool_item(id: String) -> bool:
	return ITEMS.has(id) and int(ITEMS[id].get("tipo", -1)) == ItemType.HERRAMIENTA

static func is_pickaxe(id: String) -> bool:
	return id.begins_with("pico_")

static func is_shovel(id: String) -> bool:
	return id.begins_with("pala_")

static func is_axe(id: String) -> bool:
	return id.begins_with("hacha_")

static func is_hoe(id: String) -> bool:
	return id.begins_with("azada_")

static func is_seed(id: String) -> bool:
	return id.begins_with("semilla_")

static func get_mining_multiplier(id: String) -> float:
	if ITEMS.has(id):
		return float(ITEMS[id].get("velocidad", 1.0))
	return 1.0

static func get_tool_damage(id: String) -> float:
	if ITEMS.has(id):
		return float(ITEMS[id].get("danio", 0.0))
	return 0.0

static func get_durability(id: String) -> int:
	if ITEMS.has(id):
		return int(ITEMS[id].get("durabilidad", 0))
	return 0

# Tamanio maximo de stack: 99 por defecto, o "max_stack" definido en la base de datos.
# Las herramientas con durabilidad no apilan (1) para conservar su durabilidad individual.
static func get_max_stack(id: String) -> int:
	if ITEMS.has(id):
		var def: Dictionary = ITEMS[id]
		if def.has("max_stack"):
			return maxi(1, int(def["max_stack"]))
		if get_durability(id) > 0:
			return 1
	return 99
