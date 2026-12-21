extends DirectionalLight3D
# Ciclo básico de día/noche.
# Rota la luz direccional para simular el paso del tiempo.
# Un ciclo completo dura "cycle_minutes" minutos.

# Duración del ciclo completo en minutos.
@export var cycle_minutes: float = 5.10

# Ángulo inicial en grados (elevación del sol).
@export var initial_angle_degrees: float = 45.0

# Permite desactivar el ciclo (dejar siempre de d?a para pruebas).
@export var cycle_enabled: bool = true

# Acumulador de rotación en grados.
var _angle: float = 0.0

# Indica si actualmente es de noche (sol bajo el horizonte).
var is_night: bool = false

func get_time_text() -> String:
	# Mapea el angulo del ciclo a una hora simple 24h.
	var a := fmod(_angle + 360.0, 360.0)
	# Ajuste para que amanecer/mediodia/tarde/noche sean razonables.
	var hour_float := fmod((a / 360.0) * 24.0 + 6.0, 24.0)
	var h := int(floor(hour_float)) % 24
	var m := int(floor(fmod(hour_float, 1.0) * 60.0))
	var period := "Noche" if is_night else "Dia"
	return "%02d:%02d (%s)" % [h, m, period]

# Señal emitida cuando cambia de día a noche o viceversa.
signal night_changed(is_night_now: bool)

func _ready() -> void:
	# A??adimos al grupo para que otros nodos consulten el estado del ciclo.
	add_to_group("day_night")
	# Aplicamos el ?ngulo inicial.
	_angle = initial_angle_degrees
	# Si el ciclo est? desactivado, forzamos un ?ngulo de d??a.
	if not cycle_enabled:
		_angle = -45.0
	_update_rotation()

func _process(delta: float) -> void:
	# Modo prueba: dejar siempre de d??a (sin costo por frame).
	if not cycle_enabled:
		return

	# Calculamos cu?ntos grados por segundo para completar 360?? en el tiempo configurado.
	var seconds_per_cycle: float = maxf(cycle_minutes * 60.0, 1.0)
	var degrees_per_second: float = 360.0 / seconds_per_cycle

	# Avanzamos el Angulo.
	_angle = fmod(_angle + degrees_per_second * delta, 360.0)
	_update_rotation()

# Aplica la rotación al sol (eje X) para simular amanecer/mediodía/atardecer/noche.
func _update_rotation() -> void:
	# Rotamos en X para el arco del sol y mantenemos una ligera inclinación en Y.
	rotation_degrees = Vector3(_angle, -30.0, 0.0)

	# Ajustamos energía según si el sol está sobre el horizonte (día) o bajo él (noche).
	var sun_dir := -global_transform.basis.z
	var was_night: bool = is_night
	if sun_dir.y > 0.0:
		# Sol sobre el horizonte: luz normal.
		light_energy = lerpf(0.0, 1.2, clampf(sun_dir.y, 0.0, 1.0))
		shadow_enabled = false
		is_night = false
	else:
		# Noche: luz muy tenue (luz de luna ambiente mínima) para dar tensión real.
		light_energy = 0.02
		shadow_enabled = false
		is_night = true

	# Ajustamos luz ambiental del entorno para reforzar la diferencia día/noche.
	_apply_environment_night(is_night)

	# Emitimos señal cuando cambia el estado.
	if was_night != is_night:
		night_changed.emit(is_night)

# Ajusta la luz ambiental del WorldEnvironment para que la noche se sienta oscura.
func _apply_environment_night(night: bool) -> void:
	var world_env := get_parent().get_node_or_null("WorldEnvironment")
	if world_env == null or not (world_env is WorldEnvironment):
		return
	var env: Environment = world_env.environment
	if env == null:
		return
	if night:
		env.ambient_light_energy = 0.05
		env.ambient_light_sky_contribution = 0.15
		env.ambient_light_color = Color(0.2, 0.25, 0.45, 1.0)
	else:
		env.ambient_light_energy = 0.35
		env.ambient_light_sky_contribution = 0.7
		env.ambient_light_color = Color(0.7, 0.75, 0.85, 1.0)
