extends Control
# Pantalla de inicio / lobby.
# Permite jugar solo, online (host/join), ajustes y salir.

@onready var status_label: Label = $Center/VBox/StatusLabel
@onready var online_panel: PanelContainer = $Center/VBox/OnlinePanel
@onready var ip_input: LineEdit = $Center/VBox/OnlinePanel/OnlineVBox/IPInput
@onready var port_input: LineEdit = $Center/VBox/OnlinePanel/OnlineVBox/PortInput
@onready var name_input: LineEdit = $Center/VBox/OnlinePanel/OnlineVBox/NameInput
@onready var room_code_input: LineEdit = $Center/VBox/OnlinePanel/OnlineVBox/RoomCodeInput
@onready var room_info_label: Label = $Center/VBox/OnlinePanel/OnlineVBox/RoomInfoLabel
@onready var settings_panel: PanelContainer = $Center/VBox/SettingsPanel
@onready var solo_panel: PanelContainer = $Center/VBox/SoloPanel
@onready var play_solo_button: Button = $Center/VBox/PlaySoloButton
@onready var online_button: Button = $Center/VBox/OnlineButton
@onready var settings_button: Button = $Center/VBox/SettingsButton
@onready var quit_button: Button = $Center/VBox/QuitButton
var load_game_button: Button = null
const SAVE_PATH := "user://savegame.json"


var _tree_option: OptionButton = null
var _mob_option: OptionButton = null
var _res_option: OptionButton = null
var _fullscreen_check: CheckBox = null
var _chunk_option: OptionButton = null
var _seed_input: LineEdit = null

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_load_game_button()
	_build_settings_ui()
	_build_solo_seed_ui()
	_show_main_menu()
	_set_status("Listo.")
	# Conectar senales de red.
	var net := get_node_or_null("/root/NetworkManager")
	if net != null:
		if not net.connection_succeeded.is_connected(_on_connection_succeeded):
			net.connection_succeeded.connect(_on_connection_succeeded)
		if not net.connection_failed.is_connected(_on_connection_failed):
			net.connection_failed.connect(_on_connection_failed)
		if not net.server_started.is_connected(_on_server_started):
			net.server_started.connect(_on_server_started)
		if room_info_label != null:
			room_info_label.text = "Tu IP local: %s" % str(net.get_local_ip())

func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text

# Crea boton "Cargar Partida" en el menu principal.
func _build_load_game_button() -> void:
	if load_game_button != null or play_solo_button == null:
		return
	load_game_button = Button.new()
	load_game_button.name = "LoadGameButton"
	load_game_button.text = "Cargar Partida"
	load_game_button.pressed.connect(_on_load_game_pressed)
	var parent := play_solo_button.get_parent()
	if parent != null:
		parent.add_child(load_game_button)
		parent.move_child(load_game_button, play_solo_button.get_index() + 1)

# Muestra solo el menu principal.
func _show_main_menu() -> void:
	if play_solo_button: play_solo_button.visible = true
	if load_game_button: load_game_button.visible = true
	if online_button: online_button.visible = true
	if settings_button: settings_button.visible = true
	if quit_button: quit_button.visible = true
	if solo_panel: solo_panel.visible = false
	if online_panel: online_panel.visible = false
	if settings_panel: settings_panel.visible = false

# Oculta botones principales y muestra un panel.
func _show_only_panel(panel: Node) -> void:
	if play_solo_button: play_solo_button.visible = false
	if load_game_button: load_game_button.visible = false
	if online_button: online_button.visible = false
	if settings_button: settings_button.visible = false
	if quit_button: quit_button.visible = false
	if solo_panel: solo_panel.visible = (panel == solo_panel)
	if online_panel: online_panel.visible = (panel == online_panel)
	if settings_panel: settings_panel.visible = (panel == settings_panel)

func _on_play_solo_pressed() -> void:
	_show_only_panel(solo_panel)
	_set_status("Nueva partida: se generara una semilla aleatoria (o usa una manual).")

func _on_load_game_pressed() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_set_status("No hay partida guardada.")
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		_set_status("No se pudo leer la partida guardada.")
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		_set_status("La partida guardada esta da?ada.")
		return
	var data: Dictionary = parsed
	var seed_value := int(data.get("world_seed", 1337))
	var net := get_node_or_null("/root/NetworkManager")
	if net != null:
		if net.has_method("reset_network"):
			net.reset_network()
		net.load_saved_game = true
		net.world_seed = seed_value
		net.manual_seed = seed_value
		net.local_player_name = "Jugador"
	_set_status("Cargando partida... (semilla %d)" % seed_value)
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _start_solo_game(gender: String) -> void:
	var net := get_node_or_null("/root/NetworkManager")
	var seed_value := _get_seed_value()
	if net != null:
		if net.has_method("reset_network"):
			net.reset_network()
		net.selected_gender = gender
		net.local_player_name = "Jugador"
		net.load_saved_game = false
		net.manual_seed = seed_value
		net.world_seed = seed_value
	_set_status("Iniciando partida nueva... (semilla %d)" % seed_value)
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _on_male_pressed() -> void:
	_start_solo_game("hombre")

