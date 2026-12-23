class_name ItemSlot
extends DragItemSlot
# Slot visual estilo Minecraft: icono TextureRect, cantidad, barra de durabilidad,
# resaltado al pasar el raton y gestion de clics izq/der/shift/doble clic.

const ICON_BASE := "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/"

var _icon: TextureRect = null
var _count_label: Label = null
var _name_label: Label = null
var _durability_bar: ProgressBar = null
var _style: StyleBoxFlat = null
var _last_sig: String = ""
var _hovered: bool = false
var _selected: bool = false

func setup(index: int, ui: Control) -> void:
	super.setup(index, ui)
	custom_minimum_size = Vector2(64, 64) if index < InventorySystem.HOTBAR_SIZE else Vector2(56, 56)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.14, 0.14, 0.14, 0.88)
	_style.border_width_left = 2
	_style.border_width_top = 2
	_style.border_width_right = 2
	_style.border_width_bottom = 2
	_style.border_color = Color(0.45, 0.45, 0.45, 1.0)
	_style.corner_radius_top_left = 3
	_style.corner_radius_top_right = 3
	_style.corner_radius_bottom_left = 3
	_style.corner_radius_bottom_right = 3
	add_theme_stylebox_override("panel", _style)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 3)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_right", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(30, 30)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_icon)

	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 9)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_name_label)

	_count_label = Label.new()
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.add_theme_font_size_override("font_size", 12)
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_count_label)

	_durability_bar = ProgressBar.new()
	_durability_bar.custom_minimum_size = Vector2(44, 5)
	_durability_bar.max_value = 100.0
	_durability_bar.value = 100.0
	_durability_bar.show_percentage = false
	_durability_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_durability_bar)

	mouse_entered.connect(func() -> void:
		_hovered = true
		if ui_ref != null and ui_ref.has_method("set_hovered_slot"):
			ui_ref.set_hovered_slot(slot_index)
		_refresh_style()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		if ui_ref != null and ui_ref.has_method("clear_hovered_slot") and int(ui_ref.get("hovered_slot")) == slot_index:
			ui_ref.clear_hovered_slot(slot_index)
		_refresh_style()
	)

# Dibuja el slot segun los datos {item_id, cantidad, metadata}.
func render(data: Dictionary, is_selected: bool = false) -> void:
	var id := String(data.get("item_id", ""))
	var count := int(data.get("cantidad", 0))
	var meta: Dictionary = data.get("metadata", {})
	var dur := int(meta.get("durabilidad", 0))
	var max_dur := int(meta.get("max_durabilidad", 0))
	var sig := "%s|%d|%d|%d|%d" % [id, count, dur, max_dur, 1 if is_selected else 0]
	if sig == _last_sig:
		return
	_last_sig = sig
	item_id = id
	_selected = is_selected
	source_type = "hotbar" if slot_index < InventorySystem.HOTBAR_SIZE else "inventory"

	var has_item := id != "" and count > 0
	if has_item:
		var path := _icon_path(id)
		if path != "" and ResourceLoader.exists(path):
			_icon.texture = load(path)
			_icon.visible = true
		else:
			_icon.texture = null
			_icon.visible = false
		_name_label.text = _short_name(id) if _icon.texture == null else ""
		_name_label.visible = _icon.texture == null
		# Cantidad oculta cuando hay 1 (o vacio).
		_count_label.text = str(count)
		_count_label.visible = count > 1
		var tip := "%s x%d" % [ItemDatabase.get_item_name(id), count]
		if max_dur > 0:
			_durability_bar.visible = true
			_durability_bar.max_value = float(max_dur)
			_durability_bar.value = float(dur)
			var ratio := float(dur) / float(max_dur)
			_durability_bar.modulate = Color(0.2 + 0.8 * (1.0 - ratio), 0.2 + 0.8 * ratio, 0.2, 1.0)
			tip += " | Durabilidad: %d/%d" % [dur, max_dur]
		else:
			_durability_bar.visible = false
		var desc := String(ItemDatabase.get_item(id).get("descripcion", ""))
		if desc != "":
			tip += "\n" + desc
		tooltip_text = tip
	else:
		_icon.texture = null
		_icon.visible = false
		_name_label.text = ""
		_name_label.visible = false
		_count_label.text = ""
		_count_label.visible = false
		_durability_bar.visible = false
		tooltip_text = "Slot %d" % (slot_index + 1)
	_refresh_style()

func _refresh_style() -> void:
	if _style == null:
		return
	if _hovered:
		_style.bg_color = Color(0.26, 0.26, 0.30, 0.95)
		_style.border_color = Color(1.0, 1.0, 1.0, 1.0)
	elif _selected:
		_style.bg_color = Color(0.18, 0.18, 0.18, 0.9)
		_style.border_color = Color(1.0, 0.9, 0.2, 1.0)
	else:
		_style.bg_color = Color(0.14, 0.14, 0.14, 0.88)
		_style.border_color = Color(0.45, 0.45, 0.45, 1.0)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	accept_event()
	if ui_ref != null and ui_ref.has_method("handle_slot_click"):
		ui_ref.handle_slot_click(slot_index, mb.button_index, mb.shift_pressed, mb.double_click)

func _short_name(id: String) -> String:
	var n := ItemDatabase.get_item_name(id)
	if n.length() > 9:
		return n.substr(0, 9)
	return n

func _icon_path(id: String) -> String:
	var db_icon := ItemDatabase.get_item_icon(id)
	if db_icon != "":
		return db_icon
	match id:
		"carne_cocida": return ICON_BASE + "5-food/meat-cooked.png"
		"carne_cruda": return ICON_BASE + "5-food/meat.png"
		"bayas": return ICON_BASE + "5-food/apple.png"
		"hongos": return ICON_BASE + "4-nature/grass.png"
		"antorcha": return ICON_BASE + "6-buildings/torch.png"
		"cana_pescar": return ICON_BASE + "2-items/fishing-rod.png"
		"hueso": return ICON_BASE + "1-game/skull.png"
		"trigo": return ICON_BASE + "4-nature/flower-02.png"
		"zanahoria": return ICON_BASE + "5-food/carrot.png"
		"cuerda": return ICON_BASE + "2-items/fishhook.png"
		"madera": return ICON_BASE + "4-nature/wood.png"
		"piedra": return ICON_BASE + "4-nature/rock.png"
		"hierro": return ICON_BASE + "2-items/mineral.png"
		"pico_madera", "pico_piedra", "pico_hierro": return ICON_BASE + "8-tools/pickaxe.png"
		"hacha_madera", "hacha_piedra": return ICON_BASE + "8-tools/axe.png"
		"tablas", "palo": return ICON_BASE + "4-nature/wood.png"
		_:
			if id.begins_with("pez"):
				return ICON_BASE + "5-food/fish.png"
			return ""
