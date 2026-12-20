extends Area3D
# Bola de fuego del dragón.
# Viaja hacia una posición objetivo y daña al jugador si lo alcanza.

@export var speed: float = 14.0
@export var damage: float = 28.0
@export var life_time: float = 4.0

var direction: Vector3 = Vector3.FORWARD
var _life: float = 0.0

func _ready() -> void:
	_life = life_time
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)

	# Visual simple.
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.1, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.05)
	mat.emission_energy_multiplier = 2.5
	mesh.material_override = mat
	add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.8
	col.shape = shape
	add_child(col)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.2)
	light.light_energy = 2.0
	light.omni_range = 6.0
	add_child(light)

func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	global_position += direction * speed * delta

	# Si pasa cerca del jugador (por si no dispara body_entered).
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player is Node3D:
		if global_position.distance_to((player as Node3D).global_position + Vector3(0, 1.0, 0)) < 1.2:
			_hit_player(player)

func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	if body.is_in_group("player"):
		_hit_player(body)
		return
	# Choca con mundo/suelo.
	if body is StaticBody3D:
		queue_free()

func _hit_player(player: Node) -> void:
	if player != null and player.has_method("take_damage"):
		player.take_damage(damage)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("show_message"):
		hud.show_message("¡El dragón te quemó con fuego!", 1.5)
	queue_free()
