extends Node

## Autoload central de estado do jogo, atributos RPG (base + modificadores),
## flags narrativas, estado persistente de Pedravale e save/load atômico versionado.

signal stats_changed(stats: Dictionary)
signal flag_changed(flag_name: String, value: Variant)
signal objective_updated(objective_id: String, status: String)
signal village_state_changed()
signal atmosphere_changed(atmosphere_id: String)
signal game_saved(path: String)
signal game_loaded(path: String)

const SAVE_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://save_pedravale.json"
const DAMAGE_ARMOR_K: float = 100.0

## Recursos coletáveis nos escombros da forja em Pedravale (evita soft-lock em qualquer alden_tone).
const PEDRAVALE_SALVAGE_CATALOG: Dictionary = {
	"rubble_forge_west": {
		"pedra_bruta": 3,
		"sucata_ferro": 2,
	},
	"rubble_forge_east": {
		"pedra_bruta": 3,
		"sucata_ferro": 2,
	},
}

const DEFAULT_BASE_STATS: Dictionary = {
	"max_hp": 100,
	"max_stamina": 100,
	"max_morale": 100,
	"attack": 10,
	"defense": 5,
}

var base_stats: Dictionary = {}
var _modifiers: Array[Dictionary] = []

var hp: int = 100
var stamina: int = 100
var morale: int = 50

var flags: Dictionary = {}
var completed_dialogues: Array[String] = []
var objectives: Dictionary = {}

var current_map_id: String = "estrada_bosque"
var current_spawn_id: String = "start"
var pending_spawn_id: String = ""
var atmosphere_state: String = "rainy_dusk"
var lantern_lit: bool = true

var pedravale_buildings: Array[Dictionary] = []
var pedravale_crops: Dictionary = {}
var collected_salvage_nodes: Array[String] = []
var defeated_encounters: Array[String] = []

var _last_save_error: String = ""


func _ready() -> void:
	reset()


func reset() -> void:
	base_stats = DEFAULT_BASE_STATS.duplicate(true)
	_modifiers.clear()
	hp = int(base_stats.get("max_hp", 100))
	stamina = int(base_stats.get("max_stamina", 100))
	morale = 50

	flags = {}
	completed_dialogues.clear()
	objectives = {}

	current_map_id = "estrada_bosque"
	current_spawn_id = "start"
	pending_spawn_id = ""
	atmosphere_state = "rainy_dusk"
	lantern_lit = true

	pedravale_buildings.clear()
	pedravale_crops = {}
	collected_salvage_nodes.clear()
	defeated_encounters.clear()
	_last_save_error = ""

	var inv: Node = get_node_or_null("/root/InventoryManager")
	if inv != null:
		inv.call("reset")

	stats_changed.emit(get_stats_snapshot())
	atmosphere_changed.emit(atmosphere_state)
	village_state_changed.emit()


func get_last_save_error() -> String:
	return _last_save_error


# --- Atributos RPG (base + pilha de modificadores por source) ---

func add_stat_modifier(stat: String, kind: String, value: float, source: String) -> void:
	if source.is_empty():
		return
	var entry: Dictionary = {
		"stat": stat,
		"kind": kind,
		"value": value,
		"source": source,
	}
	_modifiers.append(entry)
	_clamp_pools_to_derived_max()
	stats_changed.emit(get_stats_snapshot())


func remove_stat_modifiers_by_source(source: String) -> void:
	var kept: Array[Dictionary] = []
	var changed: bool = false
	for entry: Dictionary in _modifiers:
		if str(entry.get("source", "")) == source:
			changed = true
		else:
			kept.append(entry)
	if changed:
		_modifiers = kept
		_clamp_pools_to_derived_max()
		stats_changed.emit(get_stats_snapshot())


