extends Node
# Sistema de efectos visuales simples (VFX) para Zurbibal.
# Genera partículas/efectos 3D en tiempo de ejecución (sin assets externos).
# Se usa como autoload "VFX" para poder llamarlo desde cualquier script.

# Crea un nodo de partículas CPU de un solo disparo y lo autodestruye.
func _spawn_one_shot(parent: Node, particles: CPUParticles3D, lifetime: float) -> void:
	parent.add_child(particles)
	particles.emitting = true
	# Autodestruir cuando termine.
	var timer := get_tree().create_timer(lifetime + 0.1)
	timer.timeout.connect(func():
		if is_instance_valid(particles):
			particles.queue_free()
	)

func _get_scene_root() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root

# Efecto de daño (golpe) en una posición del mundo.
# color: color principal de las partículas (rojo para jugador/mobs).
func spawn_damage(pos: Vector3, color: Color = Color(0.9, 0.2, 0.2, 1.0)) -> void:
	var p := CPUParticles3D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.35
	p.explosiveness = 0.9
	p.randomness = 0.4
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -8.0, 0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.18
	p.color = color
	# Mesh pequeño para cada partícula.
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	_spawn_one_shot(_get_scene_root(), p, p.lifetime)

# Efecto de muerte/desaparición (poof) en una posición.
func spawn_death(pos: Vector3, color: Color = Color(0.8, 0.8, 0.8, 1.0)) -> void:
	var p := CPUParticles3D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.randomness = 0.6
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -2.0, 0)
	p.scale_amount_min = 0.1
	p.scale_amount_max = 0.28
	p.color = color
	var mesh := SphereMesh.new()
	mesh.radius = 0.15
	mesh.height = 0.3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	_spawn_one_shot(_get_scene_root(), p, p.lifetime)

# Efecto de salpicadura al lanzar la caña en el agua.
func spawn_fishing_cast(pos: Vector3) -> void:
	# Salpicadura hacia arriba.
	var p := CPUParticles3D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.5
	p.explosiveness = 0.95
	p.randomness = 0.5
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.14
	p.color = Color(0.7, 0.9, 1.0, 0.9)
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.9, 1.0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.8, 1.0)
	mat.emission_energy_multiplier = 0.4
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	_spawn_one_shot(_get_scene_root(), p, p.lifetime)
	# Anillo en la superficie (torus plano) que se expande y se desvanece.
	_spawn_water_ring(pos)

# Anillo de agua que se expande (para lanzamiento de caña / pisada en agua).
func _spawn_water_ring(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	ring.global_position = Vector3(pos.x, pos.y + 0.05, pos.z)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.15
	torus.outer_radius = 0.25
	torus.rings = 16
	torus.ring_segments = 16
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.95, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.3
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	_get_scene_root().add_child(ring)
	# Escalar hacia afuera y desvanecer.
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(2.2, 0.2, 2.2), 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.set_parallel(false)
	tw.tween_callback(func():
		if is_instance_valid(ring):
			ring.queue_free()
	)

# Rastro al caminar: "dirt" (polvo) o "water" (salpicadura).
func spawn_walk_trail(pos: Vector3, kind: String = "dirt") -> void:
	if kind == "water":
		_spawn_walk_water(pos)
	else:
		_spawn_walk_dirt(pos)

func _spawn_walk_dirt(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 4
	p.lifetime = 0.35
	p.explosiveness = 0.8
	p.randomness = 0.5
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 60.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, -2.0, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.12
	p.color = Color(0.55, 0.42, 0.28, 0.7)
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.42, 0.28, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	_spawn_one_shot(_get_scene_root(), p, p.lifetime)

func _spawn_walk_water(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.global_position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 5
	p.lifetime = 0.3
	p.explosiveness = 0.9
	p.randomness = 0.4
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 50.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.1
	p.color = Color(0.75, 0.9, 1.0, 0.8)
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.9, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.8, 1.0)
	mat.emission_energy_multiplier = 0.3
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	_spawn_one_shot(_get_scene_root(), p, p.lifetime)
