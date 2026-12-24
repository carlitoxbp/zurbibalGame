extends Node
# Sistema de pesca.
# Flujo: lanzar anzuelo -> esperar mordida (2-6s) -> minijuego de barra -> capturar/fallar.
# Se integra con el jugador, HUD y biomas.

enum State {
	IDLE,
	CASTING,
	WAITING,
	BITE,
}

var state: int = State.IDLE
var _player: Node3D = null
var _bobber: Node3D = null
var _rod_model: Node3D = null
var _wait_timer: float = 0.0
var _bite_timer: float = 0.0
var _bite_window: float = 2.2

# Minijuego de barra.
var _cursor_pos: float = 0.0
var _cursor_dir: float = 1.0
var _cursor_speed: float = 1.4
var _target_start: float = 0.45
var _target_end: float = 0.60

# Pez pendiente de capturar.
var _pending_fish: Dictionary = {}
var _baited: bool = false

func _ready() -> void:
	add_to_group("fishing_system")

func _process(delta: float) -> void:
	# Si el jugador desaparece o se aleja mucho, cancelar pesca.
	if state != State.IDLE:
		if _player == null or not is_instance_valid(_player):
			cancel_fishing()
			return
		if _bobber != null and is_instance_valid(_bobber):
			if _player.global_position.distance_to(_bobber.global_position) > 30.0:
				cancel_fishing("Te alejaste demasiado.")
				return

	match state:
		State.CASTING:
			_update_casting()
		State.WAITING:
			_update_waiting(delta)
		State.BITE:
			_update_bite(delta)
		_:
			pass

# Inicia la pesca desde el jugador.
func start_fishing(player: Node3D) -> void:
	if state != State.IDLE:
		# Si ya está pescando, cancelar.
		cancel_fishing("Pesca cancelada.")
		return
	if player == null:
		return

	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		_show_message("No se pudo iniciar la pesca.")
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		_show_message("No se pudo iniciar la pesca.")
		return

	# Comprobamos que el jugador esté apuntando a agua.
	var camera := player.get_node_or_null("Camera3D")
	if camera == null:
		return
	var origin: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var hit := _raycast_water(origin, dir, 18.0, gen)
	if hit.is_empty():
		_show_message("Apunta al agua para pescar.")
		return

	_player = player
	_baited = false
	# Usar cebo si el jugador tiene.
	if player.has_method("get_item_count") and player.get_item_count("cebo") > 0 and player.has_method("add_item"):
		player.add_item("cebo", -1)
		_baited = true
		_show_message("Pusiste cebo en la caña...")
	_spawn_bobber(origin + dir * 0.8, dir)
	state = State.CASTING
	if not _baited:
		_show_message("Lanzando anzuelo...")
	else:
		_show_message("Lanzando anzuelo con cebo...")

# Crea y lanza el bobber.
func _spawn_bobber(start_pos: Vector3, dir: Vector3) -> void:
	_cleanup_bobber()
	var scene: PackedScene = load("res://scenes/Bobber.tscn")
	if scene == null:
		return
	_bobber = scene.instantiate()
	get_tree().current_scene.add_child(_bobber)
	if _bobber.has_signal("landed_in_water"):
		_bobber.connect("landed_in_water", Callable(self, "_on_bobber_water"))
	if _bobber.has_signal("landed_on_ground"):
		_bobber.connect("landed_on_ground", Callable(self, "_on_bobber_ground"))
	if _bobber.has_method("launch"):
		_bobber.launch(start_pos, dir, 7.5)

func _spawn_rod_model() -> void:
	_cleanup_rod_model()
	if _player == null or not is_instance_valid(_player):
		return
	var cam := _player.get_node_or_null("Camera3D")
	if cam == null:
		return
	var path := "res://assets/FreshwaterAngler_LowPoly_v1.0/exports/glb/SM_Gear_FishingRod.glb"
	if not ResourceLoader.exists(path):
		return
	var scene: PackedScene = load(path)
	if scene == null:
		return
	_rod_model = scene.instantiate()
	_rod_model.name = "FishingRodModel"
	cam.add_child(_rod_model)
	# Posición/rotación aproximada en primera persona.
	_rod_model.position = Vector3(0.35, -0.35, -0.7)
	_rod_model.rotation_degrees = Vector3(-20, 180, 0)
	_rod_model.scale = Vector3(0.8, 0.8, 0.8)

func _cleanup_rod_model() -> void:
	if _rod_model != null and is_instance_valid(_rod_model):
		_rod_model.queue_free()
	_rod_model = null

