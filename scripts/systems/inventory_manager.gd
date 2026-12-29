extends Node

## Autoload de inventário, equipamentos e bancos de dados JSON (itens, construções, cultivos).
## Consumo de recursos por `resource_type` é atômico para evitar perda parcial de materiais.

signal inventory_changed(item_id: String, new_amount: int)
signal equipment_changed(slot: String, item_id: String)
signal database_loaded(item_count: int)

const ITEMS_DB_PATH: String = "res://data/items/items_db.json"
const BUILDINGS_DB_PATH: String = "res://data/buildings/buildings_db.json"
const CROPS_DB_PATH: String = "res://data/crops/crops_db.json"

var items_db: Dictionary = {}
var buildings_db: Dictionary = {}
var crops_db: Dictionary = {}

var items: Dictionary = {}
var equipped: Dictionary = {}


func _ready() -> void:
	reload_databases()


func reload_databases() -> Error:
	var loaded_items: Dictionary = _load_json_dict(ITEMS_DB_PATH)
	var loaded_buildings: Dictionary = _load_json_dict(BUILDINGS_DB_PATH)
	var loaded_crops: Dictionary = _load_json_dict(CROPS_DB_PATH)

	if loaded_items.is_empty() or loaded_buildings.is_empty() or loaded_crops.is_empty():
		return ERR_FILE_CORRUPT

	items_db = loaded_items
	buildings_db = loaded_buildings
	crops_db = loaded_crops
	database_loaded.emit(items_db.size())
	return OK


func reset() -> void:
	var previous_slots: Array = equipped.keys()
	for slot_var: Variant in previous_slots:
		var slot: String = str(slot_var)
		GameState.remove_stat_modifiers_by_source("equip:" + slot)
	items.clear()
	equipped.clear()


# --- Consultas de bancos JSON ---

func has_item_def(item_id: String) -> bool:
	return items_db.has(item_id)


func get_item_def(item_id: String) -> Dictionary:
	var val: Variant = items_db.get(item_id, {})
	if val is Dictionary:
		return (val as Dictionary).duplicate(true)
	return {}


func get_building_def(building_id: String) -> Dictionary:
	var val: Variant = buildings_db.get(building_id, {})
	if val is Dictionary:
		return (val as Dictionary).duplicate(true)
	return {}


func get_crop_def(crop_id: String) -> Dictionary:
	var val: Variant = crops_db.get(crop_id, {})
	if val is Dictionary:
		return (val as Dictionary).duplicate(true)
	return {}


# --- Pilhas de itens ---

func add_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0 or not items_db.has(item_id):
		return false
	var current: int = int(items.get(item_id, 0))
	var updated: int = current + amount
	items[item_id] = updated
	inventory_changed.emit(item_id, updated)
	return true


func remove_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false
	var current: int = int(items.get(item_id, 0))
	if current < amount:
		return false
	var updated: int = current - amount
	if updated == 0:
		items.erase(item_id)
	else:
		items[item_id] = updated
	inventory_changed.emit(item_id, updated)
	return true


func get_item_count(item_id: String) -> int:
	return int(items.get(item_id, 0))


# --- Recursos agrupados por resource_type (atômico) ---

func get_resource_count(resource_type: String) -> int:
	var total: int = 0
	for item_id_var: Variant in items.keys():
		var item_id: String = str(item_id_var)
		var def_var: Variant = items_db.get(item_id, {})
		if def_var is Dictionary:
			var def: Dictionary = def_var as Dictionary
			if str(def.get("resource_type", "")) == resource_type:
				total += int(items[item_id])
	return total


func has_resources(cost: Dictionary) -> bool:
	for res_type_var: Variant in cost.keys():
		var res_type: String = str(res_type_var)
		var required: int = int(cost[res_type_var])
		if required <= 0:
			continue
		if get_resource_count(res_type) < required:
			return false
	return true


func consume_resources(cost: Dictionary) -> bool:
	# Regra de atomicidade (`survival-crafting`): valida tudo antes de descontar qualquer item.
	if not has_resources(cost):
		return false

	var sorted_item_ids: Array[String] = []
	for key: Variant in items.keys():
		sorted_item_ids.append(str(key))
	sorted_item_ids.sort()

	var deductions: Dictionary = {}
	for res_type_var: Variant in cost.keys():
		var res_type: String = str(res_type_var)
		var remaining: int = int(cost[res_type_var])
		if remaining <= 0:
			continue
		for item_id: String in sorted_item_ids:
			if remaining <= 0:
				break
			var def_var: Variant = items_db.get(item_id, {})
			if not (def_var is Dictionary):
				continue
			var def: Dictionary = def_var as Dictionary
			if str(def.get("resource_type", "")) != res_type:
				continue
			var available: int = int(items.get(item_id, 0)) - int(deductions.get(item_id, 0))
			if available <= 0:
				continue
			var take: int = mini(available, remaining)
			deductions[item_id] = int(deductions.get(item_id, 0)) + take
			remaining -= take
		if remaining > 0:
			return false

	for item_id_var: Variant in deductions.keys():
		var item_id: String = str(item_id_var)
		var take_amount: int = int(deductions[item_id_var])
		remove_item(item_id, take_amount)
	return true


