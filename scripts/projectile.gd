extends Area3D
# Proyectil simple (flecha del esqueleto).
# Se mueve en línea recta, daña al jugador y desaparece al chocar.

@export var speed: float = 14.0
@export var lifetime: float = 4.0

var direction: Vector3 = Vector3.FORWARD
var damage: float = 8.0
var shooter: Node = null

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	# Mover proyectil.
	global_position += direction * speed * delta

	# Tiempo de vida.
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

# Configura el proyectil al dispararse.
func setup(start_pos: Vector3, dir: Vector3, dmg: float, shooter_node: Node) -> void:
	global_position = start_pos
	direction = dir.normalized()
	damage = dmg
	shooter = shooter_node
	# Orientar el proyectil en la dirección de vuelo.
	if direction.length() > 0.001:
		look_at(global_position + direction, Vector3.UP)

func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	# No golpea al que disparó.
	if body == shooter:
		return
	# Daña al jugador.
	if body.is_in_group("player") and body.has_method("apply_damage"):
		body.apply_damage(damage)
		queue_free()
		return
	# Si golpea terreno u otro cuerpo sólido, se destruye.
	if body is StaticBody3D or body is CharacterBody3D:
		queue_free()