func get_derived_stat(stat_name: String) -> int:
	var base_val: float = float(base_stats.get(stat_name, 0))
	if stat_name == "morale":
		base_val = float(base_stats.get("max_morale", 100))
	var flat_sum: float = 0.0
	var pct_sum: float = 0.0
	var more_mult: float = 1.0
	for entry: Dictionary in _modifiers:
		if str(entry.get("stat", "")) != stat_name:
			continue
		var kind: String = str(entry.get("kind", "flat"))
		var val: float = float(entry.get("value", 0.0))
		match kind:
			"flat":
				flat_sum += val
			"pct":
				pct_sum += val
			"more":
				more_mult *= (1.0 + val)
	var computed: float = (base_val + flat_sum) * (1.0 + pct_sum) * more_mult
	return maxi(0, roundi(computed))


func get_stats_snapshot() -> Dictionary:
	return {
		"hp": hp,
		"max_hp": get_derived_stat("max_hp"),
		"stamina": stamina,
		"max_stamina": get_derived_stat("max_stamina"),
		"morale": morale,
		"max_morale": get_derived_stat("morale"),
		"attack": get_derived_stat("attack"),
		"defense": get_derived_stat("defense"),
	}


func compute_damage(raw_damage: float, target_defense: float) -> int:
	var safe_def: float = maxf(0.0, target_defense)
	var mitigated: float = maxf(0.0, raw_damage) * DAMAGE_ARMOR_K / (DAMAGE_ARMOR_K + safe_def)
	return maxi(1, roundi(mitigated))


func modify_hp(delta: int) -> void:
	var max_val: int = get_derived_stat("max_hp")
	hp = clampi(hp + delta, 0, max_val)
	stats_changed.emit(get_stats_snapshot())


func modify_stamina(delta: int) -> void:
	var max_val: int = get_derived_stat("max_stamina")
	stamina = clampi(stamina + delta, 0, max_val)
	stats_changed.emit(get_stats_snapshot())


func modify_morale(delta: int) -> void:
	var max_val: int = get_derived_stat("morale")
	morale = clampi(morale + delta, 0, max_val)
	stats_changed.emit(get_stats_snapshot())


func _clamp_pools_to_derived_max() -> void:
	# Regra do skill `rpg`: alterar máximos nunca cura gratuitamente ao reequipar.
	hp = clampi(hp, 0, get_derived_stat("max_hp"))
	stamina = clampi(stamina, 0, get_derived_stat("max_stamina"))
	morale = clampi(morale, 0, get_derived_stat("morale"))


# --- Narrativa, flags e objetivos ---

func set_flag(flag_name: String, value: Variant) -> void:
	flags[flag_name] = value
	flag_changed.emit(flag_name, value)


func get_flag(flag_name: String, default_value: Variant = null) -> Variant:
	if flags.has(flag_name):
		return flags[flag_name]
	return default_value


func has_flag(flag_name: String) -> bool:
	return flags.has(flag_name)


func mark_dialogue_completed(dialogue_id: String) -> void:
	if not dialogue_id.is_empty() and not (dialogue_id in completed_dialogues):
		completed_dialogues.append(dialogue_id)


func is_dialogue_completed(dialogue_id: String) -> bool:
	return dialogue_id in completed_dialogues


func unlock_objective(objective_id: String, target: int = 1) -> void:
	if objectives.has(objective_id):
		return
	objectives[objective_id] = {
		"status": "active",
		"progress": 0,
		"target": maxi(1, target),
	}
	objective_updated.emit(objective_id, "active")


func set_objective_progress(objective_id: String, progress: int, target: int = -1) -> void:
	if not objectives.has(objective_id):
		unlock_objective(objective_id, maxi(1, target) if target > 0 else 1)
	var obj: Dictionary = objectives[objective_id] as Dictionary
	var safe_target: int = int(obj.get("target", 1))
	if target > 0:
		safe_target = target
	obj["target"] = safe_target
	obj["progress"] = clampi(progress, 0, safe_target)
	if int(obj["progress"]) >= safe_target:
		obj["status"] = "completed"
	objectives[objective_id] = obj
	objective_updated.emit(objective_id, str(obj.get("status", "active")))