# Actualiza estado de lanzamiento.
func _update_casting() -> void:
	# Esperamos señales del bobber; si desapareció, fallamos.
	if _bobber == null or not is_instance_valid(_bobber):
		# Si ya no hay bobber pero no cambiamos a WAITING/BITE, fue fallo.
		if state == State.CASTING:
			cancel_fishing("El anzuelo no llegó al agua.")

# Bobber cayó al agua.
func _on_bobber_water(_pos: Vector3) -> void:
	if state != State.CASTING:
		return
	# Efecto de salpicadura al caer la caña/anzuelo al agua.
	var vfx := get_node_or_null("/root/VFX")
	if vfx != null and vfx.has_method("spawn_fishing_cast"):
		vfx.spawn_fishing_cast(_pos)
	state = State.WAITING
	# Con cebo muerden más rápido.
	if _baited:
		_wait_timer = randf_range(0.8, 2.5)
		_show_message("El cebo atrae peces... esperando mordida...")
	else:
		_wait_timer = randf_range(2.0, 6.0)
		_show_message("Esperando mordida...")

# Bobber cayó al suelo.
func _on_bobber_ground(_pos: Vector3) -> void:
	if state == State.CASTING:
		cancel_fishing("El anzuelo no cayó en el agua.")

# Espera aleatoria hasta la mordida.
func _update_waiting(delta: float) -> void:
	_wait_timer -= delta
	# Pequeño movimiento del anzuelo para dar vida a la espera.
	if _bobber != null and is_instance_valid(_bobber):
		_bobber.position.y += sin(Time.get_ticks_msec() * 0.005) * delta * 0.15
	if _wait_timer <= 0.0:
		_start_bite()

# Inicia el minijuego de mordida.
func _start_bite() -> void:
	state = State.BITE
	_bite_timer = _bite_window
	_cursor_pos = 0.0
	_cursor_dir = 1.0
	_cursor_speed = randf_range(1.2, 1.9)

	# Zona verde aleatoria.
	var zone_size: float = randf_range(0.14, 0.22)
	_target_start = randf_range(0.1, 0.9 - zone_size)
	_target_end = _target_start + zone_size

	# Elegimos pez según bioma.
	_pending_fish = _pick_fish_for_player()

	# Indicador visual claro de mordida: hundimos un poco el anzuelo.
	if _bobber != null and is_instance_valid(_bobber):
		_bobber.position.y -= 0.25
		_bobber.scale = Vector3(1.4, 1.4, 1.4)

	_show_message("¡¡Mordida!! Pulsa clic izquierdo en la zona verde")
	_play_bite_sound()
	_update_hud_minigame("¡¡MORDIDA!! Pulsa clic izquierdo en la zona verde")

# Actualiza el minijuego de pesca.
func _update_bite(delta: float) -> void:
	_bite_timer -= delta

	# Mover cursor de lado a lado.
	_cursor_pos += _cursor_dir * _cursor_speed * delta
	if _cursor_pos >= 1.0:
		_cursor_pos = 1.0
		_cursor_dir = -1.0
	elif _cursor_pos <= 0.0:
		_cursor_pos = 0.0
		_cursor_dir = 1.0

	_update_hud_minigame("¡Mordida! Pulsa clic izquierdo en la zona verde (%.1fs)" % maxf(_bite_timer, 0.0))

	# Si se acaba el tiempo, el pez escapa.
	if _bite_timer <= 0.0:
		_fail_capture("El pez se escapó.")

# Intenta capturar (llamado por el jugador con clic izquierdo).
func try_reel() -> bool:
	if state != State.BITE:
		return false

	# Comprobamos si el cursor está en la zona verde.
	if _cursor_pos >= _target_start and _cursor_pos <= _target_end:
		_capture_fish()
	else:
		_fail_capture("Fallaste el momento. El pez se escapó.")
	return true

# Captura exitosa.
func _capture_fish() -> void:
	var fish: Dictionary = _pending_fish
	var fish_name: String = String(fish.get("name", "Pez"))
	var rarity: String = String(fish.get("rarity", "comun"))
	var item_id: String = "pez_%s" % String(fish.get("id", "comun"))

	if _player != null and _player.has_method("add_item"):
		_player.add_item(item_id, 1, {"fish": fish.duplicate(true)})
		# Guardamos metadatos del pez en el jugador para HUD/cocina.
		if _player.has_method("register_fish_info"):
			_player.register_fish_info(item_id, fish)

	_show_message("¡Capturaste %s (%s)!" % [fish_name, rarity], 3.0)
	_show_fish_popup(fish)
	_end_fishing()

