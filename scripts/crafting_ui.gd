extends PanelContainer
# UI de crafteo.
# Muestra recetas, permite craftear y da feedback.

@onready var recipe_list: VBoxContainer = $CraftingVBox/Scroll/RecipeList
@onready var feedback_label: Label = $CraftingVBox/FeedbackLabel
@onready var title_label: Label = $CraftingVBox/TitleLabel

var role_filter: String = ""
var role_title: String = ""

func _ready() -> void:
	visible = false
	if title_label != null:
		title_label.text = "Crafteo (E para cerrar)"
	if feedback_label != null:
		feedback_label.text = "Selecciona una receta para fabricar."

func toggle_panel() -> bool:
	visible = not visible
	if visible:
		role_filter = ""
		role_title = ""
		refresh_recipes()
	return visible

func open_for_role(role: String, npc_name: String = "") -> void:
	role_filter = role
	role_title = npc_name
	visible = true
	refresh_recipes()

func close_panel() -> void:
	visible = false
	role_filter = ""
	role_title = ""

func is_open() -> bool:
	return visible

func refresh_recipes() -> void:
	if recipe_list == null:
		return
	for child in recipe_list.get_children():
		child.queue_free()

	var player := get_tree().get_first_node_in_group("player")
	var near_table := _is_near_crafting_table(player)

	if title_label != null:
		if role_filter != "":
			title_label.text = "Crafteo - %s (E para cerrar)" % role_title
		else:
			title_label.text = "Crafteo (E para cerrar)"

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if role_filter != "":
		hint.text = "Este NPC solo puede craftear su especialidad."
	else:
		if near_table:
			hint.text = "Mesa de crafteo cercana: sí (recetas avanzadas disponibles)."
		else:
			hint.text = "Mesa de crafteo cercana: no. Las recetas avanzadas la requieren."
	recipe_list.add_child(hint)

	var recipes := CraftingSystem.get_recipes_for_role(role_filter)
	for recipe in recipes:
		var row := PanelContainer.new()
		var vbox := VBoxContainer.new()
		row.add_child(vbox)

		var name := String(recipe.get("nombre", recipe.get("id", "?")))
		var result := String(recipe.get("result", ""))
		var amount := int(recipe.get("amount", 1))
		var station := String(recipe.get("station", "mano"))
		var can := CraftingSystem.can_craft(player, recipe, near_table)
		var needs_table := station == "mesa" and not near_table

		var name_label := Label.new()
		name_label.text = "%s x%d%s" % [name, amount, " [Mesa]" if station == "mesa" else " [Mano]"]
		if can and not needs_table:
			name_label.modulate = Color(0.7, 1.0, 0.7)
		else:
			name_label.modulate = Color(1.0, 0.8, 0.7)
		vbox.add_child(name_label)

		var ing_label := Label.new()
		ing_label.text = "Ingredientes: " + CraftingSystem.ingredients_text(player, recipe)
		ing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(ing_label)

		var desc := String(ItemDatabase.get_item(result).get("descripcion", ""))
		if desc != "":
			var desc_label := Label.new()
			desc_label.text = desc
			desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_label.modulate = Color(0.9, 0.9, 0.9, 0.9)
			vbox.add_child(desc_label)

		var btn := Button.new()
		btn.text = "Craftear"
		btn.disabled = not can
		if needs_table and can:
			btn.text = "Craftear (sin mesa)"
		elif needs_table and not can:
			btn.text = "Faltan materiales (requiere mesa)"
		btn.pressed.connect(func() -> void:
			_on_craft_pressed(recipe)
		)
		vbox.add_child(btn)

		recipe_list.add_child(row)

func _on_craft_pressed(recipe: Dictionary) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var near_table := _is_near_crafting_table(player)
	var result: Dictionary = CraftingSystem.craft(player, recipe, near_table)
	var msg := String(result.get("msg", ""))
	if feedback_label != null:
		feedback_label.text = msg
		feedback_label.modulate = Color(0.7, 1.0, 0.7) if bool(result.get("ok", false)) else Color(1.0, 0.6, 0.6)

	# Feedback en HUD.
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message(msg)

	# Si es herramienta, enviarla/seleccionarla en hotbar.
	if bool(result.get("ok", false)) and player != null:
		var result_id := String(result.get("result", ""))
		if ItemDatabase.is_tool_item(result_id) or result_id == "antorcha" or result_id == "cana_pescar":
			_equip_to_hotbar(player, result_id)

	refresh_recipes()

# Selecciona el item en hotbar (o lo deja asignado).
func _equip_to_hotbar(player: Node, item_id: String) -> void:
	if not ("hotbar_slots" in player):
		return
	for i in range(player.hotbar_slots.size()):
		if String(player.hotbar_slots[i]) == item_id:
			player.selected_slot = i
			if player.has_method("_update_hud"):
				player._update_hud()
			return

# Comprueba si hay una mesa de crafteo cerca (futuro: nodo mesa_crafteo).
func _is_near_crafting_table(player: Node) -> bool:
	if player == null:
		return false
	var tables := get_tree().get_nodes_in_group("crafting_table")
	for t in tables:
		if t is Node3D and player is Node3D and t.global_position.distance_to(player.global_position) < 3.5:
			return true
	# Prototipo: permitir recetas "mesa" si el jugador ya tiene una mesa en inventario? No.
	return false
