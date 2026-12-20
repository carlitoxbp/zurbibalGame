extends Node3D
# Spawner simple de jugadores para singleplayer y multiplayer ENet.
# El servidor crea un jugador por peer; MultiplayerSpawner replica en clientes.

@export var player_scene: PackedScene

func _ready() -> void:
	# Configurar MultiplayerSpawner.
	var spawner := get_node_or_null("MultiplayerSpawner")
	if spawner != null and spawner is MultiplayerSpawner:
		var scene_path := "res://scenes/Player.tscn"
		if spawner.get_spawnable_scene_count() == 0:
			spawner.add_spawnable_scene(scene_path)
		spawner.spawn_path = get_path()

	var net := get_node_or_null("/root/NetworkManager")
	if net == null or not net.is_online:
		_spawn_player(1)
		return

	if multiplayer.is_server():
		_spawn_player(1)
		for id in multiplayer.get_peers():
			_spawn_player(id)
		if not multiplayer.peer_connected.is_connected(_on_peer_connected):
			multiplayer.peer_connected.connect(_on_peer_connected)
		if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# Esperar un poco para que el cliente cargue escena.
		await get_tree().create_timer(0.5).timeout
		_spawn_player(id)

func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var node_name := str(id)
	var n := get_node_or_null(node_name)
	if n != null:
		n.queue_free()

func _spawn_player(peer_id: int) -> void:
	if player_scene == null:
		player_scene = load("res://scenes/Player.tscn")
	if player_scene == null:
		return
	var node_name := str(peer_id)
	if get_node_or_null(node_name) != null:
		return
	var player := player_scene.instantiate()
	player.name = node_name
	# Posición inicial simple (separar un poco por id).
	var offset := float((peer_id % 4) * 2)
	player.position = Vector3(8 + offset, 40, 8 + offset)
	add_child(player, true)
	# Configurar autoridad y datos.
	player.set_multiplayer_authority(peer_id)
	if player.has_method("setup_network_player"):
		player.call_deferred("setup_network_player", peer_id)
