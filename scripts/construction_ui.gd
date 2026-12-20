extends PanelContainer
# UI simple para modo construcci?n r?pida.

@onready var info_label: Label = $VBox/InfoLabel
@onready var shape_label: Label = $VBox/ShapeLabel

func _ready() -> void:
	visible = false

func _process(_delta: float) -> void:
	var sb := get_tree().get_first_node_in_group("structure_builder")
	if sb == null:
		visible = false
		return
	visible = bool(sb.get("active"))
	if not visible:
		return
	if info_label != null and sb.has_method("get_info_text"):
		info_label.text = sb.get_info_text() + "\nClic der: confirmar | G/Esc: cancelar | 1-5 forma | [ ] ancho | - = alto"
	if shape_label != null:
		var player := get_tree().get_first_node_in_group("player")
		var item := ""
		if player != null and "hotbar_slots" in player:
			var idx := int(player.selected_slot)
			if idx >= 0 and idx < player.hotbar_slots.size():
				item = String(player.hotbar_slots[idx])
		var count_text := "?"
		if player != null and player.has_method("get_item_count"):
			count_text = str(player.get_item_count(item))
		shape_label.text = "Bloque: %s (cantidad: %s)" % [ItemDatabase.get_item_name(item), count_text]