func complete_objective(objective_id: String) -> void:
	if not objectives.has(objective_id):
		unlock_objective(objective_id, 1)
	var obj: Dictionary = objectives[objective_id] as Dictionary
	var target_val: int = maxi(1, int(obj.get("target", 1)))
	obj["progress"] = target_val
	obj["status"] = "completed"
	objectives[objective_id] = obj
	objective_updated.emit(objective_id, "completed")


func get_objective_status(objective_id: String) -> String:
	if not objectives.has(objective_id):
		return ""
	var obj: Dictionary = objectives[objective_id] as Dictionary
	return str(obj.get("status", ""))


func set_atmosphere(atmosphere_id: String) -> void:
	if atmosphere_id.is_empty():
		return
	atmosphere_state = atmosphere_id
	atmosphere_changed.emit(atmosphere_state)


# --- Estado persistente de Pedravale e encontros ---

func register_building(building_id: String, cell: Vector2i, rotation_steps: int = 0) -> void:
	var record: Dictionary = {
		"building_id": building_id,
		"cell_x": cell.x,
		"cell_y": cell.y,
		"rotation_steps": rotation_steps,
	}
	pedravale_buildings.append(record)
	village_state_changed.emit()


func has_building(building_id: String) -> bool:
	for record: Dictionary in pedravale_buildings:
		if str(record.get("building_id", "")) == building_id:
			return true
	return false


func set_crop_state(cell: Vector2i, crop_data: Dictionary) -> void:
	var key: String = "%d,%d" % [cell.x, cell.y]
	pedravale_crops[key] = crop_data.duplicate(true)
	village_state_changed.emit()


func clear_crop_state(cell: Vector2i) -> void:
	var key: String = "%d,%d" % [cell.x, cell.y]
	if pedravale_crops.erase(key):
		village_state_changed.emit()


func get_crop_state(cell: Vector2i) -> Dictionary:
	var key: String = "%d,%d" % [cell.x, cell.y]
	if not pedravale_crops.has(key):
		return {}
	var data: Variant = pedravale_crops[key]
	if data is Dictionary:
		return (data as Dictionary).duplicate(true)
	return {}


func is_salvage_collected(node_id: String) -> bool:
	return node_id in collected_salvage_nodes


func mark_salvage_collected(node_id: String) -> void:
	if not node_id.is_empty() and not (node_id in collected_salvage_nodes):
		collected_salvage_nodes.append(node_id)
		village_state_changed.emit()


func mark_encounter_defeated(encounter_id: String) -> void:
	if not encounter_id.is_empty() and not (encounter_id in defeated_encounters):
		defeated_encounters.append(encounter_id)


func is_encounter_defeated(encounter_id: String) -> bool:
	return encounter_id in defeated_encounters


# --- Persistência atômica e versionada em JSON (save-systems) ---

func capture_state() -> Dictionary:
	var inv_data: Dictionary = {}
	var inv: Node = get_node_or_null("/root/InventoryManager")
	if inv != null:
		var serialized: Variant = inv.call("serialize_state")
		if serialized is Dictionary:
			inv_data = (serialized as Dictionary).duplicate(true)

	var buildings_copy: Array[Dictionary] = []
	for rec: Dictionary in pedravale_buildings:
		buildings_copy.append({
			"building_id": str(rec.get("building_id", "")),
			"cell_x": int(rec.get("cell_x", 0)),
			"cell_y": int(rec.get("cell_y", 0)),
			"rotation_steps": int(rec.get("rotation_steps", 0)),
		})

	return {
		"version": SAVE_VERSION,
		"current_map_id": current_map_id,
		"current_spawn_id": current_spawn_id,
		"atmosphere_state": atmosphere_state,
		"lantern_lit": lantern_lit,
		"base_stats": {
			"max_hp": int(base_stats.get("max_hp", 100)),
			"max_stamina": int(base_stats.get("max_stamina", 100)),
			"max_morale": int(base_stats.get("max_morale", 100)),
			"attack": int(base_stats.get("attack", 10)),
			"defense": int(base_stats.get("defense", 5)),
		},
		"hp": hp,
		"stamina": stamina,
		"morale": morale,
		"flags": flags.duplicate(true),
		"completed_dialogues": completed_dialogues.duplicate(),
		"objectives": objectives.duplicate(true),
		"pedravale_buildings": buildings_copy,
		"pedravale_crops": pedravale_crops.duplicate(true),
		"collected_salvage_nodes": collected_salvage_nodes.duplicate(),
		"defeated_encounters": defeated_encounters.duplicate(),
		"inventory": inv_data,
	}


