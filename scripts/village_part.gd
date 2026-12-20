extends Node3D
# Plantilla/pieza de aldea (prefab).
# Define tamaño, conectores y metadatos para el generador Jigsaw.

@export var size: Vector3 = Vector3(6, 4, 6) # AABB local aproximado
@export var beds: int = 0
@export var role: String = "ninguno" # herrero|carpintero|granjero|aldeano|ninguno
@export var requiere_plano: bool = true
@export var part_type: String = "house" # center|house|path|workshop

# Devuelve conectores (Marker3D) con metadata:
# - connector_dir: Vector3 (dirección local, se rota con la pieza)
# - connector_type: String ("path" o "house")
func get_connectors() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in get_tree().get_nodes_in_group("village_connector"):
		if c is Node3D and is_ancestor_of(c):
			out.append(c)
	# Fallback por nombre/estructura si no están en grupo aún.
	if out.is_empty():
		for c in find_children("*", "Marker3D", true, false):
			if c.has_meta("connector_type") or c.has_meta("connector_dir"):
				out.append(c)
	return out

func get_spawn_points() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in find_children("*", "Marker3D", true, false):
		if String(c.name).to_lower().begins_with("npcspawn") or c.is_in_group("npc_spawn_point"):
			out.append(c)
	return out

# AABB global aproximado para validación de solapamiento.
func get_global_aabb() -> AABB:
	var half := size * 0.5
	var local_aabb := AABB(-half + Vector3(0, size.y * 0.5, 0), size)
	# Aproximación axis-aligned usando esquinas rotadas.
	var corners := [
		local_aabb.position,
		local_aabb.position + Vector3(local_aabb.size.x, 0, 0),
		local_aabb.position + Vector3(0, local_aabb.size.y, 0),
		local_aabb.position + Vector3(0, 0, local_aabb.size.z),
		local_aabb.position + Vector3(local_aabb.size.x, local_aabb.size.y, 0),
		local_aabb.position + Vector3(local_aabb.size.x, 0, local_aabb.size.z),
		local_aabb.position + Vector3(0, local_aabb.size.y, local_aabb.size.z),
		local_aabb.position + local_aabb.size,
	]
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	for p in corners:
		var wp: Vector3 = global_transform * p
		min_v = min_v.min(wp)
		max_v = max_v.max(wp)
	return AABB(min_v, max_v - min_v)
