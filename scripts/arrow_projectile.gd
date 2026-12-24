extends Area3D
# Flecha/proyectil del arco.
# - Daña mobs (enemigos/animales).
# - Se clava en objetos/suelo y se puede recoger.

@export var speed: float = 20.0
@export var damage: float = 12.0
@export var life_time: float = 8.0
@export var gravity_force: float = 4.0

var direction: Vector3 = Vector3.FORWARD
var velocity: Vector3 = Vector3.ZERO
var _life: float = 0.0
var shooter: Node = null

var _stuck: bool = false
var _pickup_enabled: bool = false

func _ready() -> void:
	_life = life_time
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)

	var used_model := false
	var model_path := "res://assets/Medieval Weapons Pack by Quaternius/FBX/Arrow.fbx"
	if ResourceLoader.exists(model_path):
		var scene: PackedScene = load(model_path)
		if scene != null:
			var model := scene.instantiate()
			model.name = "ArrowModel"
			add_child(model)
			# Ajuste de orientación del modelo.
			model.rotation_degrees = Vector3(0, 180, 0)
			model.scale = Vector3(1.0, 1.0, 1.0)
			used_model = true

	if not used_model:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.05, 0.8)
		mesh.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.7, 0.55, 0.25)
		mesh.material_override = mat
		add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.2, 0.2, 0.9)
	col.shape = shape
	add_child(col)

func setup(dir: Vector3, spd: float, dmg: float, shooter_node: Node = null) -> void:
	direction = dir.normalized()
	speed = spd
	damage = dmg
	shooter = shooter_node
	velocity = direction * speed
	# Orientar flecha.
	if direction.length() > 0.001:
		look_at(global_position + direction, Vector3.UP)

func _physics_process(delta: float) -> void:
	if _stuck:
		# Recoger por proximidad.
		if _pickup_enabled:
			var player := get_tree().get_first_node_in_group("player")
			if player != null and player is Node3D:
				if global_position.distance_to((player as Node3D).global_position) < 1.5:
					if player.has_method("add_item"):
						player.add_item("flecha", 1)
						if player.has_method("_show_message"):
							player._show_message("Recogiste una flecha")
					queue_free()
		return

	_life -= delta
	if _life <= 0.0:
		queue_free()
		return

	# Caída leve.
	velocity.y -= gravity_force * delta
	global_position += velocity * delta
	if velocity.length() > 0.001:
		look_at(global_position + velocity.normalized(), Vector3.UP)

	# Si cae muy bajo, clavar/desaparecer suave.
	if global_position.y < -10.0:
		queue_free()

func _on_body_entered(body: Node) -> void:
	var shooter_valid := shooter != null and is_instance_valid(shooter)
	if body == null or (shooter_valid and body == shooter):
		return
	if _stuck:
		_try_pickup(body)
		return

	# No golpear al jugador que disparó.
	if body.is_in_group("player") and shooter_valid and shooter.is_in_group("player"):
		return

	# Solo dañar mobs (enemigos/animales). No dañar minerales/arboles/rocas.
	var is_enemy := body.is_in_group("enemy")
	var is_animal := body.is_in_group("animal")
	if is_enemy or is_animal:
		if body.has_method("take_damage"):
			var attacker: Node = shooter if shooter_valid else null
			body.take_damage(damage, attacker)
		queue_free()
		return

	# Ignorar pickups/zonas.
	if body is Area3D:
		return

	# Cualquier sólido (terreno, bloques, rocas, etc.): clavarse.
	if body is StaticBody3D or body is CSGShape3D or body is CharacterBody3D:
		# Si por algún motivo es un mob CharacterBody3D sin grupo, no dañarlo aquí.
		_stick_to_surface()

func _stick_to_surface() -> void:
	if _stuck:
		return
	_stuck = true
	velocity = Vector3.ZERO
	# Hacerla recogible.
	_pickup_enabled = true
	# Aumentar un poco área para recoger.
	for child in get_children():
		if child is CollisionShape3D:
			var shape = (child as CollisionShape3D).shape
			if shape is BoxShape3D:
				var dup = shape.duplicate()
				dup.size = Vector3(0.8, 0.8, 1.2)
				(child as CollisionShape3D).shape = dup
	# Que no se quede para siempre.
	var t := get_tree().create_timer(45.0)
	t.timeout.connect(func():
		if is_instance_valid(self):
			queue_free()
	)

func _try_pickup(body: Node) -> void:
	if not _pickup_enabled:
		return
	if body == null or not body.is_in_group("player"):
		return
	if body.has_method("add_item"):
		body.add_item("flecha", 1)
		if body.has_method("_show_message"):
			body._show_message("Recogiste una flecha")
	queue_free()
