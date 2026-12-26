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
# Estado del autocompletado con Tab.
var _completion_matches: Array[String] = []
var _completion_index: int = -1
var _completion_last_text: String = ""
var _completion_token_start: int = -1
var _completion_prefix: String = ""
var _suppress_completion_reset: bool = false
# Fuentes reales de items y mobs (evita listas desincronizadas).
const CONSOLE_COMMANDS: Array[String] = ["/give", "/heal", "/help", "/spawn", "/time", "/tp", "/turbo", "/village"]
const ANIMAL_SCRIPT = preload("res://scripts/animal.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const FISH_DATA_SCRIPT = preload("res://scripts/fish_data.gd")
var _spawn_types: Array[String] = []
var _give_items: Array[String] = []
var _hovered_inventory_item: String = ""

# Inventario (UI estilo Minecraft gestionada por InventoryUI).
@onready var inventory_panel: PanelContainer = $InventoryPanel
@onready var inventory_list: VBoxContainer = $InventoryPanel/InventoryVBox/InventoryScroll/InventoryList
var inventory_ui = null
const INVENTORY_UI_SCRIPT = preload("res://scripts/inventory_ui.gd")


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
	_help_panel.offset_left = -360
	_help_panel.offset_top = -250
	_help_panel.offset_right = 360
	_help_panel.offset_bottom = 250
	add_child(_help_panel)

	var v := VBoxContainer.new()
	v.name = "VBox"
	_help_panel.add_child(v)

	var title := Label.new()
	title.text = "Guia de inicio - Como jugar"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var body := RichTextLabel.new()
	body.bbcode_enabled = false
	body.fit_content = true
	body.custom_minimum_size = Vector2(680, 420)
	body.text = """Bienvenido a Zurbibal. Sobrevive, explora y construye.

OBJETIVO RAPIDO:
- Recolecta recursos (madera, piedra, comida) y craftea herramientas.
- Explora biomas (bosque, pradera, montana, playa, oceano).
- Cuidado con los mobs de noche; usa fogata/linterna para moverte mejor.
- Puedes domesticar animales, pescar, minar y construir.

CONTROLES BASICOS:
- WASD: mover | Mouse: mirar
- Espacio: saltar | Shift: correr
- Clic izq: atacar / minar / talar
- Clic der: usar / colocar / comer
- E: interactuar / montar o desmontar (caballo o bote)
- B: inventario | Q: soltar item seleccionado
- F: linterna | F5: camara 1ra/3ra persona
- Esc: pausa / cerrar menus

CONSEJOS:
- Empieza juntando madera y comida cerca del spawn (hay una fogata).
- Si te pierdes, usa la fogata como referencia.
- En bosque/montana hay niebla: avanza con cuidado.
- Si mueres, reapareces desde la pantalla de GAME OVER.

COMANDOS (Enter para abrir chat, Tab autocompleta):
- /help  /tp <bioma>  /time set day|night  /give <item> [cantidad]  /spawn <mob|animal>  /turbo
"""
	v.add_child(body)

	var btn := Button.new()
	btn.text = "Empezar a jugar"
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
	title.text = "Chat / Comandos (Tab autocompletar, Enter enviar, Esc cerrar)"
	vbox.add_child(title)

	_console_output = RichTextLabel.new()
	_console_output.custom_minimum_size = Vector2(480, 120)
	_console_output.scroll_following = true
	_console_output.bbcode_enabled = false
	vbox.add_child(_console_output)

	_console_input = LineEdit.new()
	_console_input.placeholder_text = "Escribe comando: /spawn dragon_boss  (Tab autocompleta)"
	_console_input.text_submitted.connect(_on_console_submitted)
	_console_input.text_changed.connect(_on_console_text_changed)
	_console_input.gui_input.connect(_on_console_input_gui)
	vbox.add_child(_console_input)

	_build_console_catalogs()
	_log_console("Comandos: /give, /spawn, /time, /heal, /village, /help | Tab autocompleta comandos, items y mobs")

# Construye listas de autocompletado desde las definiciones reales del juego.
func _build_console_catalogs() -> void:
	_spawn_types.clear()
	for key in ANIMAL_SCRIPT.MODELS.keys():
		_spawn_types.append(String(key))
	for key in ENEMY_SCRIPT.MODELS.keys():
		_spawn_types.append(String(key))
	_spawn_types.sort()

	_give_items.clear()
	for key in ItemDatabase.ITEMS.keys():
		_give_items.append(String(key))
	# Peces capturados (pez_<id>), generados dinámicamente desde FishData.
	for biome in FISH_DATA_SCRIPT.FISH_BY_BIOME.values():
		for fish in biome:
			var fid := String(fish.get("id", ""))
			if fid != "":
				_give_items.append("pez_" + fid)
	_give_items.sort()

func _on_console_text_changed(_new_text: String) -> void:
	if not _suppress_completion_reset:
		_reset_console_completion()

func _reset_console_completion() -> void:
	_completion_matches.clear()
	_completion_index = -1
	_completion_last_text = ""
	_completion_token_start = -1
	_completion_prefix = ""

func _on_console_input_gui(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			_accept_console_tab(event.shift_pressed)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _console_open:
				toggle_console()
			get_viewport().set_input_as_handled()

# Autocompleta el comando, item o mob bajo el cursor con Tab / Shift+Tab.
func _accept_console_tab(backwards: bool = false) -> void:
	if _console_input == null or not _console_open:
		return
	var line := _console_input.text
	var caret := clampi(_console_input.caret_column, 0, line.length())
	var before := line.substr(0, caret)
	var after := line.substr(caret)

	# Limite del token actual (separado por espacios).
	var token_start := caret
	while token_start > 0 and not _is_space_char(before[token_start - 1]):
		token_start -= 1
	var token_end := caret
	while token_end < after.length() and not _is_space_char(after[token_end]):
		token_end += 1
	var prefix := before.substr(token_start)
	var tokens_before := before.substr(0, token_start).split(" ", false)
	var arg_index := tokens_before.size()
	var command := String(tokens_before[0]).to_lower() if tokens_before.size() > 0 else ""
	var prefix_low := prefix.to_lower()

	# Si ya estamos ciclando las mismas coincidencias, avanzar a la siguiente.
	var cycling := _completion_matches.size() > 1 \
		and line == _completion_last_text \
		and token_start == _completion_token_start \
		and prefix_low == _completion_prefix
	var matches: Array[String] = []
	var replacement := ""
	var show_options := false

	if cycling:
		matches = _completion_matches
		_completion_index = (_completion_index + (-1 if backwards else 1)) % matches.size()
		replacement = matches[_completion_index]
		_completion_prefix = replacement.to_lower()
		_completion_token_start = token_start
	else:
		matches = _get_console_completions(command, arg_index, tokens_before, prefix_low)
		if matches.is_empty():
			_reset_console_completion()
			return
		if matches.size() == 1:
			replacement = matches[0]
			_completion_matches.clear()
			_completion_index = -1
		else:
			# Completar prefijo comun primero; si no avanza, mostrar opciones y ciclar.
			var common := _common_prefix(matches)
			show_options = true
			_completion_matches = matches
			_completion_prefix = prefix_low
			_completion_token_start = token_start
			if common.length() > prefix_low.length():
				replacement = common
				_completion_prefix = common.to_lower()
				_completion_index = -1
			else:
				_completion_index = matches.size() - 1 if backwards else 0
				replacement = matches[_completion_index]
				_completion_prefix = replacement.to_lower()

	# Reemplazar solo el token bajo el cursor, conservando el resto de la linea.
	var after_token := after.substr(token_end - caret)
	var new_text := before.substr(0, token_start) + replacement + after_token
	var new_caret := token_start + replacement.length()
	if after == "" and matches.size() == 1:
		new_text += " "
		new_caret += 1
		_completion_matches.clear()
		_completion_index = -1

	_suppress_completion_reset = true
	_console_input.text = new_text
	_console_input.caret_column = new_caret
	_suppress_completion_reset = false

	_completion_last_text = new_text
	if show_options:
		_show_completion_options(matches)

func _get_console_completions(command: String, arg_index: int, tokens_before: Array, prefix: String) -> Array[String]:
	var pool: Array[String] = []
	match arg_index:
		0:
			pool = CONSOLE_COMMANDS
		1:
			match command:
				"/spawn":
					pool = _spawn_types
				"/give":
					pool = _give_items
				"/time":
					pool = ["day", "night", "set"]
		2:
			if command == "/time" and tokens_before.size() >= 2 and String(tokens_before[1]).to_lower() == "set":
				pool = ["day", "night"]
	var out: Array[String] = []
	for entry in pool:
		if prefix == "" or entry.to_lower().begins_with(prefix):
			out.append(entry)
	return out

func _is_space_char(ch: String) -> bool:
	return ch == " " or ch == "\t"

func _common_prefix(values: Array[String]) -> String:
	if values.is_empty():
		return ""
	var common := values[0].to_lower()
	for v in values:
		var s := String(v).to_lower()
		var i := 0
		while i < common.length() and i < s.length() and common[i] == s[i]:
			i += 1
		common = common.substr(0, i)
		if common == "":
			break
	return common

func _show_completion_options(matches: Array[String]) -> void:
	var limit := mini(matches.size(), 18)
	var preview := matches.slice(0, limit)
	var msg := "Opciones: " + ", ".join(preview)
	if matches.size() > limit:
		msg += " ... (%d en total)" % matches.size()
	_log_console(msg)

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
		_reset_console_completion()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func is_console_open() -> bool:
	return _console_open

func _on_console_submitted(text: String) -> void:
	var cmd := text.strip_edges()
	if cmd == "":
		return
	_log_console("> " + cmd)
	_execute_console_command(cmd)
	_reset_console_completion()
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
		"/time":
			_cmd_time(parts)
		"/turbo":
			_cmd_turbo()
		"/tp", "/teleport", "/tpbiome":
			_cmd_tp(parts)
		"/help":
			_log_console("Comandos: /give <item> [cantidad]  /spawn <tipo>  /time [set day|night]  /heal  /village  /turbo  /tp <bioma>  (Tab autocompleta)")
		_:
			_log_console("Comando desconocido. Usa /help")

func _cmd_turbo() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_log_console("No hay jugador.")
		return
	if "cheat_turbo" in player:
		player.cheat_turbo = not bool(player.cheat_turbo)
		if player.cheat_turbo:
			_log_console("Turbo ACTIVADO: doble velocidad, stamina infinita, saltos infinitos.")
		else:
			_log_console("Turbo DESACTIVADO.")
	else:
		_log_console("El jugador no soporta turbo.")

func _cmd_tp(parts: Array) -> void:
	if parts.size() < 2:
		_log_console("Uso: /tp <oceano|bosque|pradera|playa|montana>")
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		_log_console("No hay jugador.")
		return
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm == null or not ("generator" in cm) or cm.generator == null:
		_log_console("No hay generador de mundo.")
		return
	var gen = cm.generator
	var target_name := String(parts[1]).to_lower()
	var target_biome := -1
	match target_name:
		"oceano", "ocean", "mar":
			target_biome = WorldGenerator.Biome.OCEANO
		"bosque", "forest":
			target_biome = WorldGenerator.Biome.BOSQUE
		"pradera", "meadow", "plains", "llanura":
			target_biome = WorldGenerator.Biome.PRADERA
		"playa", "beach", "costa":
			target_biome = WorldGenerator.Biome.PLAYA
		"montana", "monta?a", "mountain":
			target_biome = WorldGenerator.Biome.MONTANA
		_:
			_log_console("Bioma desconocido. Usa: oceano, bosque, pradera, playa, montana")
			return

	var origin := player.global_position
	var found := false
	var best := Vector3.ZERO
	# Buscar en anillos alrededor del jugador (paso 8 bloques).
	var step := 8
	var max_radius := 4000
	var r := step
	while r <= max_radius and not found:
		var points := maxi(12, int((TAU * float(r)) / float(step)))
		for i in range(points):
			var a := (TAU * float(i)) / float(points)
			var wx := int(round(origin.x + cos(a) * float(r)))
			var wz := int(round(origin.z + sin(a) * float(r)))
			if int(gen.get_biome(wx, wz)) == target_biome:
				var h := int(gen.get_height(wx, wz))
				best = Vector3(float(wx) + 0.5, float(h) + 2.5, float(wz) + 0.5)
				found = true
				break
		r += step

	if not found:
		_log_console("No se encontro bioma '%s' cerca." % target_name)
		return

	player.velocity = Vector3.ZERO
	player.global_position = best
	# En oceano, dejar al jugador sobre el nivel del agua.
	if target_biome == WorldGenerator.Biome.OCEANO:
		player.global_position.y = float(WorldGenerator.SEA_LEVEL) + 2.5
	_log_console("Teletransportado a %s en %s" % [target_name, str(player.global_position.round())])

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

	if _spawn_types.is_empty():
		_build_console_catalogs()
	var animals: Array[String] = []
	for key in ANIMAL_SCRIPT.MODELS.keys():
		animals.append(String(key))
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

	var enemies: Array[String] = []
	for key in ENEMY_SCRIPT.MODELS.keys():
		enemies.append(String(key))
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

	var hints: Array[String] = []
	for t in _spawn_types:
		if t.begins_with(kind):
			hints.append(t)
			if hints.size() >= 8:
				break
	var msg := "Tipo desconocido: " + kind
	if not hints.is_empty():
		msg += " | Quizás: " + ", ".join(hints)
	else:
		msg += " | Usa Tab para ver animales y mobs existentes"
	_log_console(msg)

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
	# Solo permitir items válidos existentes (incluyendo peces capturables).
	if _give_items.is_empty():
		_build_console_catalogs()
	if not ItemDatabase.ITEMS.has(item_id) and not item_id.begins_with("pez_"):
		var hints: Array[String] = []
		for id in _give_items:
			if id.begins_with(item_id):
				hints.append(id)
				if hints.size() >= 8:
					break
		var msg := "Item inválido o mal escrito: %s (no existe en el juego)" % item_id
		if not hints.is_empty():
			msg += " | Quizás: " + ", ".join(hints)
		_log_console(msg)
		return
	if item_id.begins_with("pez_") and not _give_items.has(item_id):
		_log_console("Pez inválido: %s (usa Tab para ver los peces existentes)" % item_id)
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

func _cmd_time(parts: Array) -> void:
	var cycle := get_tree().get_first_node_in_group("day_night")
	if cycle == null:
		_log_console("No hay ciclo de día/noche.")
		return
	if parts.size() >= 3 and String(parts[1]).to_lower() == "set":
		var mode := String(parts[2]).to_lower()
		match mode:
			"day", "dia":
				cycle.set("_angle", 45.0)
				cycle.set("is_night", false)
			"night", "noche":
				cycle.set("_angle", 225.0)
				cycle.set("is_night", true)
			_:
				_log_console("Uso: /time set day|night")
				return
		if cycle.has_method("_update_rotation"):
			cycle._update_rotation()
		if cycle.has_method("_apply_environment_night"):
			cycle._apply_environment_night(bool(cycle.get("is_night")))
		_log_console("Hora cambiada a " + mode + ".")
		return
	if cycle.has_method("get_time_text"):
		_log_console("Hora actual: " + String(cycle.get_time_text()))
	else:
		_log_console("Hora desconocida.")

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
var _mount_prompt_label: Label = null

func _ready() -> void:
	# Registramos el HUD en un grupo para que el jugador lo encuentre.
	add_to_group("hud")
	# Permitir que el HUD funcione aunque el arbol este pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	# UI de inventario estilo Minecraft (36 slots + cursor flotante).
	inventory_ui = INVENTORY_UI_SCRIPT.new()
	inventory_ui.name = "InventoryUI"
	add_child(inventory_ui)
	inventory_ui.setup($HotbarPanel, hotbar_hbox, inventory_panel, $InventoryPanel/InventoryVBox)

	# Info de mundo (hora/terreno, semilla, red) en un VBox para evitar solapamiento.
	var info_box := VBoxContainer.new()
	info_box.name = "WorldInfoBox"
	info_box.position = Vector2(16, 268)
	info_box.size = Vector2(520, 120)
	info_box.add_theme_constant_override("separation", 2)
	add_child(info_box)

	# Reloj (hora y dia/noche)
	_clock_label = Label.new()
	_clock_label.name = "ClockLabel"
	_clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_child(_clock_label)
	_update_clock_label()

	# Mostrar semilla del mundo (util para compartir/reproducir).
	var seed_label := Label.new()
	seed_label.name = "SeedLabel"
	var net := get_node_or_null("/root/NetworkManager")
	var seed_value := 1337
	if net != null and "world_seed" in net:
		seed_value = int(net.world_seed)
	seed_label.text = "Semilla: %d" % seed_value
	info_box.add_child(seed_label)

	# Label de red (jugadores/ping/conexion).
	_net_label = Label.new()
	_net_label.name = "NetLabel"
	_net_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_net_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(_net_label)
	_update_net_label()
	# Prompt contextual de montura/desmontura (encima del centro de la pantalla).
	_mount_prompt_label = Label.new()
	_mount_prompt_label.name = "MountPromptLabel"
	_mount_prompt_label.anchors_preset = Control.PRESET_CENTER
	_mount_prompt_label.anchor_left = 0.5
	_mount_prompt_label.anchor_top = 0.5
	_mount_prompt_label.anchor_right = 0.5
	_mount_prompt_label.anchor_bottom = 0.5
	_mount_prompt_label.offset_left = -260.0
	_mount_prompt_label.offset_top = -96.0
	_mount_prompt_label.offset_right = 260.0
	_mount_prompt_label.offset_bottom = -64.0
	_mount_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mount_prompt_label.add_theme_font_size_override("font_size", 15)
	_mount_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6, 1.0))
	_mount_prompt_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_mount_prompt_label.add_theme_constant_override("outline_size", 4)
	_mount_prompt_label.visible = false
	add_child(_mount_prompt_label)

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
	# Prompt de montar/desmontar según cercanía a una montura válida.
	_update_mount_prompt()