func can_afford_building(building_id: String) -> bool:
	var bdef: Dictionary = get_building_def(building_id)
	if bdef.is_empty():
		return false
	var cost_var: Variant = bdef.get("cost", {})
	if not (cost_var is Dictionary):
		return false
	return has_resources(cost_var as Dictionary)


func pay_building_cost(building_id: String) -> bool:
	var bdef: Dictionary = get_building_def(building_id)
	if bdef.is_empty():
		return false
	var cost_var: Variant = bdef.get("cost", {})
	if not (cost_var is Dictionary):
		return false
	return consume_resources(cost_var as Dictionary)


# --- Equipamentos (pilha de modificadores por slot em GameState) ---

func equip_item(item_id: String) -> bool:
	if not items_db.has(item_id):
		return false
	var def: Dictionary = get_item_def(item_id)
	if str(def.get("type", "")) != "equipment":
		return false
	var slot: String = str(def.get("slot", ""))
	if slot.is_empty():
		return false
	if get_item_count(item_id) <= 0:
		return false

	if equipped.has(slot):
		unequip_slot(slot)

	equipped[slot] = item_id
	_apply_equipment_modifiers(slot, def)
	equipment_changed.emit(slot, item_id)
	return true


func unequip_slot(slot: String) -> bool:
	if not equipped.has(slot):
		return false
	equipped.erase(slot)
	GameState.remove_stat_modifiers_by_source("equip:" + slot)
	equipment_changed.emit(slot, "")
	return true


func get_equipped_item(slot: String) -> String:
	return str(equipped.get(slot, ""))


func _apply_equipment_modifiers(slot: String, item_def: Dictionary) -> void:
	var source: String = "equip:" + slot
	GameState.remove_stat_modifiers_by_source(source)
	var mods_var: Variant = item_def.get("modifiers", [])
	if not (mods_var is Array):
		return
	for mod_var: Variant in mods_var as Array:
		if not (mod_var is Dictionary):
			continue
		var mod: Dictionary = mod_var as Dictionary
		GameState.add_stat_modifier(
			str(mod.get("stat", "")),
			str(mod.get("kind", "flat")),
			float(mod.get("value", 0.0)),
			source
		)


# --- Serialização pura para save/load ---

func serialize_state() -> Dictionary:
	var clean_items: Dictionary = {}
	for key: Variant in items.keys():
		var item_id: String = str(key)
		var count: int = int(items[key])
		if count > 0:
			clean_items[item_id] = count

	var clean_equipped: Dictionary = {}
	for slot_var: Variant in equipped.keys():
		clean_equipped[str(slot_var)] = str(equipped[slot_var])

	return {
		"items": clean_items,
		"equipped": clean_equipped,
	}


func deserialize_state(data: Dictionary) -> void:
	reset()
	var items_var: Variant = data.get("items", {})
	if items_var is Dictionary:
		var saved_items: Dictionary = items_var as Dictionary
		for key: Variant in saved_items.keys():
			var item_id: String = str(key)
			var count: int = int(saved_items[key])
			if count > 0 and items_db.has(item_id):
				items[item_id] = count
				inventory_changed.emit(item_id, count)

	var equipped_var: Variant = data.get("equipped", {})
	if equipped_var is Dictionary:
		var saved_equipped: Dictionary = equipped_var as Dictionary
		for slot_var: Variant in saved_equipped.keys():
			var slot: String = str(slot_var)
			var item_id: String = str(saved_equipped[slot_var])
			if items_db.has(item_id) and get_item_count(item_id) > 0:
				var def: Dictionary = get_item_def(item_id)
				equipped[slot] = item_id
				_apply_equipment_modifiers(slot, def)
				equipment_changed.emit(slot, item_id)


func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Database JSON not found: %s" % path)
		return {}
	var raw: String = FileAccess.get_file_as_string(path)
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw)
	if err != OK:
		push_error("JSON parse error in %s (line %d): %s" % [
			path,
			parser.get_error_line(),
			parser.get_error_message(),
		])
		return {}
	var data: Variant = parser.data
	if data is Dictionary:
		return data as Dictionary
	push_error("JSON root is not a Dictionary: %s" % path)
	return {}