func _on_female_pressed() -> void:
	_start_solo_game("mujer")

func _on_online_pressed() -> void:
	_show_only_panel(online_panel)
	var net := get_node_or_null("/root/NetworkManager")
	var ip_text := "?"
	if net != null:
		ip_text = str(net.get_local_ip())
	_set_status("Configura ONLINE (host o unirse).")
	if room_info_label != null:
		room_info_label.text = "Tu IP local: %s | Código se genera al crear sala" % ip_text

func _on_host_pressed() -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net == null:
		_set_status("Error: NetworkManager no disponible.")
		return
	_apply_name_to_net(net)
	var port := int(port_input.text) if port_input.text.is_valid_int() else 7777
	if net.host_game(port):
		var ip: String = str(net.get_local_ip())
		if room_info_label != null:
			room_info_label.text = "IP: %s | Puerto: %d | Código: %s" % [ip, port, net.room_code]
		_set_status("Sala creada. Código: %s (IP %s:%d). Cargando mundo..." % [net.room_code, ip, port])
		get_tree().change_scene_to_file("res://scenes/Main.tscn")
	else:
		_set_status(net.last_error)

func _on_join_pressed() -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net == null:
		_set_status("Error: NetworkManager no disponible.")
		return
	_apply_name_to_net(net)
	var ip := ip_input.text.strip_edges()
	if ip == "":
		ip = "127.0.0.1"
	# Si el usuario escribió un código de 6 chars en el campo de código, úsalo como puerto derivado (demo LAN).
	var port := int(port_input.text) if port_input.text.is_valid_int() else 7777
	if room_code_input != null:
		var code := room_code_input.text.strip_edges().to_upper()
		if code != "" and code.length() == 6 and net.has_method("code_to_port"):
			port = net.code_to_port(code)
	_set_status("Conectando a %s:%d..." % [ip, port])
	if net.join_game(ip, port):
		# La escena cambia cuando la conexión se confirma.
		pass
	else:
		_set_status(net.last_error)

func _apply_name_to_net(net: Node) -> void:
	var pname := "Jugador"
	if name_input != null and name_input.text.strip_edges() != "":
		pname = name_input.text.strip_edges()
	net.local_player_name = pname


func _build_solo_seed_ui() -> void:
	if solo_panel == null:
		return
	var vbox := solo_panel.get_node_or_null("SoloVBox")
	if vbox == null:
		# fallback: usar el primer VBoxContainer
		for c in solo_panel.get_children():
			if c is VBoxContainer:
				vbox = c
				break
	if vbox == null:
		return
	if vbox.get_node_or_null("SeedLabel") != null:
		return

	var lbl := Label.new()
	lbl.name = "SeedLabel"
	lbl.text = "Semilla del mundo (vacio = aleatoria)"
	vbox.add_child(lbl)

	var h := HBoxContainer.new()
	h.name = "SeedRow"
	vbox.add_child(h)

	_seed_input = LineEdit.new()
	_seed_input.name = "SeedInput"
	_seed_input.placeholder_text = "Ej: 1337"
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_seed_input)

	var rand_btn := Button.new()
	rand_btn.text = "Aleatoria"
	rand_btn.pressed.connect(func():
		if _seed_input != null:
			_seed_input.text = str(randi() % 1000000)
	)
	h.add_child(rand_btn)

func _get_seed_value() -> int:
	if _seed_input == null:
		return 1337
	var txt := _seed_input.text.strip_edges()
	if txt == "":
		return int(randi() % 1000000)
	if txt.is_valid_int():
		return int(txt)
	# Convertir texto a hash simple.
	var h := 0
	for i in range(txt.length()):
		h = int((h * 31 + txt.unicode_at(i)) & 0x7fffffff)
	return maxi(h, 1)