# Muestra "E para montar" / "E para desmontar" cuando corresponde.
func _update_mount_prompt() -> void:
	if _mount_prompt_label == null:
		return
	var ms := get_node_or_null("/root/MountSystem")
	var player := get_tree().get_first_node_in_group("player")
	if ms == null or player == null or not bool(player.get("is_local_player")):
		_mount_prompt_label.visible = false
		return
	var prompt := String(ms.get_prompt(player))
	_mount_prompt_label.text = prompt
	_mount_prompt_label.visible = prompt != "" and not _console_open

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

	# Agrandar panel de pausa para que quepa el boton Opciones.
	pause_panel.offset_top = -115.0
	pause_panel.offset_bottom = 115.0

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
func _is_solo_mode() -> bool:
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and ("is_online" in net) and bool(net.is_online):
		return false
	return true

func _set_game_paused(paused: bool) -> void:
	# Solo pausar en modo solo.
	if paused and not _is_solo_mode():
		return
	get_tree().paused = paused

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if is_console_open():
				return
			# Si esta pausado, ESC cierra el menu.
			if is_pause_open():
				var opened := toggle_pause_menu()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return
			# Si no esta pausado, abrir pausa solo si no hay otros paneles abiertos.
			var inv := get_node_or_null("InventoryPanel")
			var craft := get_node_or_null("CraftingPanel")
			var build := get_node_or_null("BuildPanel")
			var camp := get_node_or_null("CampfirePanel")
			var fishing := get_node_or_null("FishingPanel")
			if inv != null and (inv as Control).visible:
				return
			if craft != null and (craft as Control).visible:
				return
			if build != null and (build as Control).visible:
				return
			if camp != null and (camp as Control).visible:
				return
			if fishing != null and (fishing as Control).visible:
				return
			var sb := get_tree().get_first_node_in_group("structure_builder")
			if sb != null and bool(sb.get("active")):
				return
			# Dejar que el player maneje primer ESC (cerrar inventario/modos),
			# pero si llega aqui sin estar pausado, abrir pausa.
			var opened := toggle_pause_menu()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()

