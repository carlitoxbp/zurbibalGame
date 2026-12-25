extends DirectionalLight3D
# Ciclo dia/noche.
# Rota la luz direccional para simular el paso del tiempo y actualiza cielo/ambiente.

# Duracion del ciclo completo en minutos.
@export var cycle_minutes: float = 5.10

# Angulo inicial en grados (elevacion del sol).
@export var initial_angle_degrees: float = 45.0

# Permite desactivar el ciclo (dejar siempre de dia para pruebas).
@export var cycle_enabled: bool = true

# Acumulador de rotacion en grados.
var _angle: float = 0.0

# Indica si actualmente es de noche (sol bajo el horizonte).
var is_night: bool = false

# Material del shader de cielo (se crea en runtime).
var _sky_shader_mat: ShaderMaterial = null

signal night_changed(is_night_now: bool)

func get_time_text() -> String:
	# Mapea el angulo del ciclo a una hora simple 24h.
	var a := fmod(_angle + 360.0, 360.0)
	# Ajuste para que amanecer/mediodia/tarde/noche sean razonables.
	var hour_float := fmod((a / 360.0) * 24.0 + 6.0, 24.0)
	var h := int(floor(hour_float)) % 24
	var m := int(floor(fmod(hour_float, 1.0) * 60.0))
	var period := "Noche" if is_night else "Dia"
	return "%02d:%02d (%s)" % [h, m, period]

func _ready() -> void:
	add_to_group("day_night")
	_angle = initial_angle_degrees
	if not cycle_enabled:
		_angle = -45.0
	_setup_sky_shader()
	_update_rotation()

func _process(delta: float) -> void:
	if not cycle_enabled:
		# Igual actualizar cielo/ambiente por si se cambia en runtime.
		_update_rotation()
		return
	var seconds_per_cycle: float = maxf(cycle_minutes * 60.0, 1.0)
	var degrees_per_second: float = 360.0 / seconds_per_cycle
	_angle = fmod(_angle + degrees_per_second * delta, 360.0)
	_update_rotation()

# Aplica la rotacion al sol y actualiza ambiente/cielo.
func _update_rotation() -> void:
	rotation_degrees = Vector3(_angle, -30.0, 0.0)

	var sun_dir := -global_transform.basis.z
	var was_night: bool = is_night
	var sun_h := sun_dir.y

	# Factores suaves para transiciones.
	var day_factor := clampf(sun_h * 1.8, 0.0, 1.0)
	# Atardecer/amanecer: pico cerca del horizonte.
	var sunset_factor := clampf(1.0 - absf(sun_h) * 3.5, 0.0, 1.0) * clampf(sun_h + 0.15, 0.0, 1.0)
	sunset_factor = clampf(sunset_factor, 0.0, 1.0)

	if sun_h > 0.0:
		# Sol sobre el horizonte.
		light_energy = lerpf(0.0, 1.2, clampf(sun_h, 0.0, 1.0))
		light_color = Color(1.0, 0.96, 0.90).lerp(Color(1.0, 0.72, 0.45), sunset_factor)
		shadow_enabled = true
		is_night = false
	else:
		# Noche: luz de luna tenue (un poco mas clara para visibilidad).
		light_energy = 0.24
		light_color = Color(0.60, 0.70, 1.0, 1.0)
		shadow_enabled = false
		is_night = true

	_apply_environment(day_factor, sunset_factor, is_night)
	_apply_sky(day_factor, sunset_factor)

	if was_night != is_night:
		night_changed.emit(is_night)

# Configura shader de cielo en el WorldEnvironment (una vez).
func _setup_sky_shader() -> void:
	var world_env := _get_world_env()
	if world_env == null or world_env.environment == null:
		return
	var env: Environment = world_env.environment
	if env.sky == null:
		env.sky = Sky.new()
	var sky_shader := load("res://shaders/night_sky.gdshader") as Shader
	if sky_shader == null:
		return
	_sky_shader_mat = ShaderMaterial.new()
	_sky_shader_mat.shader = sky_shader
	env.sky.sky_material = _sky_shader_mat
	env.background_mode = Environment.BG_SKY

# Niebla activa en bosque y montana.
func _is_fog_biome() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return false
	var cm := get_tree().get_first_node_in_group("chunk_manager")
	if cm == null or not ("generator" in cm) or cm.generator == null:
		return false
	var gen = cm.generator
	var biome: int = int(gen.get_biome(int(floor(player.global_position.x)), int(floor(player.global_position.z))))
	return biome == WorldGenerator.Biome.BOSQUE or biome == WorldGenerator.Biome.MONTANA

func _get_world_env() -> WorldEnvironment:
	var n := get_parent().get_node_or_null("WorldEnvironment")
	if n is WorldEnvironment:
		return n as WorldEnvironment
	# Fallback por grupo/nombre.
	for node in get_tree().get_nodes_in_group("world_env"):
		if node is WorldEnvironment:
			return node as WorldEnvironment
	return null

# Ajusta ambiente (energia/color/fog) segun hora.
func _apply_environment(day_factor: float, sunset_factor: float, night: bool) -> void:
	var world_env := _get_world_env()
	if world_env == null:
		return
	var env: Environment = world_env.environment
	if env == null:
		return

	# Luz ambiental.
	var day_ambient := Color(0.72, 0.78, 0.90, 1.0)
	var sunset_ambient := Color(0.85, 0.55, 0.45, 1.0)
	var night_ambient := Color(0.28, 0.36, 0.58, 1.0)
	var amb := day_ambient.lerp(night_ambient, 1.0 - day_factor)
	amb = amb.lerp(sunset_ambient, sunset_factor * 0.5)
	env.ambient_light_color = amb
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = lerpf(0.28, 0.45, day_factor)
	env.ambient_light_sky_contribution = lerpf(0.45, 0.75, day_factor)
	env.background_energy_multiplier = lerpf(0.55, 1.0, day_factor)

	# Niebla: activa en bosque y montana (siempre), desactivada en otros biomas.
	var biome_fog := _is_fog_biome()
	env.fog_enabled = biome_fog
	if biome_fog:
		env.fog_light_color = Color(0.58, 0.72, 0.90).lerp(Color(0.08, 0.12, 0.20), 1.0 - day_factor)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.70, 0.40, 0.30), sunset_factor * 0.3)
		env.fog_density = lerpf(0.012, 0.020, 1.0 - day_factor)
		env.fog_sky_affect = 0.35

# Actualiza uniforms del shader de cielo.
func _apply_sky(day_factor: float, sunset_factor: float) -> void:
	if _sky_shader_mat == null:
		_setup_sky_shader()
	if _sky_shader_mat == null:
		return
	_sky_shader_mat.set_shader_parameter("day_factor", day_factor)
	_sky_shader_mat.set_shader_parameter("sunset_factor", sunset_factor)
	_sky_shader_mat.set_shader_parameter("star_intensity", lerpf(1.6, 0.0, day_factor))
	_sky_shader_mat.set_shader_parameter("moon_intensity", lerpf(0.9, 0.0, day_factor))