func _build_settings_ui() -> void:
	if settings_panel == null:
		return
	var vbox := settings_panel.get_node_or_null("SettingsVBox")
	if vbox == null:
		return
	# Limpiar labels viejos de placeholder (dejamos BackButton).
	for child in vbox.get_children():
		if child is Label:
			child.text = "Ajustes / Optimización"

	# Árboles
	var tree_label := Label.new()
	tree_label.text = "Cantidad de árboles (optimización)"
	vbox.add_child(tree_label)
	vbox.move_child(tree_label, max(0, vbox.get_child_count() - 2))

	_tree_option = OptionButton.new()
	_tree_option.add_item("Bajo (mejor rendimiento)", 0)
	_tree_option.add_item("Medio", 1)
	_tree_option.add_item("Alto", 2)
	_tree_option.add_item("Apagado", 3)
	_tree_option.item_selected.connect(_on_tree_option_selected)
	vbox.add_child(_tree_option)
	vbox.move_child(_tree_option, max(0, vbox.get_child_count() - 2))

	# Mobs
	var mob_label := Label.new()
	mob_label.text = "Cantidad de mobs (enemigos/animales)"
	vbox.add_child(mob_label)
	vbox.move_child(mob_label, max(0, vbox.get_child_count() - 2))

	_mob_option = OptionButton.new()
	_mob_option.add_item("Bajo", 0)
	_mob_option.add_item("Medio", 1)
	_mob_option.add_item("Alto", 2)
	_mob_option.item_selected.connect(_on_mob_option_selected)
	vbox.add_child(_mob_option)
	vbox.move_child(_mob_option, max(0, vbox.get_child_count() - 2))

	# Resolucion
	var res_label := Label.new()
	res_label.text = "Resolucion"
	vbox.add_child(res_label)
	vbox.move_child(res_label, max(0, vbox.get_child_count() - 2))

	_res_option = OptionButton.new()
	var gs := get_node_or_null("/root/GameSettings")
	var res_count := 4
	if gs != null and gs.has_method("get_resolution_options"):
		res_count = gs.get_resolution_options().size()
	for i in range(res_count):
		var label := "%d" % i
		if gs != null and gs.has_method("get_resolution_label"):
			label = str(gs.get_resolution_label(i))
		_res_option.add_item(label, i)
	_res_option.item_selected.connect(_on_resolution_selected)
	vbox.add_child(_res_option)
	vbox.move_child(_res_option, max(0, vbox.get_child_count() - 2))

	_fullscreen_check = CheckBox.new()
	_fullscreen_check.text = "Pantalla completa"
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	vbox.add_child(_fullscreen_check)
	vbox.move_child(_fullscreen_check, max(0, vbox.get_child_count() - 2))

	# Distancia de chunks
	var chunk_label := Label.new()
	chunk_label.text = "Distancia de chunks (render)"
	vbox.add_child(chunk_label)
	vbox.move_child(chunk_label, max(0, vbox.get_child_count() - 2))

	_chunk_option = OptionButton.new()
	_chunk_option.add_item("6 (bajo)", 6)
	_chunk_option.add_item("8 (medio)", 8)
	_chunk_option.add_item("12 (alto)", 12)
	_chunk_option.add_item("16 (muy alto)", 16)
	_chunk_option.item_selected.connect(_on_chunk_option_selected)
	vbox.add_child(_chunk_option)
	vbox.move_child(_chunk_option, max(0, vbox.get_child_count() - 2))

	_refresh_settings_ui()

func _refresh_settings_ui() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	if _tree_option != null:
		_tree_option.select(int(gs.get_tree_preset_index()))
	if _mob_option != null:
		_mob_option.select(int(gs.get_mob_preset_index()))
	if _res_option != null:
		_res_option.select(clampi(int(gs.window_size_index), 0, max(0, _res_option.item_count - 1)))
	if _fullscreen_check != null:
		_fullscreen_check.button_pressed = bool(gs.fullscreen_enabled)
	if _chunk_option != null:
		var target := int(gs.chunk_render_radius)
		var sel := 3
		for i in range(_chunk_option.item_count):
			if int(_chunk_option.get_item_id(i)) == target:
				sel = i
				break
		_chunk_option.select(sel)

func _on_tree_option_selected(index: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_tree_preset(index)
	_set_status("Ajuste de árboles guardado.")

func _on_mob_option_selected(index: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_mob_preset(index)
	_set_status("Ajuste de mobs guardado.")

func _on_resolution_selected(index: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.set_window_size_index(index)
	_set_status("Resolucion guardada.")

func _on_fullscreen_toggled(enabled: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.set_fullscreen_enabled(enabled)
	_set_status("Modo de pantalla guardado.")

func _on_chunk_option_selected(index: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null or _chunk_option == null:
		return
	var value := int(_chunk_option.get_item_id(index))
	gs.set_chunk_render_radius(value)
	_set_status("Distancia de chunks guardada: %d" % value)

func _on_settings_pressed() -> void:
	_show_only_panel(settings_panel)
	_refresh_settings_ui()
	_set_status("Ajusta rendimiento y spawns.")

func _on_back_pressed() -> void:
	_show_main_menu()
	_set_status("Listo.")

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_connection_succeeded() -> void:
	_set_status("Conectado al servidor. Cargando mundo...")
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _on_connection_failed() -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and net.last_error != "":
		_set_status(net.last_error)
	else:
		_set_status("No se pudo conectar.")

func _on_server_started() -> void:
	_set_status("Servidor iniciado.")
