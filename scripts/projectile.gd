extends Area3D
# Proyectil simple (flecha del esqueleto).
# Se mueve en linea recta, dana al jugador y desaparece al chocar.
# Si se clava en algo solido, queda clavada y desaparece tras 1 minuto.

@export var speed: float = 14.0
@export var lifetime: float = 4.0
@export var stuck_despawn_seconds: float = 60.0

var direction: Vector3 = Vector3.FORWARD
var damage: float = 8.0
var shooter: Node = null

var _stuck: bool = false
var _stuck_timer: float = 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _stuck:
		_stuck_timer -= delta
		if _stuck_timer <= 0.0:
			queue_free()
		return

	# Mover proyectil.
	global_position += direction * speed * delta

	# Tiempo de vida en vuelo.
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

# Configura el proyectil al dispararse.
func setup(start_pos: Vector3, dir: Vector3, dmg: float, shooter_node: Node) -> void:
	global_position = start_pos
	direction = dir.normalized()
	damage = dmg
	shooter = shooter_node
	# Orientar el proyectil en la direccion de vuelo.
	if direction.length() > 0.001:
		look_at(global_position + direction, Vector3.UP)

func _on_body_entered(body: Node) -> void:
	if body == null or _stuck:
		return
	# No golpea al que disparo.
	if body == shooter:
		return
	# Dana al jugador.
	if body.is_in_group("player") and body.has_method("apply_damage"):
		body.apply_damage(damage)
		queue_free()
		return
	# Si golpea terreno u otro cuerpo solido, se clava y desaparece luego.
	if body is StaticBody3D or body is CharacterBody3D:
		_stick_to_surface()

func _stick_to_surface() -> void:
	_stuck = true
	_stuck_timer = stuck_despawn_seconds
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	# Detener movimiento (ya no se mueve en _physics_process).
