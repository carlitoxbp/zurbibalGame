extends StaticBody3D
# Cuerpo destructible genérico (rocas/troncos/props con colisión).
# Reenvía daño al nodo padre si existe, o se destruye solo.

@export var max_health: float = 25.0
@export var drop_item: String = ""
@export var drop_amount: int = 1
@export var is_wood: bool = false

var health: float = 25.0

func _ready() -> void:
	health = max_health
	if is_wood:
		add_to_group("tree_node")
	add_to_group("destructible")

func take_damage(amount: float, attacker: Node = null) -> void:
	health -= amount
	# Feedback visual en el padre.
	var target := get_parent()
	if target != null and target is Node3D:
		var t := target as Node3D
		t.scale = Vector3(0.95, 0.95, 0.95)
		var tw := t.create_tween()
		tw.tween_property(t, "scale", Vector3.ONE, 0.08)
	if health > 0.0:
		return
	if drop_item != "" and attacker != null and attacker.has_method("add_item"):
		attacker.add_item(drop_item, drop_amount)
		if attacker.has_method("_show_message"):
			attacker._show_message("Obtuviste %s x%d" % [ItemDatabase.get_item_name(drop_item), drop_amount])
	var p := get_parent()
	if p != null:
		p.queue_free()
	else:
		queue_free()
