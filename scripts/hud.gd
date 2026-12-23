extends CanvasLayer
# HUD del jugador: barras de vida, hambre, stamina, pesca y mascotas.

@onready var health_bar: ProgressBar = $MarginContainer/VBoxContainer/HealthBar
@onready var hunger_bar: ProgressBar = $MarginContainer/VBoxContainer/HungerBar
@onready var stamina_bar: ProgressBar = $MarginContainer/VBoxContainer/StaminaBar
@onready var info_label: Label = $MarginContainer/VBoxContainer/InfoLabel
@onready var message_label: Label = $MessageLabel

# Mira/crosshair.
@onready var crosshair: Label = $Crosshair

# Nodos del minijuego de pesca.
@onready var fishing_panel: Control = $FishingPanel
@onready var fishing_bar_bg: ColorRect = $FishingPanel/BarBG
@onready var fishing_zone: ColorRect = $FishingPanel/BarBG/TargetZone
@onready var fishing_cursor: ColorRect = $FishingPanel/BarBG/Cursor
@onready var fishing_label: Label = $FishingPanel/FishingLabel

# Nodos de domesticación.
@onready var taming_label: Label = $MarginContainer/VBoxContainer/TamingLabel
@onready var taming_bar: ProgressBar = $MarginContainer/VBoxContainer/TamingBar

# Nodos de mascotas.
@onready var pets_list: VBoxContainer = $PetsPanel/PetsVBox/PetsList

# Hotbar inferior.
@onready var hotbar_hbox: HBoxContainer = $HotbarPanel/HotbarHBox
var _hotbar_signature: String = ""

# Red / multiplayer HUD.
var _net_label: Label = null
var _net_timer: float = 0.0
var _clock_label: Label = null
var _clock_timer: float = 0.0
var _help_panel: PanelContainer = null
var _pause_options_button: Button = null
var _pause_options_panel: PanelContainer = null
var _pause_tree_option: OptionButton = null
var _pause_mob_option: OptionButton = null
var _pause_res_option: OptionButton = null
var _pause_fullscreen_check: CheckBox = null
var _pause_chunk_option: OptionButton = null

# Consola/chat de comandos.
var _console_panel: PanelContainer = null
var _console_output: RichTextLabel = null
var _console_input: LineEdit = null
var _console_open: bool = false
var _hovered_inventory_item: String = "" 

# Inventario.
@onready var inventory_panel: PanelContainer = $InventoryPanel
@onready var inventory_list: VBoxContainer = $InventoryPanel/InventoryVBox/InventoryScroll/InventoryList


func _update_clock_label() -> void:
	if _clock_label == null:
		return
	var time_text := "Hora: --:--"
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn != null and dn.has_method("get_time_text"):
		time_text = "Hora: %s" % str(dn.get_time_text())

	var biome_text := ""
	var player := get_tree().get_first_node_in_group("player")
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if player != null and player is Node3D and cm != null and cm.has_method("get_generator"):
		var gen = cm.get_generator()
		if gen != null and gen.has_method("get_biome"):
			var p3 := (player as Node3D).global_position
			var biome = gen.get_biome(int(floor(p3.x)), int(floor(p3.z)))
			biome_text = " | Terreno: %s" % _biome_name(biome)
	_clock_label.text = time_text + biome_text

func _biome_name(biome) -> String:
	# WorldGenerator.Biome enum: PRADERA, BOSQUE, PLAYA, MONTAÑA, OCEANO
	match int(biome):
		0:
			return "Pradera"
		1:
			return "Bosque"
		2:
			return "Playa"
		3:
			return "Montaña"
		4:
			return "Océano"
		_:
			return "Desconocido"
func _update_net_label() -> void:
	if _net_label == null:
		return
	var net := get_node_or_null("/root/NetworkManager")
	if net == null or not net.is_online:
		_net_label.text = "Conexión: Solo"
		return
	var mode := "Host" if net.is_host else "Cliente"
	var conn := "Conectado"
	if multiplayer.multiplayer_peer == null:
		conn = "Desconectado"
	var ping_text := "-"
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		var ppeer: Variant = multiplayer.multiplayer_peer.get_peer(1)
		if ppeer != null and ppeer is ENetPacketPeer:
			ping_text = str(int((ppeer as ENetPacketPeer).get_statistic(ENetPacketPeer.PEER_LAST_ROUND_TRIP_TIME))) + " ms"
	var lines := ["Conexión: %s (%s)" % [conn, mode], "Ping: %s" % ping_text, "Código: %s" % str(net.room_code), "Jugadores:"]
	for id in net.players.keys():
		var pd = net.players[id]
		var pname = str(pd.get("name", "Jugador"))
		var me = " (tú)" if int(id) == multiplayer.get_unique_id() else ""
		lines.append("- %s%s" % [pname, me])
	_net_label.text = "\n".join(lines)

