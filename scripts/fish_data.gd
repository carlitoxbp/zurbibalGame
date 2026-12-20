class_name FishData
extends RefCounted
# Datos de peces por bioma y rareza.
# Rarezas: común (60%), raro (30%), legendario (10%).

# Definición de peces por bioma.
# Cada pez tiene: id, nombre, rareza, valor_comida, material_crafteo.
const FISH_BY_BIOME: Dictionary = {
	"pradera": [
		{"id": "carpa", "name": "Carpa", "rarity": "comun", "food": 12.0, "material": ""},
		{"id": "trucha", "name": "Trucha", "rarity": "raro", "food": 20.0, "material": "fibra"},
		{"id": "pez_dorado", "name": "Pez Dorado", "rarity": "legendario", "food": 35.0, "material": "oro"},
	],
	"bosque": [
		{"id": "perca", "name": "Perca", "rarity": "comun", "food": 12.0, "material": ""},
		{"id": "lucio", "name": "Lucio", "rarity": "raro", "food": 22.0, "material": "palo"},
		{"id": "pez_lunar", "name": "Pez Lunar", "rarity": "legendario", "food": 35.0, "material": "diamante"},
	],
	"playa": [
		{"id": "sardina", "name": "Sardina", "rarity": "comun", "food": 10.0, "material": ""},
		{"id": "caballa", "name": "Caballa", "rarity": "raro", "food": 20.0, "material": "fibra"},
		{"id": "pez_abisal", "name": "Pez Abisal", "rarity": "legendario", "food": 40.0, "material": "hierro"},
	],
	"montana": [
		{"id": "trucha_fria", "name": "Trucha Fría", "rarity": "comun", "food": 14.0, "material": ""},
		{"id": "salmon", "name": "Salmón", "rarity": "raro", "food": 24.0, "material": "palo"},
		{"id": "esturion", "name": "Esturión", "rarity": "legendario", "food": 45.0, "material": "oro"},
	],
}

# Devuelve el nombre del bioma como string.
static func biome_name(biome_id: int) -> String:
	match biome_id:
		WorldGenerator.Biome.PRADERA:
			return "pradera"
		WorldGenerator.Biome.BOSQUE:
			return "bosque"
		WorldGenerator.Biome.PLAYA:
			return "playa"
		WorldGenerator.Biome.MONTANA:
			return "montana"
		_:
			return "pradera"

# Elige una rareza según probabilidades (60/30/10).
static func roll_rarity() -> String:
	var roll: float = randf()
	if roll < 0.60:
		return "comun"
	elif roll < 0.90:
		return "raro"
	return "legendario"

# Devuelve un pez aleatorio para un bioma.
static func get_random_fish(biome_id: int) -> Dictionary:
	var bname := biome_name(biome_id)
	var list: Array = FISH_BY_BIOME.get(bname, FISH_BY_BIOME["pradera"])
	var rarity := roll_rarity()

	# Buscamos un pez de la rareza elegida.
	var candidates: Array = []
	for fish in list:
		if String(fish.get("rarity", "")) == rarity:
			candidates.append(fish)

	# Fallback por si acaso.
	if candidates.is_empty():
		candidates = list

	var chosen: Dictionary = candidates[randi() % candidates.size()]
	# Copiamos para no mutar la constante.
	return {
		"id": chosen.get("id", "pez"),
		"name": chosen.get("name", "Pez"),
		"rarity": chosen.get("rarity", "comun"),
		"food": float(chosen.get("food", 10.0)),
		"material": String(chosen.get("material", "")),
		"biome": bname,
	}
