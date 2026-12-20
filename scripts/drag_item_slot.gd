extends PanelContainer
# Slot/row draggable para mover items entre HUD (hotbar) e inventario.

@export var source_type: String = "" # "hotbar" o "inventory"
@export var item_id: String = ""
@export var slot_index: int = -1

func _get_drag_data(_at_position: Vector2) -> Variant:
	if item_id == "":
		return null
	var preview := Label.new()
	preview.text = item_id
	preview.modulate = Color(1, 1, 1, 0.9)
	set_drag_preview(preview)
	return {
		"type": "item_move",
		"source_type": source_type,
		"item_id": item_id,
		"slot_index": slot_index,
	}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return typeof(data) == TYPE_DICTIONARY and String(data.get("type", "")) == "item_move"

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var src := String(data.get("source_type", ""))
	var dragged_item := String(data.get("item_id", ""))
	var src_slot := int(data.get("slot_index", -1))
	if dragged_item == "":
		return

	# Soltar sobre slot de hotbar.
	if source_type == "hotbar":
		if src == "inventory":
			# Inventario -> hotbar (slot destino = este).
			if player.has_method("equip_item_to_hotbar_slot"):
				player.equip_item_to_hotbar_slot(dragged_item, slot_index)
		elif src == "hotbar":
			# Mover/swap dentro del hotbar.
			if player.has_method("move_hotbar_slot"):
				player.move_hotbar_slot(src_slot, slot_index)
	elif source_type == "inventory":
		if src == "hotbar":
			# Hotbar -> inventario (quitar del HUD).
			if player.has_method("unequip_hotbar_slot"):
				player.unequip_hotbar_slot(src_slot)
		elif src == "inventory":
			# Dentro inventario no hace falta reorder.
			pass

	# Refrescar UI.
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("_refresh_inventory_from_player"):
		hud._refresh_inventory_from_player()
	if player.has_method("_update_hud"):
		player._update_hud()
