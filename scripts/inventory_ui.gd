class_name InventoryUI
extends Control
# UI de inventario estilo Minecraft: 9x3 mochila + 9 hotbar siempre visible.
# Gestiona cursor flotante, clics izq/der/shift/doble clic, arrastrar y soltar,
# y lanzar items al mundo como Pickup.tscn.

const PICKUP_SCENE := "res://scenes/Pickup.tscn"
const ICON_BASE := "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/"
# Carga directa para no depender de la caché global de class_name del editor.
const INV = preload("res://scripts/inventory_system.gd")
const ITEM_SLOT_SCRIPT = preload("res://scripts/item_slot.gd")

var _hotbar_panel: PanelContainer = null
var _panel: PanelContainer = null
var _vbox: VBoxContainer = null
var _grid: GridContainer = null
var _hotbar_slots: Array = []
var _inventory_slots: Array = []
var _cursor_panel: PanelContainer = null
var _cursor_icon: TextureRect = null
var _cursor_count: Label = null

# Pila que sigue al raton: {item_id, cantidad, metadata}.
var cursor_stack: Dictionary = {"item_id": "", "cantidad": 0, "metadata": {}}
var hovered_slot: int = -1

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_cursor_visual()

# Conecta con los contenedores existentes de HUD.tscn.
func setup(hotbar_panel: PanelContainer, hotbar_hbox: HBoxContainer, inventory_panel: PanelContainer, inventory_vbox: VBoxContainer) -> void:
	_hotbar_panel = hotbar_panel
	_panel = inventory_panel
	_vbox = inventory_vbox

	# Construir 9 slots de hotbar.
	for child in hotbar_hbox.get_children():
		child.queue_free()
	_hotbar_slots.clear()
	for i in range(INV.HOTBAR_SIZE):
		var slot := ITEM_SLOT_SCRIPT.new()
		slot.setup(i, self)
		hotbar_hbox.add_child(slot)
		_hotbar_slots.append(slot)

	# Ocultar lista antigua y montar grilla 9x3 en el panel de inventario.
	var scroll := _vbox.get_node_or_null("InventoryScroll")
	if scroll != null:
		scroll.visible = false
	var title := _vbox.get_node_or_null("InventoryTitle")
	if title is Label:
		(title as Label).text = "Inventario (E / B para cerrar)"

	_grid = GridContainer.new()
	_grid.name = "InventoryGrid"
	_grid.columns = 9
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	_vbox.add_child(_grid)

	_inventory_slots.clear()
	for i in range(INV.SLOT_COUNT - INV.HOTBAR_SIZE):
		var slot := ITEM_SLOT_SCRIPT.new()
		slot.setup(INV.HOTBAR_SIZE + i, self)
		_grid.add_child(slot)
		_inventory_slots.append(slot)

	var hint := Label.new()
	hint.text = "Clic izq: tomar/soltar | Clic der: mitad / 1 | Shift+clic: mover | Doble clic: juntar | Clic fuera: tirar | Q: soltar"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(hint)

	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.offset_top = -185
	_panel.offset_bottom = 185
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

func _build_cursor_visual() -> void:
	_cursor_panel = PanelContainer.new()
	_cursor_panel.name = "CursorItem"
	_cursor_panel.custom_minimum_size = Vector2(52, 52)
	_cursor_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor_panel.z_index = 100
	_cursor_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.2, 0.2, 0.55)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1, 0.7)
	_cursor_panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor_panel.add_child(v)
	_cursor_icon = TextureRect.new()
	_cursor_icon.custom_minimum_size = Vector2(30, 30)
	_cursor_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cursor_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cursor_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cursor_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_cursor_icon)
	_cursor_count = Label.new()
	_cursor_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cursor_count.add_theme_font_size_override("font_size", 12)
	_cursor_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_cursor_count)
	add_child(_cursor_panel)

func _process(_delta: float) -> void:
	if _cursor_panel != null and _cursor_panel.visible:
		_cursor_panel.position = get_global_mouse_position() - _cursor_panel.size * 0.5

func _get_player() -> Node:
	return get_tree().get_first_node_in_group("player")

func _get_inventory() -> INV:
	var player := _get_player()
	if player != null and "inv_system" in player:
		return player.inv_system
	return null

func is_open() -> bool:
	return _panel != null and _panel.visible

func toggle() -> bool:
	if _panel == null:
		return false
	var open := not _panel.visible
	_panel.visible = open
	if not open:
		_return_cursor_stack()
	_refresh_cursor_visual()
	refresh()
	return open

func set_hovered_slot(index: int) -> void:
	hovered_slot = index

func clear_hovered_slot(index: int) -> void:
	if hovered_slot == index:
		hovered_slot = -1

func get_hovered_item_id() -> String:
	var inv := _get_inventory()
	if inv == null or hovered_slot < 0:
		return ""
	return String(inv.get_slot(hovered_slot).get("item_id", ""))

