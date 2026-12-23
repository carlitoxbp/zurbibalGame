class_name InventorySystem
extends RefCounted
# Sistema de inventario estilo Minecraft: 36 slots (0-8 hotbar, 9-35 mochila).
# Cada slot es {item_id: String, cantidad: int, metadata: Dictionary}.
# Mantiene senales para sincronizar UI y multiplayer (ENet RPC en player.gd).

signal slot_changed(index: int, slot: Dictionary)
signal item_added(item_id: String, cantidad: int, metadata: Dictionary)
signal item_removed(item_id: String, cantidad: int)

const SLOT_COUNT := 36
const HOTBAR_SIZE := 9
const DEFAULT_MAX_STACK := 99

var slots: Array[Dictionary] = []

func _init() -> void:
	clear()

# Devuelve un slot vacio normalizado.
func _empty_slot() -> Dictionary:
	return {"item_id": "", "cantidad": 0, "metadata": {}}

# Reinicia los 36 slots.
func clear() -> void:
	slots.clear()
	for i in range(SLOT_COUNT):
		slots.append(_empty_slot())

# Tamanio maximo de stack (99 por defecto o definido en ItemDatabase).
func get_max_stack(item_id: String) -> int:
	return ItemDatabase.get_max_stack(item_id) if ItemDatabase.ITEMS.has(item_id) else DEFAULT_MAX_STACK

# Normaliza un slot entrante (evita datos corruptos de guardado/red).
func _normalize_slot(data: Variant) -> Dictionary:
	var result := _empty_slot()
	if typeof(data) != TYPE_DICTIONARY:
		return result
	var d: Dictionary = data
	var item_id := String(d.get("item_id", "")).strip_edges()
	if item_id == "":
		return result
	# Se permiten items dinamicos (peces, oro, diamante, etc.) ademas de ItemDatabase.
	var metadata: Dictionary = {}
	if typeof(d.get("metadata")) == TYPE_DICTIONARY:
		metadata = (d["metadata"] as Dictionary).duplicate(true)
	if ItemDatabase.get_durability(item_id) > 0 and not metadata.has("durabilidad"):
		metadata["durabilidad"] = ItemDatabase.get_durability(item_id)
		metadata["max_durabilidad"] = ItemDatabase.get_durability(item_id)
	var max_stack := get_max_stack(item_id)
	var cantidad := clampi(int(d.get("cantidad", 0)), 0, max_stack)
	if cantidad <= 0:
		return result
	result["item_id"] = item_id
	result["cantidad"] = cantidad
	result["metadata"] = metadata
	return result

# Devuelve una copia del slot en index (o vacio si fuera de rango).
func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return _empty_slot()
	return (slots[index] as Dictionary).duplicate(true)

# Asigna un slot exacto (usado por UI y RPC).
func set_slot(index: int, data: Dictionary) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	slots[index] = _normalize_slot(data)
	slot_changed.emit(index, get_slot(index))

# Comprueba si dos stacks pueden apilarse juntos.
func can_merge(dest: Dictionary, item_id: String, metadata: Dictionary) -> bool:
	if String(dest.get("item_id", "")) != item_id:
		return false
	var max_stack := get_max_stack(item_id)
	if max_stack <= 1:
		return false
	var dest_meta: Dictionary = dest.get("metadata", {})
	# La durabilidad es parte de la identidad del stack (para items sin apilado no aplica).
	if metadata.has("durabilidad") or dest_meta.has("durabilidad"):
		if int(dest_meta.get("durabilidad", 0)) != int(metadata.get("durabilidad", 0)):
			return false
	return true

# Primer slot compatible con espacio para el item, o primer slot vacio.
# Si item_id == "" busca unicamente un slot vacio.
func find_free_slot(item_id: String = "", metadata: Dictionary = {}) -> int:
	if item_id != "":
		var max_stack := get_max_stack(item_id)
		if max_stack > 1:
			for i in range(SLOT_COUNT):
				var s: Dictionary = slots[i]
				if int(s.get("cantidad", 0)) < max_stack and can_merge(s, item_id, metadata):
					return i
	for i in range(SLOT_COUNT):
		if String(slots[i].get("item_id", "")) == "":
			return i
	return -1

