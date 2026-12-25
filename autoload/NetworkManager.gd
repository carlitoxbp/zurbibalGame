extends Node
# Autoload de red (multijugador ENet).
# - Host/Join
# - Sala con código de 6 caracteres
# - Lista de jugadores
# - Semilla compartida del mundo

signal connection_succeeded
signal connection_failed
signal server_started
signal peer_list_changed
signal peer_connected(id: int)
signal peer_disconnected(id: int)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

var peer: ENetMultiplayerPeer = null
var is_online: bool = false
var is_host: bool = false
var last_error: String = ""

# Datos de sala/jugador.
var room_code: String = ""
var local_player_name: String = "Jugador"
var world_seed: int = 1337
var players: Dictionary = {} # peer_id -> {name, gender}

# Selección de personaje.
var selected_gender: String = "hombre" # "hombre" | "mujer"

# Control de carga: true = cargar save existente, false = partida nueva.
var load_saved_game: bool = false

# Semilla manual pendiente (0 = usar aleatoria al crear partida).
var manual_seed: int = 0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func get_player_model_path() -> String:
	if selected_gender == "mujer":
		return "res://assets/characterWoman/characterWoman.glb"
	return "res://assets/characterMen/characterMen.glb"

# Genera un código simple de 6 caracteres.
func _generate_room_code() -> String:
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var out := ""
	for i in range(6):
		out += chars[randi() % chars.length()]
	return out

# Convierte código a puerto (7777-9999 aprox) para demo local/LAN simple.
# (Para internet real se usaría matchmaking/relay; aquí mantenemos ENet directo por IP.)
func code_to_port(code: String) -> int:
	var c := code.strip_edges().to_upper()
	if c == "":
		return DEFAULT_PORT
	var hash := 0
	for i in range(c.length()):
		hash = int((hash * 31 + c.unicode_at(i)) % 2000)
	return 7777 + hash

func get_local_ip() -> String:
	var addresses := IP.get_local_addresses()
	for a in addresses:
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	for a in addresses:
		if a.find(":") == -1 and a != "127.0.0.1":
			return a
	return "127.0.0.1"

# API pedida.
func host_game(port: int = DEFAULT_PORT, max_players: int = MAX_CLIENTS) -> bool:
	return host_server(port, max_players)

func join_game(ip: String, port: int = DEFAULT_PORT) -> bool:
	return join_server(ip, port)

func disconnect_game() -> void:
	reset_network()

# Genera una semilla aleatoria para partida nueva.
func _generate_random_seed() -> int:
	# randi() da 32 bits; lo combinamos para mas variedad.
	var s := int((randi() << 16) ^ randi()) & 0x7fffffff
	if s == 0:
		s = 1
	return s

# Inicia servidor.
func host_server(port: int = DEFAULT_PORT, max_players: int = MAX_CLIENTS) -> bool:
	var prev_manual_seed := manual_seed
	var prev_load_saved := load_saved_game
	reset_network()
	manual_seed = prev_manual_seed
	load_saved_game = prev_load_saved
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_players)
	if err != OK:
		last_error = "No se pudo crear servidor (puerto %d)." % port
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = true
	last_error = ""
	room_code = _generate_room_code()
	# Usar semilla manual si existe; si no, aleatoria.
	var seed_to_use := manual_seed
	if seed_to_use == 0:
		seed_to_use = _generate_random_seed()
	world_seed = seed_to_use
	players.clear()
	_register_player(1, local_player_name, selected_gender)
	server_started.emit()
	peer_list_changed.emit()
	return true

# Conecta como cliente.
func join_server(ip: String, port: int = DEFAULT_PORT) -> bool:
	reset_network()
	world_seed = 0 # esperar semilla del host
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		last_error = "No se pudo conectar a %s:%d." % [ip, port]
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = false
	last_error = ""
	return true

# Cierra conexión.
func reset_network() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	peer = null
	is_online = false
	is_host = false
	players.clear()
	room_code = ""

func _register_player(id: int, pname: String, gender: String) -> void:
	players[id] = {"name": pname, "gender": gender}
	peer_list_changed.emit()

@rpc("any_peer", "reliable")
func register_player_rpc(pname: String, gender: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	_register_player(sender, pname, gender)
	# Si somos host, reenviar estado actual al nuevo.
	if multiplayer.is_server():
		rpc_id(sender, "receive_room_state_rpc", room_code, world_seed, players)
		# Notificar a todos la lista.
		rpc("receive_players_rpc", players)

@rpc("authority", "reliable")
func receive_room_state_rpc(code: String, seed_value: int, players_data: Dictionary) -> void:
	room_code = code
	world_seed = seed_value
	players = players_data.duplicate(true)
	peer_list_changed.emit()

@rpc("authority", "reliable")
func receive_players_rpc(players_data: Dictionary) -> void:
	players = players_data.duplicate(true)
	peer_list_changed.emit()

func _on_peer_connected(id: int) -> void:
	print("Peer conectado: ", id)
	peer_connected.emit(id)
	if multiplayer.is_server():
		# Esperar a que el cliente se registre por RPC.
		peer_list_changed.emit()

func _on_peer_disconnected(id: int) -> void:
	print("Peer desconectado: ", id)
	players.erase(id)
	peer_disconnected.emit(id)
	peer_list_changed.emit()
	if multiplayer.is_server():
		rpc("receive_players_rpc", players)

func _on_connected_to_server() -> void:
	# Registrar jugador local en el servidor.
	rpc_id(1, "register_player_rpc", local_player_name, selected_gender)
	connection_succeeded.emit()

func _on_connection_failed() -> void:
	last_error = "Falló la conexión al servidor."
	is_online = false
	is_host = false
	connection_failed.emit()

func _on_server_disconnected() -> void:
	last_error = "Servidor desconectado."
	reset_network()
	connection_failed.emit()
