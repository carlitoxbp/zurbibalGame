class_name CraftingSystem
extends RefCounted
# Sistema de crafteo.
# Define recetas y valida/ejecuta crafteos contra el inventario del jugador.

# Receta:
# - result: id del item resultante
# - amount: cantidad resultante
# - ingredients: Dictionary[item_id] = cantidad requerida
# - station: "mano" o "mesa" (mesa = requiere mesa de crafteo cercana)
const RECIPES := [
	{
		"id": "tablas",
		"nombre": "Tablas",
		"result": "tablas",
		"amount": 4,
		"ingredients": {"madera": 1},
		"station": "mano"
	},
	{
		"id": "palo",
		"nombre": "Palo",
		"result": "palo",
		"amount": 4,
		"ingredients": {"tablas": 2},
		"station": "mano"
	},
	{
		"id": "cuerda",
		"nombre": "Cuerda",
		"result": "cuerda",
		"amount": 1,
		"ingredients": {"fibra": 2},
		"station": "mano"
	},
	{
		"id": "antorcha",
		"nombre": "Antorcha",
		"result": "antorcha",
		"amount": 4,
		"ingredients": {"palo": 1, "carbon": 1},
		"station": "mano",
		"fallback_ingredients": {"palo": 1, "fibra": 1}
	},
	{
		"id": "pico_madera",
		"nombre": "Pico de madera",
		"result": "pico_madera",
		"amount": 1,
		"ingredients": {"madera": 3, "palo": 2}
	},
	{
		"id": "pala_madera",
		"nombre": "Pala de madera",
		"result": "pala_madera",
		"amount": 1,
		"ingredients": {"madera": 2, "palo": 2}
	},
	{
		"id": "pala_piedra",
		"nombre": "Pala de piedra",
		"result": "pala_piedra",
		"amount": 1,
		"ingredients": {"piedra": 3, "palo": 2}
	},
	{
		"id": "pala_hierro",
		"nombre": "Pala de hierro",
		"result": "pala_hierro",
		"amount": 1,
		"ingredients": {"lingote_hierro": 3, "palo": 2}
	},
	{
		"id": "pico_piedra",
		"nombre": "Pico de piedra",
		"result": "pico_piedra",
		"amount": 1,
		"ingredients": {"piedra": 3, "palo": 2},
		"station": "mesa"
	},
	{
		"id": "pico_hierro",
		"nombre": "Pico de hierro",
		"result": "pico_hierro",
		"amount": 1,
		"ingredients": {"hierro": 3, "palo": 2},
		"station": "mesa"
	},
	{
		"id": "hacha_madera",
		"nombre": "Hacha de madera",
		"result": "hacha_madera",
		"amount": 1,
		"ingredients": {"tablas": 3, "palo": 2},
		"station": "mesa"
	},
	{
		"id": "hacha_piedra",
		"nombre": "Hacha de piedra",
		"result": "hacha_piedra",
		"amount": 1,
		"ingredients": {"piedra": 3, "palo": 2},
		"station": "mesa"
	},
	{
			"id": "cana_pescar",
		"nombre": "Caña de pescar",
		"result": "cana_pescar",
		"amount": 1,
		"ingredients": {"palo": 2, "cuerda": 2},
		"station": "mesa"
	},
	{
		"id": "bote",
		"nombre": "Bote",
		"result": "bote",
		"amount": 1,
		"ingredients": {"tablas": 8, "palo": 2},
		"station": "mano"
	},
	{
		"id": "cebo",
		"nombre": "Cebo",
		"result": "cebo",
		"amount": 2,
		"ingredients": {"carne_cruda": 1, "cuerda": 1},
		"station": "mano"
	},
	# Armas
	{
		"id": "espada",
		"nombre": "Espada",
		"result": "espada",
		"amount": 1,
		"ingredients": {"hierro": 2, "palo": 1},
		"station": "mesa"
	},
	{
		"id": "espada_grande",
		"nombre": "Espada grande",
		"result": "espada_grande",
		"amount": 1,
		"ingredients": {"hierro": 4, "palo": 1},
		"station": "mesa"
	},
	{
		"id": "daga",
		"nombre": "Daga",
		"result": "daga",
		"amount": 1,
		"ingredients": {"hierro": 1, "palo": 1},
		"station": "mesa"
	},
	{
		"id": "lanza",
		"nombre": "Lanza",
		"result": "lanza",
		"amount": 1,
		"ingredients": {"hierro": 1, "palo": 3},
		"station": "mesa"
	},
	{
		"id": "arco",
		"nombre": "Arco",
		"result": "arco",
		"amount": 1,
		"ingredients": {"palo": 3, "cuerda": 2},
		"station": "mano"
	},
	{
		"id": "flecha",
		"nombre": "Flecha",
		"result": "flecha",
		"amount": 4,
		"ingredients": {"palo": 1, "piedra": 1},
		"station": "mano"
	},

	{
		"id": "bloque_tabla",
		"nombre": "Bloque de tabla",
		"result": "bloque_tabla",
		"amount": 4,
		"ingredients": {"tablas": 4},
		"station": "mano"
	},
	{
		"id": "bloque_piedra_labrada",
		"nombre": "Piedra labrada",
		"result": "bloque_piedra_labrada",
		"amount": 4,
		"ingredients": {"piedra": 4},
		"station": "mano"
	},
	{
		"id": "bloque_madera",
		"nombre": "Bloque de madera",
		"result": "bloque_madera",
		"amount": 1,
		"ingredients": {"madera": 1},
		"station": "mano"
	},
	{
		"id": "bloque_arena",
		"nombre": "Bloque de arena compacta",
		"result": "bloque_arena",
		"amount": 1,
		"ingredients": {"arena": 4},
		"station": "mano"
	},
	# Agricultura
	{
		"id": "azada_madera",
		"nombre": "Azada de madera",
		"result": "azada_madera",
		"amount": 1,
		"ingredients": {"madera": 2, "palo": 2},
		"station": "mano"
	},
	{
		"id": "azada_piedra",
		"nombre": "Azada de piedra",
		"result": "azada_piedra",
		"amount": 1,
		"ingredients": {"piedra": 2, "palo": 2},
		"station": "mesa"
	},
	{
		"id": "semilla_trigo",
		"nombre": "Semilla de trigo",
		"result": "semilla_trigo",
		"amount": 2,
		"ingredients": {"fibra": 1, "madera": 1},
		"station": "mano"
	},
	{
		"id": "semilla_zanahoria",
		"nombre": "Semilla de zanahoria",
		"result": "semilla_zanahoria",
		"amount": 2,
		"ingredients": {"fibra": 1, "bayas": 1},
		"station": "mano"
	},
]