func apply_state(data: Dictionary) -> Error:
	if not data.has("version"):
		_last_save_error = "Save file missing version field."
		return ERR_FILE_CORRUPT

	var save_ver: int = int(data.get("version", -1))
	if save_ver < 1:
		_last_save_error = "Invalid save version: %d" % save_ver
		return ERR_FILE_CORRUPT
	if save_ver > SAVE_VERSION:
		_last_save_error = "Save version %d is newer than supported %d." % [save_ver, SAVE_VERSION]
		return ERR_FILE_UNRECOGNIZED

	var working: Dictionary = data.duplicate(true)
	while save_ver < SAVE_VERSION:
		working = _migrate_save(working, save_ver)
		save_ver += 1
		working["version"] = save_ver

	current_map_id = str(working.get("current_map_id", "estrada_bosque"))
	current_spawn_id = str(working.get("current_spawn_id", "start"))
	pending_spawn_id = ""
	atmosphere_state = str(working.get("atmosphere_state", "rainy_dusk"))
	lantern_lit = bool(working.get("lantern_lit", true))

	var saved_base_variant: Variant = working.get("base_stats", {})
	base_stats = DEFAULT_BASE_STATS.duplicate(true)
	if saved_base_variant is Dictionary:
		var saved_base: Dictionary = saved_base_variant as Dictionary
		for key: Variant in DEFAULT_BASE_STATS.keys():
			var stat_key: String = str(key)
			if saved_base.has(stat_key):
				base_stats[stat_key] = int(saved_base[stat_key])

	_modifiers.clear()
	hp = int(working.get("hp", int(base_stats.get("max_hp", 100))))
	stamina = int(working.get("stamina", int(base_stats.get("max_stamina", 100))))
	morale = int(working.get("morale", 50))

	var flags_variant: Variant = working.get("flags", {})
	flags = (flags_variant as Dictionary).duplicate(true) if flags_variant is Dictionary else {}

	completed_dialogues.clear()
	var dlg_variant: Variant = working.get("completed_dialogues", [])
	if dlg_variant is Array:
		for item: Variant in dlg_variant as Array:
			completed_dialogues.append(str(item))

	objectives = {}
	var obj_variant: Variant = working.get("objectives", {})
	if obj_variant is Dictionary:
		var obj_dict: Dictionary = obj_variant as Dictionary
		for key: Variant in obj_dict.keys():
			var oid: String = str(key)
			var entry_var: Variant = obj_dict[key]
			if entry_var is Dictionary:
				var entry: Dictionary = entry_var as Dictionary
				objectives[oid] = {
					"status": str(entry.get("status", "active")),
					"progress": int(entry.get("progress", 0)),
					"target": maxi(1, int(entry.get("target", 1))),
				}

	pedravale_buildings.clear()
	var bld_variant: Variant = working.get("pedravale_buildings", [])
	if bld_variant is Array:
		for entry_var: Variant in bld_variant as Array:
			if entry_var is Dictionary:
				var entry: Dictionary = entry_var as Dictionary
				pedravale_buildings.append({
					"building_id": str(entry.get("building_id", "")),
					"cell_x": int(entry.get("cell_x", 0)),
					"cell_y": int(entry.get("cell_y", 0)),
					"rotation_steps": int(entry.get("rotation_steps", 0)),
				})

	pedravale_crops = {}
	var crops_variant: Variant = working.get("pedravale_crops", {})
	if crops_variant is Dictionary:
		var crops_dict: Dictionary = crops_variant as Dictionary
		for key: Variant in crops_dict.keys():
			var ckey: String = str(key)
			var cval: Variant = crops_dict[key]
			if cval is Dictionary:
				var cdict: Dictionary = cval as Dictionary
				pedravale_crops[ckey] = {
					"crop_id": str(cdict.get("crop_id", "")),
					"stage": int(cdict.get("stage", 0)),
					"watered": bool(cdict.get("watered", false)),
					"elapsed": float(cdict.get("elapsed", 0.0)),
				}

	collected_salvage_nodes.clear()
	var salvage_variant: Variant = working.get("collected_salvage_nodes", [])
	if salvage_variant is Array:
		for entry: Variant in salvage_variant as Array:
			collected_salvage_nodes.append(str(entry))

	defeated_encounters.clear()
	var enc_variant: Variant = working.get("defeated_encounters", [])
	if enc_variant is Array:
		for entry: Variant in enc_variant as Array:
			defeated_encounters.append(str(entry))

	var inv: Node = get_node_or_null("/root/InventoryManager")
	if inv != null:
		var inv_variant: Variant = working.get("inventory", {})
		var inv_dict: Dictionary = inv_variant as Dictionary if inv_variant is Dictionary else {}
		inv.call("deserialize_state", inv_dict)

	_clamp_pools_to_derived_max()
	_last_save_error = ""
	stats_changed.emit(get_stats_snapshot())
	atmosphere_changed.emit(atmosphere_state)
	village_state_changed.emit()
	return OK