func toggle_pause_menu() -> bool:
	if pause_panel == null:
		return false
	pause_panel.visible = not pause_panel.visible
	if not pause_panel.visible and _pause_options_panel != null:
		_pause_options_panel.visible = false
	_set_game_paused(pause_panel.visible)
	return pause_panel.visible

func is_pause_open() -> bool:
	return pause_panel != null and pause_panel.visible

func _on_pause_resume_pressed() -> void:
	if pause_panel != null:
		pause_panel.visible = false
	if _pause_options_panel != null:
		_pause_options_panel.visible = false
	_set_game_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_pause_menu_pressed() -> void:
	# Volver al menu de inicio.
	_set_game_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/StartMenu.tscn")

func _on_pause_quit_pressed() -> void:
	_set_game_paused(false)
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
func update_hotbar(_slots: Array, selected_index: int, _inventory: Dictionary) -> void:
	if inventory_ui == null:
		return
	inventory_ui.refresh_hotbar(selected_index)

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
	if inventory_ui == null:
		return false
	return inventory_ui.toggle()

func is_inventory_open() -> bool:
	return inventory_ui != null and inventory_ui.is_open()

# Actualiza la lista del inventario.
func get_hovered_inventory_item() -> String:
	if inventory_ui == null:
		return ""
	return inventory_ui.get_hovered_item_id()

func _set_hovered_inventory_item(item_id: String) -> void:
	_hovered_inventory_item = item_id

func update_inventory(_inventory: Dictionary, _hotbar_slots: Array) -> void:
	if inventory_ui == null:
		return
	inventory_ui.refresh()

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

# --- Efecto de daño en pantalla (flash rojo) ---
var _damage_overlay: ColorRect = null

func flash_damage() -> void:
	# Crear overlay si no existe.
	if _damage_overlay == null or not is_instance_valid(_damage_overlay):
		_damage_overlay = ColorRect.new()
		_damage_overlay.name = "DamageOverlay"
		_damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_damage_overlay.color = Color(1.0, 0.0, 0.0, 0.0)
		add_child(_damage_overlay)
	# Flash rojo suave.
	_damage_overlay.color = Color(0.9, 0.1, 0.1, 0.35)
	var tw := create_tween()
	tw.tween_property(_damage_overlay, "color:a", 0.0, 0.35)
