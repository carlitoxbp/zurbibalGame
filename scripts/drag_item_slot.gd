class_name DragItemSlot
extends PanelContainer
# Slot arrastrable/soltable del inventario estilo Minecraft (0-8 hotbar, 9-35 mochila).
# La logica de clic/dibujo vive en item_slot.gd (extiende este script).
# Carga directa para no depender de la caché global de class_name del editor.
const INV = preload("res://scripts/inventory_system.gd")

@export var slot_index: int = -1
# Compatibilidad con codigo antiguo que asignaba estas propiedades.
@export var source_type: String = ""
@export var item_id: String = ""

var ui_ref: Control = null

func setup(index: int, ui: Control) -> void:
	slot_index = index
	ui_ref = ui
	source_type = "hotbar" if index < INV.HOTBAR_SIZE else "inventory"

func _get_inventory() -> INV:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and "inv_system" in player:
		return player.inv_system
	return null

func _get_drag_data(_at_position: Vector2) -> Variant:
	var inv := _get_inventory()
	if inv == null or slot_index < 0 or slot_index >= INV.SLOT_COUNT:
		return null
	var s := inv.get_slot(slot_index)
	var id := String(s.get("item_id", ""))
	if id == "":
		return null
	var preview := PanelContainer.new()
	preview.custom_minimum_size = Vector2(56, 32)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.25, 0.3, 0.9)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.9, 0.3, 1.0)
	preview.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = "%s x%d" % [ItemDatabase.get_item_name(id), int(s.get("cantidad", 1))]
	lbl.add_theme_font_size_override("font_size", 10)
	preview.add_child(lbl)
	set_drag_preview(preview)
	return {
		"type": "item_slot",
		"slot_index": slot_index,
		"item_id": id,
		"cantidad": int(s.get("cantidad", 0)),
		"metadata": (s.get("metadata", {}) as Dictionary).duplicate(true),
	}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return typeof(data) == TYPE_DICTIONARY \
		and String(data.get("type", "")) == "item_slot" \
		and slot_index >= 0 and slot_index < INV.SLOT_COUNT \
		and int(data.get("slot_index", -1)) != slot_index

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var from_idx := int(data.get("slot_index", -1))
	if from_idx < 0 or from_idx == slot_index:
		return
	if ui_ref != null and ui_ref.has_method("handle_drop"):
		ui_ref.handle_drop(from_idx, slot_index)
	else:
		var inv := _get_inventory()
		if inv != null:
			inv.move_stack(from_idx, slot_index)
			var hud := get_tree().get_first_node_in_group("hud")
			if hud != null and hud.has_method("_refresh_inventory_from_player"):
				hud._refresh_inventory_from_player()