# Refresca todos los slots (barato: cada slot compara firma antes de redibujar).
func refresh() -> void:
	var inv := _get_inventory()
	if inv == null:
		return
	var player := _get_player()
	var selected := int(player.get("selected_slot")) if player != null and "selected_slot" in player else 0
	for i in range(_hotbar_slots.size()):
		_hotbar_slots[i].render(inv.get_slot(i), i == selected)
	for i in range(_inventory_slots.size()):
		_inventory_slots[i].render(inv.get_slot(INV.HOTBAR_SIZE + i), false)
	_refresh_cursor_visual()

func refresh_hotbar(selected_index: int) -> void:
	var inv := _get_inventory()
	if inv == null:
		return
	for i in range(_hotbar_slots.size()):
		_hotbar_slots[i].render(inv.get_slot(i), i == selected_index)

func _refresh_cursor_visual() -> void:
	if _cursor_panel == null:
		return
	var id := String(cursor_stack.get("item_id", ""))
	var count := int(cursor_stack.get("cantidad", 0))
	_cursor_panel.visible = id != "" and count > 0 and is_open()
	if not _cursor_panel.visible:
		return
	var path := _icon_path(id)
	if path != "" and ResourceLoader.exists(path):
		_cursor_icon.texture = load(path)
	else:
		_cursor_icon.texture = null
	_cursor_count.text = str(count) if count > 1 else ""

# Captura estado previo para sincronizar solo los slots modificados.
func _begin_change() -> Array:
	var inv := _get_inventory()
	return inv.get_save_data() if inv != null else []

func _end_change(before: Array) -> void:
	var player := _get_player()
	var inv := _get_inventory()
	if player == null or inv == null:
		return
	var after := inv.get_save_data()
	if multiplayer.has_multiplayer_peer() and player.has_method("slot_changed") and player.is_multiplayer_authority():
		for i in range(INV.SLOT_COUNT):
			if i < before.size() and before[i] == after[i]:
				continue
			var s: Dictionary = after[i]
			player.slot_changed.rpc(i, String(s.get("item_id", "")), int(s.get("cantidad", 0)), s.get("metadata", {}))
	if player.has_method("_sync_legacy_inventory"):
		player._sync_legacy_inventory()
	if player.has_method("_update_hud"):
		player._update_hud()
	refresh()

# Clic en un slot (llamado por ItemSlot).
func handle_slot_click(index: int, button: int, shift_pressed: bool, double_click: bool) -> void:
	var inv := _get_inventory()
	if inv == null or index < 0 or index >= INV.SLOT_COUNT:
		return
	var before := _begin_change()

	if shift_pressed:
		# Shift+clic: traslado rapido entre hotbar y mochila.
		if String(cursor_stack.get("item_id", "")) != "":
			var sobrante := inv.add_item(String(cursor_stack["item_id"]), int(cursor_stack["cantidad"]), cursor_stack.get("metadata", {}))
			if sobrante <= 0:
				_clear_cursor()
			else:
				cursor_stack["cantidad"] = sobrante
				_clear_if_empty_cursor()
		else:
			inv.quick_move(index)
		_end_change(before)
		return

	if button == MOUSE_BUTTON_LEFT:
		var dest := inv.get_slot(index)
		var cur_id := String(cursor_stack.get("item_id", ""))
		if cur_id == "":
			if double_click and String(dest.get("item_id", "")) != "":
				_collect_all_of(String(dest["item_id"]), dest.get("metadata", {}))
			else:
				cursor_stack = inv.remove_from_slot(index, int(dest.get("cantidad", 0)))
		else:
			if String(dest.get("item_id", "")) == "":
				inv.set_slot(index, cursor_stack)
				_clear_cursor()
			elif inv.can_merge(dest, cur_id, cursor_stack.get("metadata", {})):
				var space := inv.get_max_stack(cur_id) - int(dest.get("cantidad", 0))
				var move := mini(space, int(cursor_stack.get("cantidad", 0)))
				if move > 0:
					dest["cantidad"] = int(dest["cantidad"]) + move
					inv.set_slot(index, dest)
					cursor_stack["cantidad"] = int(cursor_stack["cantidad"]) - move
					_clear_if_empty_cursor()
			else:
				var tmp := cursor_stack
				cursor_stack = dest
				inv.set_slot(index, tmp)
	elif button == MOUSE_BUTTON_RIGHT:
		var dest := inv.get_slot(index)
		var cur_id := String(cursor_stack.get("item_id", ""))
		if cur_id == "":
			if String(dest.get("item_id", "")) != "":
				var count := int(dest.get("cantidad", 0))
				var take := int(ceil(count / 2.0))
				cursor_stack = inv.remove_from_slot(index, take)
		else:
			if String(dest.get("item_id", "")) == "":
				var one := cursor_stack.duplicate(true)
				one["cantidad"] = 1
				inv.set_slot(index, one)
				cursor_stack["cantidad"] = int(cursor_stack["cantidad"]) - 1
				_clear_if_empty_cursor()
			elif inv.can_merge(dest, cur_id, cursor_stack.get("metadata", {})) and int(dest.get("cantidad", 0)) < inv.get_max_stack(cur_id):
				dest["cantidad"] = int(dest["cantidad"]) + 1
				inv.set_slot(index, dest)
				cursor_stack["cantidad"] = int(cursor_stack["cantidad"]) - 1
				_clear_if_empty_cursor()
	_end_change(before)

