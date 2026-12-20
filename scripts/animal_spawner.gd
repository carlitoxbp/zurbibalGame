extends Node
# Genera animales salvajes por bioma alrededor del jugador.
# Biomas: lobo (bosque), cerdo/oveja/gallina/caballo (pradera).

@export var max_wild_animals: int = 7
@export var spawn_interval: float = 10.0
@export var min_distance: float = 10.0
@export var max_distance: float = 35.0

var _timer: float = 2.0

func _apply_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	max_wild_animals = int(gs.max_wild_animals)
	spawn_interval = float(gs.animal_spawn_interval)

func _process(delta: float) -> void:
	_apply_settings()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = spawn_interval

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if player == null or chunk_manager == null or not chunk_manager.has_method("get_generator"):
		return

	# Contar animales salvajes (no mascotas).
	var wild_count := 0
	for a in get_tree().get_nodes_in_group("animal"):
		if a != null and is_instance_valid(a) and not bool(a.get("is_tamed")):
			wild_count += 1
	if wild_count >= max_wild_animals:
		return

	var gen: WorldGenerator = chunk_manager.get_generator()
	if gen == null:
		return

	# Intentar spawnear un animal según bioma.
	for i in range(8):
		var angle := randf() * TAU
		var dist := randf_range(min_distance, max_distance)
		var wx := int(floor(player.global_position.x + cos(angle) * dist))
		var wz := int(floor(player.global_position.z + sin(angle) * dist))
		var biome: int = gen.get_biome(wx, wz)
		var surface_y: int = gen.get_height(wx, wz)

		var animal_type := _pick_animal_for_biome(biome, surface_y)
		if animal_type == "":
			continue

		# Acuáticos: spawnear dentro del agua.
		var spawn_y := float(surface_y + 1.0)
		if biome == WorldGenerator.Biome.OCEANO or surface_y < WorldGenerator.SEA_LEVEL - 1:
			spawn_y = float(WorldGenerator.SEA_LEVEL - 2)

		var pos := Vector3(float(wx) + 0.5, spawn_y, float(wz) + 0.5)
		_spawn_animal(animal_type, pos)
		return

# Elige un tipo de animal según bioma.
func _pick_animal_for_biome(biome: int, surface_y: int = 999) -> String:
	# Mar/Océano: solo animales acuáticos.
	if biome == WorldGenerator.Biome.OCEANO or surface_y < WorldGenerator.SEA_LEVEL - 1:
		var roll := randf()
		if roll < 0.30:
			return "pez"
		elif roll < 0.45:
			return "pez2"
		elif roll < 0.60:
			return "pez3"
		elif roll < 0.75:
			return "delfin"
		elif roll < 0.90:
			return "mantaraya"
		elif roll < 0.97:
			return "tiburon"
		else:
			return "ballena"

	match biome:
		WorldGenerator.Biome.BOSQUE:
			return "lobo"
		WorldGenerator.Biome.PRADERA:
			var roll := randf()
			if roll < 0.35:
				return "oveja"
			elif roll < 0.6:
				return "cerdo"
			elif roll < 0.85:
				return "gallina"
			else:
				return "caballo"
		_:
			# En otros biomas, ocasionalmente oveja/gallina.
			if randf() < 0.3:
				return "oveja"
			return ""

# Instancia un animal.
func _spawn_animal(animal_type: String, pos: Vector3) -> void:
	var scene: PackedScene = load("res://scenes/Animal.tscn")
	if scene == null:
		return
	var animal := scene.instantiate()
	animal.set("animal_type", animal_type)
	animal.global_position = pos
	get_tree().current_scene.add_child(animal)