static func get_recipes() -> Array:
	return RECIPES

# Recetas por rol de NPC.
static func get_recipes_for_role(role: String) -> Array:
	if role == "" or role == "all":
		return RECIPES
	var out: Array = []
	for r in RECIPES:
		var rid := String(r.get("id", ""))
		if role == "herrero":
			if rid in ["pico_piedra", "pico_hierro", "pala_piedra", "pala_hierro", "espada", "espada_grande", "daga", "lanza", "hacha_piedra"]:
				out.append(r)
		elif role == "carpintero":
			if rid in ["tablas", "palo", "pico_madera", "pala_madera", "hacha_madera", "bloque_tabla", "bloque_madera", "bote", "arco", "flecha"]:
				out.append(r)
		elif role == "granjero":
			if rid in ["cuerda", "cana_pescar", "cebo", "antorcha", "bloque_piedra_labrada", "bloque_arena", "azada_madera", "azada_piedra", "semilla_trigo", "semilla_zanahoria"]:
				out.append(r)
		else:
			out.append(r)
	return out


static func get_recipe(recipe_id: String) -> Dictionary:
	for r in RECIPES:
		if String(r.get("id", "")) == recipe_id:
			return r
	return {}


static func can_craft(player: Node, recipe: Dictionary, near_table: bool) -> bool:
	if player == null:
		return false
	var ingredients: Dictionary = _resolve_ingredients(player, recipe)
	if ingredients.is_empty():
		return false
	for item_id in ingredients.keys():
		var need := int(ingredients[item_id])
		if not player.has_method("get_item_count") or player.get_item_count(String(item_id)) < need:
			return false
	return true


static func _resolve_ingredients(player: Node, recipe: Dictionary) -> Dictionary:
	var ingredients: Dictionary = recipe.get("ingredients", {})
	if String(recipe.get("id", "")) == "antorcha":
		var has_coal: bool = player != null and player.has_method("get_item_count") and int(player.get_item_count("carbon")) >= 1
		if not has_coal and recipe.has("fallback_ingredients"):
			return recipe.get("fallback_ingredients", ingredients)
	return ingredients


static func ingredients_text(player: Node, recipe: Dictionary) -> String:
	var ingredients: Dictionary = _resolve_ingredients(player, recipe)
	var parts: Array[String] = []
	for item_id in ingredients.keys():
		var need := int(ingredients[item_id])
		var have := 0
		if player != null and player.has_method("get_item_count"):
			have = player.get_item_count(String(item_id))
		parts.append("%s %d/%d" % [ItemDatabase.get_item_name(String(item_id)), have, need])
	return ", ".join(parts)


static func craft(player: Node, recipe: Dictionary, near_table: bool) -> Dictionary:
	if player == null:
		return {"ok": false, "msg": "Jugador no v?lido."}
	var station := String(recipe.get("station", "mano"))

	var ingredients: Dictionary = _resolve_ingredients(player, recipe)
	for item_id in ingredients.keys():
		var need := int(ingredients[item_id])
		if player.get_item_count(String(item_id)) < need:
			return {"ok": false, "msg": "Faltan materiales: %s" % ingredients_text(player, recipe)}

	for item_id in ingredients.keys():
		var need := int(ingredients[item_id])
		player.add_item(String(item_id), -need)

	var result_id := String(recipe.get("result", ""))
	var amount := int(recipe.get("amount", 1))
	player.add_item(result_id, amount)

	var msg := "Crafteaste %s x%d" % [ItemDatabase.get_item_name(result_id), amount]
	if station == "mesa" and not near_table:
		msg += " (sin mesa de crafteo, crafteo b?sico)."
	return {"ok": true, "msg": msg, "result": result_id, "amount": amount}