# Devuelve el primer slot que contiene item_id (o -1).
# Si se pasa metadata no vacia, exige coincidencia exacta.
func find_item(item_id: String, metadata: Dictionary = {}, start_index: int = 0) -> int:
	if item_id == "":
		return -1
	var from := clampi(start_index, 0, SLOT_COUNT - 1)
	for i in range(from, SLOT_COUNT):
		var s: Dictionary = slots[i]
		if String(s.get("item_id", "")) != item_id:
			continue
		if not metadata.is_empty():
			var sm: Dictionary = s.get("metadata", {})
			var match_meta := true
			for k in metadata.keys():
				if sm.get(k) != metadata[k]:
					match_meta = false
					break
			if not match_meta:
				continue
		return i
	return -1

# Cantidad total de un item en los 36 slots.
func count_item(item_id: String) -> int:
	if item_id == "":
		return 0
	var total := 0
	for s in slots:
		if String(s.get("item_id", "")) == item_id:
			total += int(s.get("cantidad", 0))
	return total

# Anade cantidad de item_id repartiendo en stacks existentes y slots libres.
# Devuelve el sobrante que no cupo.
func add_item(item_id: String, cantidad: int, metadata: Dictionary = {}) -> int:
	if item_id == "" or cantidad <= 0:
		return maxi(cantidad, 0)
	var meta := metadata.duplicate(true)
	var max_dur := ItemDatabase.get_durability(item_id)
	if max_dur > 0:
		if not meta.has("durabilidad"):
			meta["durabilidad"] = max_dur
		if not meta.has("max_durabilidad"):
			meta["max_durabilidad"] = max_dur
	var remaining := cantidad
	var max_stack := get_max_stack(item_id)
	var changed: Array[int] = []

	# Primero completar stacks compatibles.
	if max_stack > 1:
		for i in range(SLOT_COUNT):
			if remaining <= 0:
				break
			var s: Dictionary = slots[i]
			if int(s.get("cantidad", 0)) <= 0:
				continue
			if not can_merge(s, item_id, meta):
				continue
			var space := max_stack - int(s["cantidad"])
			var to_add := mini(space, remaining)
			if to_add <= 0:
				continue
			s["cantidad"] = int(s["cantidad"]) + to_add
			slots[i] = s
			remaining -= to_add
			if not changed.has(i):
				changed.append(i)

	# Luego usar slots vacios.
	for i in range(SLOT_COUNT):
		if remaining <= 0:
			break
		if String(slots[i].get("item_id", "")) != "":
			continue
		var to_add := mini(max_stack, remaining)
		var new_slot := _normalize_slot({"item_id": item_id, "cantidad": to_add, "metadata": meta})
		slots[i] = new_slot
		remaining -= to_add
		if not changed.has(i):
			changed.append(i)

	var added := cantidad - remaining
	for i in changed:
		slot_changed.emit(i, get_slot(i))
	if added > 0:
		item_added.emit(item_id, added, meta)
	return remaining

# Quita hasta cantidad de item_id de los slots (devuelve lo realmente quitado).
func remove_item(item_id: String, cantidad: int = 1) -> int:
	if item_id == "" or cantidad <= 0:
		return 0
	var remaining := cantidad
	var changed: Array[int] = []
	for i in range(SLOT_COUNT):
		if remaining <= 0:
			break
		var s: Dictionary = slots[i]
		if String(s.get("item_id", "")) != item_id:
			continue
		var take := mini(int(s.get("cantidad", 0)), remaining)
		if take <= 0:
			continue
		s["cantidad"] = int(s["cantidad"]) - take
		if int(s["cantidad"]) <= 0:
			slots[i] = _empty_slot()
		else:
			slots[i] = s
		remaining -= take
		if not changed.has(i):
			changed.append(i)
	var removed := cantidad - remaining
	for i in changed:
		slot_changed.emit(i, get_slot(i))
	if removed > 0:
		item_removed.emit(item_id, removed)
	return removed