# Fallo de captura.
func _fail_capture(reason: String) -> void:
	_show_message(reason)
	_end_fishing()

# Cancela la pesca.
func cancel_fishing(reason: String = "") -> void:
	if reason != "":
		_show_message(reason)
	_end_fishing()

# Termina el estado de pesca y limpia.
func _end_fishing() -> void:
	state = State.IDLE
	_pending_fish = {}
	_baited = false
	_hide_fishing_minigame()
	_cleanup_bobber()

# Limpia el bobber.
func _cleanup_bobber() -> void:
	if _bobber != null and is_instance_valid(_bobber):
		_bobber.queue_free()
	_bobber = null

# Elige un pez según el bioma donde está el jugador.
func _pick_fish_for_player() -> Dictionary:
	var biome_id: int = WorldGenerator.Biome.PRADERA
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager != null and chunk_manager.has_method("get_generator") and _player != null:
		var gen: WorldGenerator = chunk_manager.get_generator()
		if gen != null:
			var wx: int = int(floor(_player.global_position.x))
			var wz: int = int(floor(_player.global_position.z))
			biome_id = gen.get_biome(wx, wz)
	return FishData.get_random_fish(biome_id)

# Raycast manual por bloques para encontrar agua en la línea de visión.
func _raycast_water(origin: Vector3, dir: Vector3, max_dist: float, gen: WorldGenerator) -> Dictionary:
	var step: float = 0.5
	var t: float = 0.0
	while t <= max_dist:
		var p := origin + dir * t
		var wx: int = int(floor(p.x))
		var wy: int = int(floor(p.y))
		var wz: int = int(floor(p.z))
		var block: int = gen.get_block_world(wx, wy, wz)
		if block == BlockTypes.AGUA:
			return {"position": p, "block": block}
		if BlockTypes.is_solid(block):
			return {}
		t += step
	return {}

# Muestra mensaje en HUD.
func _show_message(text: String, duration: float = 2.5) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message(text, duration)

# Actualiza HUD del minijuego.
func _update_hud_minigame(status_text: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("update_fishing_minigame"):
		hud.update_fishing_minigame(_cursor_pos, _target_start, _target_end, status_text)

# Oculta panel de minijuego.
func _hide_fishing_minigame() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_fishing_minigame"):
		hud.show_fishing_minigame(false)

# Muestra popup de pez capturado en UI.
func _show_fish_popup(fish: Dictionary) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null:
		return
	var fish_name: String = String(fish.get("name", "Pez"))
	var rarity: String = String(fish.get("rarity", "comun"))
	var food: float = float(fish.get("food", 0.0))
	var material: String = String(fish.get("material", ""))
	var text := "Capturado: %s [%s] | Comida: +%.0f" % [fish_name, rarity, food]
	if material != "":
		text += " | Material: %s" % material
	if hud.has_method("update_info"):
		# Mostramos también como mensaje destacado.
		pass
	if hud.has_method("show_message"):
		hud.show_message(text, 4.0)

# Indica si hay un minijuego de pesca activo.
func is_bite_active() -> bool:
	return state == State.BITE

# Indica si el sistema está ocupado pescando.
func is_busy() -> bool:
	return state != State.IDLE

func get_bobber_position() -> Vector3:
	if _bobber != null and is_instance_valid(_bobber):
		return _bobber.global_position
	return Vector3.INF

func is_baited_active() -> bool:
	return _baited and state != State.IDLE and _bobber != null and is_instance_valid(_bobber)


# Reproduce un sonido simple de mordida (beep generado por c?digo).
func _play_bite_sound() -> void:
	# Generamos un beep corto en memoria (WAV 8-bit mono).
	var sample_rate: int = 22050
	var duration: float = 0.18
	var sample_count: int = int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count)
	for i in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var freq: float = 880.0 if i < sample_count / 2 else 660.0
		var value: float = sin(TAU * freq * t)
		# Atenuaci?n simple.
		var env: float = 1.0 - (float(i) / float(sample_count))
		var sample: int = int(clampf((value * env * 0.5 + 0.5) * 255.0, 0.0, 255.0))
		data[i] = sample

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data

	var player_audio := AudioStreamPlayer.new()
	player_audio.stream = stream
	player_audio.volume_db = -6.0
	add_child(player_audio)
	player_audio.play()
	# Liberar el reproductor al terminar.
	player_audio.finished.connect(func() -> void:
		if is_instance_valid(player_audio):
			player_audio.queue_free()
	)