func save_game(path: String = DEFAULT_SAVE_PATH) -> Error:
	var payload: Dictionary = capture_state()
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_bak: String = ProjectSettings.globalize_path(bak_path)

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		_last_save_error = "Failed to open temp save %s (%d)" % [tmp_path, open_err]
		return open_err

	var json_text: String = JSON.stringify(payload, "\t")
	if not file.store_string(json_text):
		file.close()
		_last_save_error = "Failed to write temp save %s" % tmp_path
		return ERR_FILE_CANT_WRITE
	file.close()

	if FileAccess.file_exists(path):
		var bak_err: Error = DirAccess.rename_absolute(abs_path, abs_bak)
		if bak_err != OK:
			_last_save_error = "Failed to rotate backup %s (%d)" % [bak_path, bak_err]
			return bak_err

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_err != OK:
		_last_save_error = "Failed to commit save %s (%d)" % [path, rename_err]
		return rename_err

	_last_save_error = ""
	game_saved.emit(path)
	return OK


func load_game(path: String = DEFAULT_SAVE_PATH) -> Error:
	var candidates: Array[String] = [path, path + ".bak"]
	var last_err: Error = ERR_FILE_NOT_FOUND
	var saw_future_version: bool = false

	for candidate: String in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		var raw: String = FileAccess.get_file_as_string(candidate)
		var parser: JSON = JSON.new()
		var parse_err: Error = parser.parse(raw)
		if parse_err != OK:
			last_err = ERR_FILE_CORRUPT
			_last_save_error = "Corrupt JSON in %s (line %d): %s" % [
				candidate,
				parser.get_error_line(),
				parser.get_error_message(),
			]
			continue
		var parsed: Variant = parser.data
		if not (parsed is Dictionary):
			last_err = ERR_FILE_CORRUPT
			_last_save_error = "Root JSON is not a Dictionary in %s" % candidate
			continue
		var apply_err: Error = apply_state(parsed as Dictionary)
		if apply_err == OK:
			game_loaded.emit(candidate)
			return OK
		last_err = apply_err
		if apply_err == ERR_FILE_UNRECOGNIZED:
			saw_future_version = true
			break

	if not saw_future_version and _last_save_error.is_empty():
		_last_save_error = "No valid save file found at %s" % path
	return last_err


func _migrate_save(data: Dictionary, from_version: int) -> Dictionary:
	# Ponto de extensão para migrações futuras (ex.: 1 -> 2).
	match from_version:
		_:
			return data