# Quita cantidad de un slot concreto; devuelve lo extraido con metadata.
func remove_from_slot(index: int, cantidad: int = 1) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT or cantidad <= 0:
		return _empty_slot()
	var s: Dictionary = slots[index]
	var item_id := String(s.get("item_id", ""))
	if item_id == "":
		return _empty_slot()
	var take := mini(int(s.get("cantidad", 0)), cantidad)
	var taken := {"item_id": item_id, "cantidad": take, "metadata": (s.get("metadata", {}) as Dictionary).duplicate(true)}
	s["cantidad"] = int(s["cantidad"]) - take
	if int(s["cantidad"]) <= 0:
		slots[index] = _empty_slot()
	else:
		slots[index] = s
	slot_changed.emit(index, get_slot(index))
	item_removed.emit(item_id, take)
	return taken

# Intercambia (o fusiona) dos slots.
func swap_slots(a: int, b: int) -> void:
	if a < 0 or a >= SLOT_COUNT or b < 0 or b >= SLOT_COUNT or a == b:
		return
	var sa: Dictionary = slots[a]
	var sb: Dictionary = slots[b]
	var id_a := String(sa.get("item_id", ""))
	var id_b := String(sb.get("item_id", ""))
	if id_a != "" and id_b != "" and can_merge(sa, id_b, sb.get("metadata", {})):
		var max_stack := get_max_stack(id_b)
		var space := max_stack - int(sa.get("cantidad", 0))
		var move := mini(space, int(sb.get("cantidad", 0)))
		if move > 0:
			sa["cantidad"] = int(sa.get("cantidad", 0)) + move
			sb["cantidad"] = int(sb.get("cantidad", 0)) - move
			if int(sb["cantidad"]) <= 0:
				sb = _empty_slot()
			slots[a] = sa
			slots[b] = sb
			slot_changed.emit(a, get_slot(a))
			slot_changed.emit(b, get_slot(b))
			return
	slots[a] = sb
	slots[b] = sa
	slot_changed.emit(a, get_slot(a))
	slot_changed.emit(b, get_slot(b))

# Mueve toda la cantidad de from a to (fusionando si es compatible, si no intercambia).
func move_stack(from_index: int, to_index: int, cantidad: int = -1) -> void:
	if from_index < 0 or from_index >= SLOT_COUNT or to_index < 0 or to_index >= SLOT_COUNT:
		return
	if from_index == to_index:
		return
	var src: Dictionary = slots[from_index]
	var amount := int(src.get("cantidad", 0)) if cantidad < 0 else mini(cantidad, int(src.get("cantidad", 0)))
	if amount <= 0:
		return
	var dst: Dictionary = slots[to_index]
	var item_id := String(src.get("item_id", ""))
	var meta: Dictionary = src.get("metadata", {})
	var to_move := amount
	if String(dst.get("item_id", "")) != "":
		if not can_merge(dst, item_id, meta):
			# Intercambiar stacks completos.
			swap_slots(from_index, to_index)
			return
		var space := get_max_stack(item_id) - int(dst.get("cantidad", 0))
		to_move = mini(space, amount)
		if to_move <= 0:
			return
		dst["cantidad"] = int(dst["cantidad"]) + to_move
		slots[to_index] = dst
	else:
		dst = _normalize_slot({"item_id": item_id, "cantidad": to_move, "metadata": meta})
		slots[to_index] = dst
	src["cantidad"] = int(src.get("cantidad", 0)) - to_move
	if int(src["cantidad"]) <= 0:
		slots[from_index] = _empty_slot()
	else:
		slots[from_index] = src
	slot_changed.emit(from_index, get_slot(from_index))
	slot_changed.emit(to_index, get_slot(to_index))

