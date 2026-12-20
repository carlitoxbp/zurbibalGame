extends Node3D
# Fogata: permite cocinar carne cruda y peces.
# El jugador interactúa con clic derecho estando cerca.

func _ready() -> void:
	# Registramos en grupo para que el jugador la detecte.
	add_to_group("campfire")
	# Ajustamos la fogata a la altura del terreno.
	call_deferred("_snap_to_ground")

# Interacción llamada por el jugador.
func interact(player: Node) -> void:
	if player == null:
		return
	if not player.has_method("get_item_count") or not player.has_method("add_item"):
		return

	# Prioridad: cocinar carne cruda si existe.
	var raw_count: int = player.get_item_count("carne_cruda")
	if raw_count > 0:
		player.add_item("carne_cruda", -1)
		player.add_item("carne_cocida", 1)
		if player.has_method("_show_message"):
			player._show_message("Cocinaste carne cruda -> carne cocida")
		return

	# Si no hay carne cruda, intentamos cocinar un pez crudo.
	var fish_key := _find_raw_fish(player)
	if fish_key != "":
		var cooked_key := fish_key + "_cocido"
		player.add_item(fish_key, -1)
		player.add_item(cooked_key, 1)
		# Copiamos info del pez para el item cocido.
		if player.has_method("register_fish_info") and "fish_info" in player:
			var info: Dictionary = player.fish_info.get(fish_key, {}).duplicate()
			if not info.is_empty():
				info["name"] = String(info.get("name", "Pez")) + " cocido"
				info["food"] = float(info.get("food", 10.0)) + 10.0
				player.register_fish_info(cooked_key, info)
		if player.has_method("_show_message"):
			var fish_name := fish_key
			if "fish_info" in player and player.fish_info.has(cooked_key):
				fish_name = String(player.fish_info[cooked_key].get("name", fish_key))
			player._show_message("Cocinaste %s" % fish_name)
		return

	if player.has_method("_show_message"):
		player._show_message("Necesitas carne cruda o un pez para cocinar")

# Busca un pez crudo en el inventario del jugador.
func _find_raw_fish(player: Node) -> String:
	if not ("inventory" in player):
		return ""
	var inv: Dictionary = player.inventory
	for key in inv.keys():
		var k := String(key)
		if k.begins_with("pez_") and not k.ends_with("_cocido") and int(inv[key]) > 0:
			return k
	return ""

# Coloca la fogata sobre la superficie del terreno.
func _snap_to_ground() -> void:
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return
	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return
	var wx: int = int(floor(global_position.x))
	var wz: int = int(floor(global_position.z))
	var surface_y: int = gen.get_height(wx, wz)
	global_position.y = float(surface_y)