# Arrastrar y soltar entre dos slots.
func handle_drop(from_index: int, to_index: int) -> void:
	var inv := _get_inventory()
	if inv == null:
		return
	var before := _begin_change()
	inv.move_stack(from_index, to_index)
	_end_change(before)

# Doble clic: recoge del inventario todos los stacks compatibles hasta llenar un stack.
func _collect_all_of(item_id: String, metadata: Dictionary) -> void:
	var inv := _get_inventory()
	if inv == null:
		return
	var max_stack := inv.get_max_stack(item_id)
	var gathered := 0
	for i in range(INV.SLOT_COUNT):
		if gathered >= max_stack:
			break
		var s := inv.get_slot(i)
		if String(s.get("item_id", "")) != item_id:
			continue
		if metadata.has("durabilidad") and int(s.get("metadata", {}).get("durabilidad", 0)) != int(metadata.get("durabilidad", 0)):
			continue
		var take := mini(int(s.get("cantidad", 0)), max_stack - gathered)
		if take <= 0:
			continue
		var taken := inv.remove_from_slot(i, take)
		if gathered == 0:
			cursor_stack = taken
		else:
			cursor_stack["cantidad"] = int(cursor_stack.get("cantidad", 0)) + int(taken.get("cantidad", 0))
		gathered += take

func _clear_cursor() -> void:
	cursor_stack = {"item_id": "", "cantidad": 0, "metadata": {}}

func _clear_if_empty_cursor() -> void:
	if int(cursor_stack.get("cantidad", 0)) <= 0:
		_clear_cursor()

func _return_cursor_stack() -> void:
	var inv := _get_inventory()
	var id := String(cursor_stack.get("item_id", ""))
	var count := int(cursor_stack.get("cantidad", 0))
	if inv == null or id == "" or count <= 0:
		_clear_cursor()
		return
	var before := _begin_change()
	var meta: Dictionary = (cursor_stack.get("metadata", {}) as Dictionary).duplicate(true)
	var sobrante := inv.add_item(id, count, meta)
	_clear_cursor()
	if sobrante > 0:
		_throw_item({"item_id": id, "cantidad": sobrante, "metadata": meta})
	_end_change(before)

# Clic fuera del panel de inventario/hotbar con item en el cursor: lanzar al suelo.
func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or String(cursor_stack.get("item_id", "")) == "":
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or (mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT):
		return
	var mouse_pos := get_global_mouse_position()
	var over_panel := _panel != null and _panel.get_global_rect().has_point(mouse_pos)
	var over_hotbar := _hotbar_panel != null and _hotbar_panel.get_global_rect().has_point(mouse_pos)
	if not over_panel and not over_hotbar:
		throw_cursor_item()
		get_viewport().set_input_as_handled()

# Lanza el item del cursor como Pickup con velocidad hacia adelante.
func throw_cursor_item() -> bool:
	if String(cursor_stack.get("item_id", "")) == "":
		return false
	var before := _begin_change()
	var thrown := cursor_stack.duplicate(true)
	_clear_cursor()
	_throw_item(thrown)
	_end_change(before)
	return true

func _throw_item(stack: Dictionary) -> void:
	var player := _get_player()
	var pickup_scene: PackedScene = load(PICKUP_SCENE)
	if player == null or pickup_scene == null:
		return
	var forward := -(player as Node3D).global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var pickup := pickup_scene.instantiate()
	(pickup as Node3D).global_position = (player as Node3D).global_position + forward * 1.2 + Vector3(0, 0.7, 0)
	if "item_id" in pickup:
		pickup.set("item_id", String(stack.get("item_id", "")))
	if "amount" in pickup:
		pickup.set("amount", int(stack.get("cantidad", 1)))
	if "metadata" in pickup:
		pickup.set("metadata", (stack.get("metadata", {}) as Dictionary).duplicate(true))
	if "throw_velocity" in pickup:
		pickup.set("throw_velocity", forward * 6.0 + Vector3(0, 3.5, 0))
	get_tree().current_scene.add_child(pickup)
	if player.has_method("_show_message"):
		player._show_message("Soltaste %s x%d" % [ItemDatabase.get_item_name(String(stack.get("item_id", ""))), int(stack.get("cantidad", 1))])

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