# Traslado rapido Shift+click entre hotbar (0-8) y mochila (9-35).
func quick_move(index: int) -> bool:
	if index < 0 or index >= SLOT_COUNT:
		return false
	var s: Dictionary = slots[index]
	if String(s.get("item_id", "")) == "":
		return false
	var start := HOTBAR_SIZE if index < HOTBAR_SIZE else 0
	var end := SLOT_COUNT if index < HOTBAR_SIZE else HOTBAR_SIZE
	var item_id := String(s["item_id"])
	var meta: Dictionary = s.get("metadata", {})
	var max_stack := get_max_stack(item_id)
	var remaining := int(s["cantidad"])

	# Primero completar stacks compatibles en el rango destino.
	if max_stack > 1:
		for i in range(start, end):
			if remaining <= 0:
				break
			var d: Dictionary = slots[i]
			if int(d.get("cantidad", 0)) <= 0 or not can_merge(d, item_id, meta):
				continue
			var space := max_stack - int(d.get("cantidad", 0))
			var move := mini(space, remaining)
			d["cantidad"] = int(d["cantidad"]) + move
			slots[i] = d
			remaining -= move
			slot_changed.emit(i, get_slot(i))

	# Luego slots vacios del destino.
	for i in range(start, end):
		if remaining <= 0:
			break
		if String(slots[i].get("item_id", "")) != "":
			continue
		var move := mini(max_stack, remaining)
		slots[i] = _normalize_slot({"item_id": item_id, "cantidad": move, "metadata": meta})
		remaining -= move
		slot_changed.emit(i, get_slot(i))

	if remaining != int(s["cantidad"]):
		if remaining <= 0:
			slots[index] = _empty_slot()
		else:
			s["cantidad"] = remaining
			slots[index] = s
		slot_changed.emit(index, get_slot(index))
		return true
	return false

# Consume durabilidad de la primera herramienta con item_id (devuelve true si se rompio).
func consume_durability(item_id: String, amount: int = 1) -> bool:
	var idx := find_item(item_id)
	if idx == -1:
		return false
	var s: Dictionary = slots[idx]
	var meta: Dictionary = s.get("metadata", {})
	var max_dur := int(meta.get("max_durabilidad", ItemDatabase.get_durability(item_id)))
	if max_dur <= 0:
		return false
	var current := int(meta.get("durabilidad", max_dur))
	current -= amount
	if current <= 0:
		slots[idx] = _empty_slot()
		slot_changed.emit(idx, get_slot(idx))
		item_removed.emit(item_id, int(s.get("cantidad", 1)))
		return true
	meta["durabilidad"] = current
	meta["max_durabilidad"] = max_dur
	s["metadata"] = meta
	slots[idx] = s
	slot_changed.emit(idx, get_slot(idx))
	return false

# Devuelve durabilidad restante de un item (para compatibilidad con tool_durability).
func get_durability(item_id: String) -> int:
	var idx := find_item(item_id)
	if idx == -1:
		return 0
	var meta: Dictionary = slots[idx].get("metadata", {})
	return int(meta.get("durabilidad", 0))

# Datos serializables para guardado (36 entradas exactas).
func get_save_data() -> Array:
	var out: Array = []
	for s in slots:
		out.append((s as Dictionary).duplicate(true))
	return out

# Restaura desde guardado: acepta Array de 36 slots o Dictionary legacy (id -> cantidad).
func load_from_save_data(data: Variant) -> void:
	clear()
	if typeof(data) == TYPE_ARRAY:
		var arr: Array = data
		for i in range(mini(arr.size(), SLOT_COUNT)):
			slots[i] = _normalize_slot(arr[i])
	elif typeof(data) == TYPE_DICTIONARY:
		var d: Dictionary = data
		var keys := d.keys()
		keys.sort()
		for k in keys:
			var item_id := String(k)
			var cantidad := int(d[k])
			if cantidad > 0:
				add_item(item_id, cantidad)