# Pausa.
@onready var pause_panel: PanelContainer = $PausePanel
@onready var pause_resume_button: Button = $PausePanel/PauseVBox/ResumeButton
@onready var pause_menu_button: Button = $PausePanel/PauseVBox/MenuButton
@onready var pause_quit_button: Button = $PausePanel/PauseVBox/QuitButton



func _setup_help_dialog() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.visible = false
	_help_panel.anchor_left = 0.5
	_help_panel.anchor_top = 0.5
	_help_panel.anchor_right = 0.5
	_help_panel.anchor_bottom = 0.5
	_help_panel.offset_left = -320
	_help_panel.offset_top = -220
	_help_panel.offset_right = 320
	_help_panel.offset_bottom = 220
	add_child(_help_panel)

	var v := VBoxContainer.new()
	v.name = "VBox"
	_help_panel.add_child(v)

	var title := Label.new()
	title.text = "Controles y comandos"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var body := RichTextLabel.new()
	body.bbcode_enabled = false
	body.fit_content = true
	body.custom_minimum_size = Vector2(600, 360)
	body.text = """Controles:
- WASD: mover
- Mouse: mirar
- Espacio: saltar
- Shift: correr
- Clic izq: atacar / minar
- Clic der: usar / colocar / comer
- E: comer / craftear item seleccionado / montar bote
- B: inventario
- Q: soltar item seleccionado
- F: linterna
- F5: camara 1ra/3ra
- F4: debug chunks/colisiones
- F10: debug aldeas
- T: mascota seguir/quedarse
- Y: liberar mascota
- Esc: pausa/cerrar menus

Chat / comandos (Enter para abrir):
- /help
- /time
- /time set day|night
- /spawn zombie|skeleton|slime
- /give <item> [cantidad] [jugador]
"""
	v.add_child(body)

	var btn := Button.new()
	btn.text = "Cerrar"
	btn.pressed.connect(func():
		if _help_panel != null:
			_help_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	v.add_child(btn)

func show_help_dialog() -> void:
	if _help_panel == null:
		return
	_help_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_help_dialog() -> void:
	if _help_panel == null:
		return
	_help_panel.visible = false

func toggle_help_dialog() -> void:
	if _help_panel == null:
		return
	_help_panel.visible = not _help_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _help_panel.visible else Input.MOUSE_MODE_CAPTURED
func _setup_console() -> void:
	_console_panel = PanelContainer.new()
	_console_panel.name = "ConsolePanel"
	_console_panel.anchor_left = 0.0
	_console_panel.anchor_top = 1.0
	_console_panel.anchor_right = 0.0
	_console_panel.anchor_bottom = 1.0
	_console_panel.offset_left = 16
	_console_panel.offset_top = -220
	_console_panel.offset_right = 520
	_console_panel.offset_bottom = -20
	_console_panel.visible = false
	add_child(_console_panel)

	var vbox := VBoxContainer.new()
	_console_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Chat / Comandos (Enter enviar, Esc cerrar)"
	vbox.add_child(title)

	_console_output = RichTextLabel.new()
	_console_output.custom_minimum_size = Vector2(480, 120)
	_console_output.scroll_following = true
	_console_output.bbcode_enabled = false
	vbox.add_child(_console_output)

	_console_input = LineEdit.new()
	_console_input.placeholder_text = "Escribe comando: /spawn dragon_boss"
	_console_input.text_submitted.connect(_on_console_submitted)
	_console_input.gui_input.connect(_on_console_input_gui)
	vbox.add_child(_console_input)

	_log_console("Comandos: /spawn [slime|zombie|skeleton|boss_slime|dragon_boss|lobo|cerdo|oveja|gallina|caballo|tiburon|delfin|pez|mantaraya|ballena]  /give <item> <cantidad>  /heal")

func _on_console_input_gui(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _console_open:
				toggle_console()
			get_viewport().set_input_as_handled()

func toggle_console() -> void:
	if _console_panel == null:
		return
	_console_open = not _console_panel.visible
	_console_panel.visible = _console_open
	if _console_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _console_input != null:
			_console_input.grab_focus()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func is_console_open() -> bool:
	return _console_open

func _on_console_submitted(text: String) -> void:
	var cmd := text.strip_edges()
	if cmd == "":
		return
	_log_console("> " + cmd)
	_execute_console_command(cmd)
	if _console_input != null:
		_console_input.text = ""
		_console_input.grab_focus()

func _log_console(text: String) -> void:
	if _console_output == null:
		return
	_console_output.append_text(text + "\n")

func _execute_console_command(cmd: String) -> void:
	var parts := cmd.split(" ", false)
	if parts.size() == 0:
		return
	var command := String(parts[0]).to_lower()
	match command:
		"/spawn":
			_cmd_spawn(parts)
		"/give":
			_cmd_give(parts)
		"/heal":
			_cmd_heal()
		"/village":
			_cmd_village()
		"/help":
			_log_console("Comandos: /spawn [...]  /give <item> <cantidad>  /heal  /village")
		_:
			_log_console("Comando desconocido. Usa /help")

func _cmd_spawn(parts: Array) -> void:
	if parts.size() < 2:
		_log_console("Uso: /spawn <tipo>")
		return
	var kind := String(parts[1]).to_lower()
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_log_console("No hay jugador.")
		return
	var pos: Vector3 = (player as Node3D).global_position + (-((player as Node3D).global_transform.basis.z) * 4.0)
	pos.y += 1.0

	var animals := ["lobo", "cerdo", "oveja", "gallina", "caballo", "vaca", "llama", "burro", "tiburon", "delfin", "pez", "pez2", "pez3", "mantaraya", "ballena"]
	if kind in animals:
		var scene := load("res://scenes/Animal.tscn")
		if scene == null:
			_log_console("No se pudo cargar Animal.tscn")
			return
		var a: Node = scene.instantiate()
		a.set("animal_type", kind)
		a.global_position = pos
		get_tree().current_scene.add_child(a)
		_log_console("Animal spawneado: " + kind)
		return

	var enemies := ["slime", "zombie", "skeleton", "boss_slime", "dragon_boss"]
	if kind in enemies:
		var scene2 := load("res://scenes/Enemy.tscn")
		if scene2 == null:
			_log_console("No se pudo cargar Enemy.tscn")
			return
		var e: Node = scene2.instantiate()
		e.set("enemy_type", kind)
		if kind == "dragon_boss":
			pos.y += 8.0
		e.global_position = pos
		get_tree().current_scene.add_child(e)
		_log_console("Mob spawneado: " + kind)
		return

	_log_console("Tipo desconocido: " + kind)

func _cmd_give(parts: Array) -> void:
	if parts.size() < 2:
		_log_console("Uso: /give <item> [cantidad]")
		return
	var item_id := String(parts[1]).strip_edges().to_lower()
	var amount := 1
	if parts.size() >= 3 and String(parts[2]).is_valid_int():
		amount = int(parts[2])
	if amount <= 0:
		_log_console("Cantidad inválida. Usa un número mayor a 0.")
		return
	# Solo permitir items válidos existentes.
	if not ItemDatabase.ITEMS.has(item_id):
		_log_console("Item inválido o mal escrito: %s (no existe en el juego)" % item_id)
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_log_console("No hay jugador.")
		return
	if player.has_method("add_item"):
		player.add_item(item_id, amount)
		_log_console("Dado: %s x%d" % [item_id, amount])
	else:
		_log_console("Jugador no soporta add_item.")

func _cmd_village() -> void:
	var player := get_tree().get_first_node_in_group("player")
	var vg := get_tree().get_first_node_in_group("village_generator")
	if vg == null:
		_log_console("No hay VillageGenerator.")
		return
	if player != null and vg.has_method("debug_spawn_near"):
		var ok = vg.debug_spawn_near((player as Node3D).global_position)
		_log_console("Aldea debug: %s" % ("creada" if ok else "no se pudo crear"))
	else:
		_log_console("No se pudo ejecutar /village.")

func _cmd_heal() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_log_console("No hay jugador.")
		return
	if "health" in player and "max_health" in player:
		player.health = player.max_health
	if "hunger" in player and "max_hunger" in player:
		player.hunger = player.max_hunger
	if "stamina" in player and "max_stamina" in player:
		player.stamina = player.max_stamina
	if player.has_method("_update_hud"):
		player._update_hud()
	_log_console("Jugador curado.")

# Game Over.
@onready var game_over_panel: PanelContainer = $GameOverPanel
@onready var respawn_button: Button = $GameOverPanel/GameOverVBox/RespawnButton
@onready var game_over_menu_button: Button = $GameOverPanel/GameOverVBox/MenuButton


var _message_timer: float = 0.0
var _pet_refresh_timer: float = 0.0

func _ready() -> void:
	# Registramos el HUD en un grupo para que el jugador lo encuentre.
	add_to_group("hud")
	_setup_ui_icons()
	# Ocultamos paneles/indicadores al inicio.
	if fishing_panel != null:
		fishing_panel.visible = false
	if taming_bar != null:
		taming_bar.visible = false
	if taming_label != null:
		taming_label.visible = false
	if pause_panel != null:
		pause_panel.visible = false
	if pause_resume_button != null:
		pause_resume_button.pressed.connect(_on_pause_resume_pressed)
	if pause_menu_button != null:
		pause_menu_button.pressed.connect(_on_pause_menu_pressed)
	if pause_quit_button != null:
		pause_quit_button.pressed.connect(_on_pause_quit_pressed)
	_setup_pause_options()
	# Game Over.
	if game_over_panel != null:
		game_over_panel.visible = false
	if respawn_button != null:
		respawn_button.pressed.connect(_on_respawn_pressed)
	if game_over_menu_button != null:
		game_over_menu_button.pressed.connect(_on_pause_menu_pressed)
	# Permitir soltar items desde hotbar al panel de inventario.
	if inventory_panel != null:
		inventory_panel.set_script(load("res://scripts/drag_item_slot.gd"))
		inventory_panel.source_type = "inventory"
		inventory_panel.item_id = ""
		inventory_panel.slot_index = -1

	# Reloj (hora y dia/noche)
	_clock_label = Label.new()
	_clock_label.name = "ClockLabel"
	_clock_label.position = Vector2(16, 188)
	_clock_label.size = Vector2(420, 24)
	add_child(_clock_label)
	_update_clock_label()

	# Label de red (jugadores/ping/conexion).
	_net_label = Label.new()
	_net_label.name = "NetLabel"
	_net_label.position = Vector2(16, 214)
	_net_label.size = Vector2(380, 120)
	_net_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_net_label)
	_update_net_label()
	_setup_console()
	_setup_help_dialog()
	call_deferred("show_help_dialog")

func _process(delta: float) -> void:
	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 0.5
		_update_clock_label()
	# Oculta el mensaje temporal tras unos segundos.
	if _message_timer > 0.0:
		_message_timer -= delta
		if _message_timer <= 0.0:
			message_label.text = ""

	# Refresca lista de mascotas periódicamente.
	_pet_refresh_timer -= delta
	if _pet_refresh_timer <= 0.0:
		_pet_refresh_timer = 1.0
		_refresh_pets_panel()

# Game Over.
func show_game_over() -> void:
	if game_over_panel != null:
		game_over_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_game_over() -> void:
	if game_over_panel != null:
		game_over_panel.visible = false

func is_game_over_visible() -> bool:
	return game_over_panel != null and game_over_panel.visible

func _on_respawn_pressed() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("respawn_player"):
		player.respawn_player()
	hide_game_over()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Pausa.

func _setup_pause_options() -> void:
	if pause_panel == null:
		return
	var vbox := pause_panel.get_node_or_null("PauseVBox")
	if vbox == null:
		return
	_pause_options_button = Button.new()
	_pause_options_button.text = "Opciones"
	_pause_options_button.pressed.connect(_on_pause_options_pressed)
	# Insert before quit button if possible.
	var quit_idx := vbox.get_child_count()
	if pause_quit_button != null:
		quit_idx = pause_quit_button.get_index()
	vbox.add_child(_pause_options_button)
	vbox.move_child(_pause_options_button, quit_idx)

	# Overlay oscuro a pantalla completa para opciones.
	_pause_options_panel = PanelContainer.new()
	_pause_options_panel.name = "PauseOptionsPanel"
	_pause_options_panel.visible = false
	_pause_options_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_options_panel.offset_left = 0
	_pause_options_panel.offset_top = 0
	_pause_options_panel.offset_right = 0
	_pause_options_panel.offset_bottom = 0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.82)
	_pause_options_panel.add_theme_stylebox_override("panel", bg)
	add_child(_pause_options_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_options_panel.add_child(center)

	var inner := PanelContainer.new()
	center.add_child(inner)

	var ov := VBoxContainer.new()
	inner.add_child(ov)

	var t := Label.new()
	t.text = "Opciones"
	ov.add_child(t)

	ov.add_child(_mk_pause_label("Resolucion"))
	_pause_res_option = OptionButton.new()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("get_resolution_options"):
		var opts = gs.get_resolution_options()
		for i in range(opts.size()):
			var label := str(opts[i].x) + " x " + str(opts[i].y)
			if gs.has_method("get_resolution_label"):
				label = str(gs.get_resolution_label(i))
			_pause_res_option.add_item(label)
	else:
		_pause_res_option.add_item("960 x 540")
		_pause_res_option.add_item("1280 x 720")
	ov.add_child(_pause_res_option)

	_pause_fullscreen_check = CheckBox.new()
	_pause_fullscreen_check.text = "Pantalla completa"
	ov.add_child(_pause_fullscreen_check)

	ov.add_child(_mk_pause_label("Distancia de chunks"))
	_pause_chunk_option = OptionButton.new()
	for v in [4, 6, 8, 10, 12, 16]:
		_pause_chunk_option.add_item(str(v))
	ov.add_child(_pause_chunk_option)

	ov.add_child(_mk_pause_label("Densidad de arboles"))
	_pause_tree_option = OptionButton.new()
	_pause_tree_option.add_item("Baja")
	_pause_tree_option.add_item("Normal")
	_pause_tree_option.add_item("Alta")
	ov.add_child(_pause_tree_option)

	ov.add_child(_mk_pause_label("Cantidad de animales/monstruos"))
	_pause_mob_option = OptionButton.new()
	_pause_mob_option.add_item("Baja")
	_pause_mob_option.add_item("Normal")
	_pause_mob_option.add_item("Alta")
	ov.add_child(_pause_mob_option)

	var apply_btn := Button.new()
	apply_btn.text = "Aplicar"
	apply_btn.pressed.connect(_apply_pause_options)
	ov.add_child(apply_btn)

	var close_btn := Button.new()
	close_btn.text = "Cerrar"
	close_btn.pressed.connect(func():
		if _pause_options_panel != null:
			_pause_options_panel.visible = false
	)
	ov.add_child(close_btn)

	_sync_pause_options_ui()

func _mk_pause_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l

func _sync_pause_options_ui() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	if _pause_tree_option != null and gs.has_method("get_tree_preset_index"):
		_pause_tree_option.select(clampi(int(gs.get_tree_preset_index()), 0, max(0, _pause_tree_option.item_count - 1)))
	if _pause_mob_option != null and gs.has_method("get_mob_preset_index"):
		_pause_mob_option.select(clampi(int(gs.get_mob_preset_index()), 0, max(0, _pause_mob_option.item_count - 1)))
	if _pause_chunk_option != null:
		var idx := 1
		var vals := [4,6,8,10,12,16]
		for i in range(vals.size()):
			if int(gs.chunk_render_radius) == vals[i]:
				idx = i
				break
		_pause_chunk_option.select(idx)
	if _pause_fullscreen_check != null:
		_pause_fullscreen_check.button_pressed = bool(gs.fullscreen_enabled)
	if _pause_res_option != null:
		_pause_res_option.select(clampi(int(gs.window_size_index), 0, max(0, _pause_res_option.item_count - 1)))

func _on_pause_options_pressed() -> void:
	if _pause_options_panel == null:
		return
	_pause_options_panel.visible = not _pause_options_panel.visible
	if _pause_options_panel.visible:
		_sync_pause_options_ui()

func _apply_pause_options() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	var chunks := [4,6,8,10,12,16]
	if _pause_res_option != null and gs.has_method("set_window_size_index"):
		gs.set_window_size_index(_pause_res_option.selected)
	if _pause_fullscreen_check != null and gs.has_method("set_fullscreen_enabled"):
		gs.set_fullscreen_enabled(_pause_fullscreen_check.button_pressed)
	if _pause_chunk_option != null:
		gs.chunk_render_radius = int(chunks[clampi(_pause_chunk_option.selected, 0, chunks.size()-1)])
	if _pause_tree_option != null and gs.has_method("apply_tree_preset"):
		gs.apply_tree_preset(_pause_tree_option.selected)
	if _pause_mob_option != null and gs.has_method("apply_mob_preset"):
		gs.apply_mob_preset(_pause_mob_option.selected)
	gs.apply_video_settings()
	gs.save_settings()
	show_message("Opciones aplicadas.")
func toggle_pause_menu() -> bool:
	if pause_panel == null:
		return false
	pause_panel.visible = not pause_panel.visible
	if not pause_panel.visible and _pause_options_panel != null:
		_pause_options_panel.visible = false
	return pause_panel.visible

func is_pause_open() -> bool:
	return pause_panel != null and pause_panel.visible

func _on_pause_resume_pressed() -> void:
	if pause_panel != null:
		pause_panel.visible = false
	if _pause_options_panel != null:
		_pause_options_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_pause_menu_pressed() -> void:
	# Volver al men? de inicio.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/StartMenu.tscn")

func _on_pause_quit_pressed() -> void:
	get_tree().quit()

# Configura iconos/textura de UI (assets importados).
func _setup_ui_icons() -> void:
	_set_label_icon($MarginContainer/VBoxContainer/HealthLabel, "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/1-game/heart.png", " Vida")
	_set_label_icon($MarginContainer/VBoxContainer/HungerLabel, "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat.png", " Hambre")
	_set_label_icon($MarginContainer/VBoxContainer/StaminaLabel, "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/1-game/stamina.png", " Stamina")
	_set_label_icon($PetsPanel/PetsVBox/PetsTitle, "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/animal.png", " Mascotas (Esc para usar botones)")
	# Colores de barras para una UI m??s clara.
	if health_bar != null:
		health_bar.modulate = Color(0.9, 0.2, 0.2)
	if hunger_bar != null:
		hunger_bar.modulate = Color(0.95, 0.6, 0.2)
	if stamina_bar != null:
		stamina_bar.modulate = Color(0.2, 0.8, 0.3)

# A??ade icono a una etiqueta usando un HBox en runtime (sin romper rutas existentes).
func _set_label_icon(label: Label, icon_path: String, text: String) -> void:
	if label == null:
		return
	label.text = text
	if not ResourceLoader.exists(icon_path):
		return
	var tex: Texture2D = load(icon_path)
	if tex == null:
		return
	var parent := label.get_parent()
	if parent == null:
		return
	# Evitar duplicar.
	if parent.has_node(label.name + "_Row"):
		return
	var row := HBoxContainer.new()
	row.name = label.name + "_Row"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var idx := label.get_index()
	parent.add_child(row)
	parent.move_child(row, idx)
	parent.remove_child(label)
	row.add_child(label)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = tex
	icon.custom_minimum_size = Vector2(18, 18)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	row.move_child(icon, 0)

# Actualiza las barras con los valores actuales del jugador.
func update_stats(health: float, hunger: float, stamina: float) -> void:
	health_bar.value = health
	hunger_bar.value = hunger
	stamina_bar.value = stamina

# Actualiza el texto de inventario/estado.
func update_info(text: String) -> void:
	info_label.text = text

# Cambia el color de la mira seg?n si hay objetivo en rango.
func set_crosshair_target(in_range: bool) -> void:
	if crosshair == null:
		return
	if in_range:
		crosshair.modulate = Color(1.0, 0.35, 0.35, 0.95) # rojo suave
	else:
		crosshair.modulate = Color(1.0, 1.0, 1.0, 0.75) # blanco suave

# Muestra un mensaje temporal en pantalla.
func show_message(text: String, duration: float = 2.5) -> void:
	message_label.text = text
	_message_timer = duration

# Muestra u oculta el panel del minijuego de pesca.
func show_fishing_minigame(visible_panel: bool) -> void:
	if fishing_panel != null:
		fishing_panel.visible = visible_panel

# Actualiza la UI del minijuego de pesca.
func update_fishing_minigame(cursor_pos: float, target_start: float, target_end: float, status_text: String) -> void:
	if fishing_panel == null:
		return
	fishing_panel.visible = true
	fishing_label.text = status_text

	var bar_width: float = fishing_bar_bg.size.x
	var bar_height: float = fishing_bar_bg.size.y

	# Posiciona la zona verde objetivo.
	var zone_x: float = target_start * bar_width
	var zone_w: float = maxf((target_end - target_start) * bar_width, 4.0)
	fishing_zone.position = Vector2(zone_x, 0)
	fishing_zone.size = Vector2(zone_w, bar_height)

	# Posiciona el cursor.
	var cursor_x: float = clampf(cursor_pos, 0.0, 1.0) * bar_width
	fishing_cursor.position = Vector2(cursor_x - 3.0, -4.0)
	fishing_cursor.size = Vector2(6.0, bar_height + 8.0)

# Muestra/actualiza la barra de domesticación.
func update_taming_bar(visible_bar: bool, percent: int, animal_name: String) -> void:
	if taming_bar == null or taming_label == null:
		return
	taming_bar.visible = visible_bar
	taming_label.visible = visible_bar
	if visible_bar:
		taming_bar.value = percent
		taming_label.text = "Domesticando: %s (%d%%)" % [animal_name, percent]

# Actualiza la hotbar inferior (estilo Minecraft).
func update_hotbar(slots: Array, selected_index: int, inventory: Dictionary) -> void:
	if hotbar_hbox == null:
		return

	# Firma simple para evitar reconstruir cada frame.
	var sig := str(selected_index) + "|"
	for i in range(slots.size()):
		var item_id := String(slots[i])
		sig += item_id + ":" + str(int(inventory.get(item_id, 0))) + ","
	if sig == _hotbar_signature and hotbar_hbox.get_child_count() == slots.size():
		return
	_hotbar_signature = sig

	for child in hotbar_hbox.get_children():
		child.queue_free()

	for i in range(slots.size()):
		var item_id := String(slots[i])
		var count := int(inventory.get(item_id, 0))
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(72, 64)
		# Hacer slot arrastrable/soltable.
		slot_panel.set_script(load("res://scripts/drag_item_slot.gd"))
		slot_panel.source_type = "hotbar"
		slot_panel.item_id = item_id
		slot_panel.slot_index = i
		slot_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.12, 0.12, 0.85)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		sb.border_color = Color(1, 0.9, 0.2, 1) if i == selected_index else Color(0.45, 0.45, 0.45, 1)
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		slot_panel.add_theme_stylebox_override("panel", sb)
		hotbar_hbox.add_child(slot_panel)

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 4)
		margin.add_theme_constant_override("margin_right", 4)
		margin.add_theme_constant_override("margin_top", 4)
		margin.add_theme_constant_override("margin_bottom", 4)
		slot_panel.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(vbox)

		var num_label := Label.new()
		num_label.text = str(i + 1)
		num_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_label.add_theme_font_size_override("font_size", 10)
		num_label.modulate = Color(0.9, 0.9, 0.9, 0.8)
		num_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(num_label)

		var icon_path := _item_icon_path(item_id)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			var icon := TextureRect.new()
			icon.texture = load(icon_path)
			icon.custom_minimum_size = Vector2(24, 24)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(icon)

		var name_label := Label.new()
		name_label.text = _item_short_name(item_id)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_font_size_override("font_size", 11)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_label)

		var count_label := Label.new()
		count_label.text = str(count)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_label.add_theme_font_size_override("font_size", 12)
		count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if count <= 0:
			count_label.modulate = Color(0.7, 0.7, 0.7, 0.8)
		vbox.add_child(count_label)

# Nombre corto para hotbar.
func _item_short_name(item_id: String) -> String:
	if item_id == "":
		return "-"
	var db_name := ItemDatabase.get_item_name(item_id)
	if db_name != "" and db_name != item_id:
		# acortar algunos
		if db_name.length() > 10:
			return db_name.substr(0, 10)
		return db_name
	match item_id:
		"carne_cocida": return "Carne"
		"cana_pescar": return "Ca?a"
		"zanahoria": return "Zanah."
		_: return item_id

# Icono para item (si existe en el pack).
func _item_icon_path(item_id: String) -> String:
	var db_icon := ItemDatabase.get_item_icon(item_id)
	if db_icon != "":
		return db_icon
	match item_id:
		"carne_cocida": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat-cooked.png"
		"carne_cruda": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/meat.png"
		"bayas": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/apple.png"
		"hongos": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/grass.png"
		"antorcha": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/6-buildings/torch.png"
		"cana_pescar": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/fishing-rod.png"
		"hueso": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/1-game/skull.png"
		"trigo": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/flower-02.png"
		"zanahoria": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/5-food/carrot.png"
		"cuerda": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/fishhook.png"
		"madera": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/wood.png"
		"piedra": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/rock.png"
		"hierro": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/2-items/mineral.png"
		"pico_madera": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/8-tools/pickaxe.png"
		"pico_piedra": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/8-tools/pickaxe.png"
		"pico_hierro": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/8-tools/pickaxe.png"
		"hacha_madera": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/8-tools/axe.png"
		"hacha_piedra": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/8-tools/axe.png"
		"tablas": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/wood.png"
		"palo": return "res://assets/Game-Icon-Pack-v1.4-PNG/no-padding/128px/white/4-nature/wood.png"
		_: return ""

# Muestra/oculta inventario.
func toggle_inventory() -> bool:
	if inventory_panel == null:
		return false
	inventory_panel.visible = not inventory_panel.visible
	return inventory_panel.visible

func is_inventory_open() -> bool:
	return inventory_panel != null and inventory_panel.visible

# Actualiza la lista del inventario.
func get_hovered_inventory_item() -> String:
	return _hovered_inventory_item

func _set_hovered_inventory_item(item_id: String) -> void:
	_hovered_inventory_item = item_id

func update_inventory(inventory: Dictionary, hotbar_slots: Array) -> void:
	if inventory_list == null:
		return
	_hovered_inventory_item = ""
	# Limpiar lista.
	for child in inventory_list.get_children():
		child.queue_free()

	var title := Label.new()
	title.text = "Mochila (items extra). Q = soltar item seleccionado/hover."
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inventory_list.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	inventory_list.add_child(grid)

	# Construir lista de items con cantidad > 0 (solo mochila: excluir los que ya están en HUD).
	var keys := inventory.keys()
	keys.sort()
	var items: Array = []
	for k in keys:
		var item_id := String(k)
		var count := int(inventory.get(k, 0))
		if count <= 0:
			continue
		# Si el item ya está asignado a un slot del HUD, no duplicarlo en mochila.
		if hotbar_slots.has(item_id):
			continue
		items.append({"id": item_id, "count": count})

	# Mostrar slots tipo Minecraft (27 slots).
	var total_slots := 27
	for i in range(total_slots):
		var has_item := i < items.size()
		var item_id := String(items[i]["id"]) if has_item else ""
		var count := int(items[i]["count"]) if has_item else 0

		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(56, 56)
		slot_panel.set_script(load("res://scripts/drag_item_slot.gd"))
		slot_panel.source_type = "inventory"
		slot_panel.item_id = item_id
		slot_panel.slot_index = i
		slot_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		var hover_id := item_id
		slot_panel.mouse_entered.connect(func(): _set_hovered_inventory_item(hover_id))
		slot_panel.mouse_exited.connect(func():
			if _hovered_inventory_item == hover_id:
				_set_hovered_inventory_item("")
		)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.16, 0.16, 0.16, 0.92)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		sb.border_color = Color(0.45, 0.45, 0.45, 1)
		sb.corner_radius_top_left = 3
		sb.corner_radius_top_right = 3
		sb.corner_radius_bottom_left = 3
		sb.corner_radius_bottom_right = 3
		slot_panel.add_theme_stylebox_override("panel", sb)
		grid.add_child(slot_panel)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.add_child(vbox)

		if has_item:
			var icon_path := _item_icon_path(item_id)
			if icon_path != "" and ResourceLoader.exists(icon_path):
				var icon := TextureRect.new()
				icon.texture = load(icon_path)
				icon.custom_minimum_size = Vector2(24, 24)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				vbox.add_child(icon)

			var name := Label.new()
			name.text = _item_short_name(item_id)
			name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name.add_theme_font_size_override("font_size", 10)
			name.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(name)

			var count_label := Label.new()
			count_label.text = str(count)
			count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			count_label.add_theme_font_size_override("font_size", 11)
			count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(count_label)
		else:
			var empty := Label.new()
			empty.text = ""
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(empty)

# Mueve un item del inventario al HUD (hotbar).
func _move_item_to_hud(item_id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if player.has_method("equip_item_to_hotbar"):
		player.equip_item_to_hotbar(item_id)
	_refresh_inventory_from_player()

# Quita un item del HUD y lo deja en inventario/mochila.
func _move_item_to_inventory(item_id: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	if player.has_method("unequip_item_from_hotbar"):
		player.unequip_item_from_hotbar(item_id)
	_refresh_inventory_from_player()

# Refresca panel de inventario leyendo estado actual del jugador.
func _refresh_inventory_from_player() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var inv: Dictionary = {}
	var slots: Array = []
	if "inventory" in player:
		inv = player.inventory
	if "hotbar_slots" in player:
		slots = player.hotbar_slots
	update_inventory(inv, slots)

# Reconstruye la lista de mascotas.
func _refresh_pets_panel() -> void:
	if pets_list == null:
		return

	# Limpiar hijos actuales.
	for child in pets_list.get_children():
		child.queue_free()

	var pets := get_tree().get_nodes_in_group("pet")
	if pets.is_empty():
		var empty := Label.new()
		empty.text = "Sin mascotas"
		pets_list.add_child(empty)
		return

	for pet in pets:
		if pet == null or not is_instance_valid(pet):
			continue
		var row := VBoxContainer.new()
		pets_list.add_child(row)

		var name_label := Label.new()
		var pet_name := String(pet.get("pet_name")) if pet.get("pet_name") != null else "Mascota"
		var pet_type := String(pet.get("animal_type")) if pet.get("animal_type") != null else "animal"
		var hp := int(float(pet.get("health")))
		var max_hp := int(float(pet.get("max_health")))
		var status := "KO" if hp <= 0 else "OK"
		name_label.text = "%s (%s) HP:%d/%d [%s]" % [pet_name, pet_type, hp, max_hp, status]
		row.add_child(name_label)

		var buttons := HBoxContainer.new()
		row.add_child(buttons)

		var feed_btn := Button.new()
		feed_btn.text = "Alimentar"
		feed_btn.pressed.connect(func() -> void:
			_on_feed_pet(pet)
		)
		buttons.add_child(feed_btn)

		var revive_btn := Button.new()
		revive_btn.text = "Revivir"
		revive_btn.pressed.connect(func() -> void:
			_on_revive_pet(pet)
		)
		buttons.add_child(revive_btn)

# Alimenta una mascota con la comida correcta desde el inventario del jugador.
func _on_feed_pet(pet: Node) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or pet == null or not is_instance_valid(pet):
		return
	if not player.has_method("get_item_count") or not player.has_method("add_item"):
		return
	var food := String(pet.get("tame_food"))
	if player.get_item_count(food) <= 0:
		show_message("Necesitas %s para alimentar a %s" % [food, String(pet.get("pet_name"))])
		return
	if pet.has_method("feed") and pet.feed(food):
		player.add_item(food, -1)
		show_message("Alimentaste a %s" % String(pet.get("pet_name")))
		_refresh_pets_panel()

# Revive una mascota si el jugador tiene comida (coste simple).
func _on_revive_pet(pet: Node) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or pet == null or not is_instance_valid(pet):
		return
	if float(pet.get("health")) > 0.0:
		show_message("%s ya está viva" % String(pet.get("pet_name")))
		return
	# Coste de revivir: 1 baya + 1 hongo.
	if player.get_item_count("bayas") <= 0 or player.get_item_count("hongos") <= 0:
		show_message("Para revivir necesitas 1 baya y 1 hongo")
		return
	player.add_item("bayas", -1)
	player.add_item("hongos", -1)
	if pet.has_method("revive"):
		pet.revive(20.0)
	show_message("Reviviste a %s" % String(pet.get("pet_name")))
	_refresh_pets_panel()


func open_crafting_for_role(role: String, npc_name: String = "") -> void:
	var panel := get_node_or_null("CraftingPanel")
	if panel == null:
		return
	if panel.has_method("open_for_role"):
		panel.open_for_role(role, npc_name)
	else:
		panel.visible = true
		if panel.has_method("refresh_recipes"):
			panel.refresh_recipes()
