class_name GridSystem
extends Node3D

## Grade 3D unificada 1x1m compartilhada entre Agricultura (Ticket #6) e
## Construção (Ticket #7). Segue `survival-crafting` e a direção de arte
## realista sombria (sem outlines, materiais foscos Nearest).

signal mode_changed(mode_name: String, selected_slot: int)
signal cursor_changed(cell: Vector2i, valid: bool, prompt_text: String)
signal crop_changed(cell: Vector2i, crop_state: Dictionary)
signal crop_harvested(cell: Vector2i, item_id: String, amount: int)
signal farm_action_feedback(cell: Vector2i, action: String, message: String)
signal building_placed(building_id: String, origin_cell: Vector2i, node: Node3D)
signal build_action_feedback(cell: Vector2i, action: String, message: String)

enum Mode {
	NONE,
	FARM,
	BUILD,
}

const CELL_SIZE: float = 1.0
const FARM_SLOTS: Array[String] = ["item_trigo_semente", "item_erva_prata"]
const BUILD_SLOTS: Array[String] = ["forja_rurik", "palicada_madeira"]
const STAGE_LABELS_FALLBACK: Array[String] = ["Semente", "Broto", "Crescimento", "Colheita"]

@export var build_mode_enabled: bool = false

var pixel_viewport: PixelViewport = null
var player: AldenController = null

var _mode: Mode = Mode.NONE
var _selected_slot: int = 1
var _has_mouse_moved: bool = false
var _cursor_cell: Vector2i = Vector2i.ZERO
var _cursor_valid: bool = false
var _cursor_prompt: String = ""

# zone_name -> Array[Rect2i] (inclusivo via min/max armazenados como position/size)
var _zones: Dictionary = {}
# cell_key -> building_id
var _occupied_buildings: Dictionary = {}
# instance_key ("building_id@x,y") -> Node3D
var _building_nodes: Dictionary = {}
# cell_key -> { "crop_id": String, "stage": int, "watered": bool, "elapsed": float }
var _crops: Dictionary = {}
# cell_key -> Node3D visual root
var _crop_visuals: Dictionary = {}

var _crops_root: Node3D = null
var _buildings_root: Node3D = null
var _cursor_root: Node3D = null
var _cursor_fill_mi: MeshInstance3D = null
var _cursor_edge_n: MeshInstance3D = null
var _cursor_edge_s: MeshInstance3D = null
var _cursor_edge_w: MeshInstance3D = null
var _cursor_edge_e: MeshInstance3D = null
var _cursor_fill_mat: StandardMaterial3D = null
var _cursor_frame_mat: StandardMaterial3D = null

var _mat_cache: Dictionary = {}


func _ready() -> void:
	_crops_root = Node3D.new()
	_crops_root.name = "CropsVisualRoot"
	add_child(_crops_root)

	_buildings_root = Node3D.new()
	_buildings_root.name = "BuildingsVisualRoot"
	add_child(_buildings_root)

	_init_materials()
	_build_cursor_visual()
	reload_from_game_state()
	_update_cursor_visual()


func _exit_tree() -> void:
	if is_instance_valid(player):
		player.allow_combat_actions = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_has_mouse_moved = true


func _unhandled_input(event: InputEvent) -> void:
	if DialogueManager.is_active():
		return
	if is_instance_valid(player) and not player.input_enabled:
		return

	if event.is_action_pressed("toggle_farm_mode"):
		get_viewport().set_input_as_handled()
		toggle_farm_mode()
		return
	if event.is_action_pressed("toggle_build_mode") and build_mode_enabled:
		get_viewport().set_input_as_handled()
		toggle_build_mode()
		return
	if _mode == Mode.NONE:
		return

	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		set_mode(Mode.NONE)
		return
	if event.is_action_pressed("select_slot_1"):
		get_viewport().set_input_as_handled()
		select_slot(1)
		return
	if event.is_action_pressed("select_slot_2"):
		get_viewport().set_input_as_handled()
		select_slot(2)
		return

	if _mode == Mode.FARM and (event.is_action_pressed("attack") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		interact_farm_cell(_cursor_cell)
	elif _mode == Mode.BUILD and (event.is_action_pressed("attack") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		var bid: String = get_selected_building_id()
		place_building(bid, resolve_build_origin(_cursor_cell, bid))


func _process(delta: float) -> void:
	if not _crops.is_empty():
		step_crop_growth(delta)

	if _mode != Mode.NONE:
		_update_cursor_from_input()


# --- Coordenadas, Zonas e Ocupação (compartilhado entre Agricultura e Construção) ---

func world_to_cell(world_pos: Vector3) -> Vector2i:
	return Vector2i(roundi(world_pos.x / CELL_SIZE), roundi(world_pos.z / CELL_SIZE))


func cell_to_world(cell: Vector2i, y_offset: float = 0.0) -> Vector3:
	return Vector3(float(cell.x) * CELL_SIZE, y_offset, float(cell.y) * CELL_SIZE)


func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


func _parse_cell_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	if parts.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


func register_zone_rect(zone_name: String, min_cell: Vector2i, max_cell: Vector2i) -> void:
	var lo_x: int = mini(min_cell.x, max_cell.x)
	var lo_y: int = mini(min_cell.y, max_cell.y)
	var hi_x: int = maxi(min_cell.x, max_cell.x)
	var hi_y: int = maxi(min_cell.y, max_cell.y)
	var rect: Rect2i = Rect2i(lo_x, lo_y, (hi_x - lo_x) + 1, (hi_y - lo_y) + 1)
	if not _zones.has(zone_name):
		_zones[zone_name] = []
	var list: Array = _zones[zone_name] as Array
	list.append(rect)
	_zones[zone_name] = list


func get_cell_zone(cell: Vector2i) -> String:
	for zone_name_var: Variant in _zones.keys():
		var zone_name: String = str(zone_name_var)
		var rects_var: Variant = _zones[zone_name_var]
		if rects_var is Array:
			for r_var: Variant in rects_var as Array:
				if r_var is Rect2i and (r_var as Rect2i).has_point(cell):
					return zone_name
	return ""


func is_farm_cell(cell: Vector2i) -> bool:
	return get_cell_zone(cell) == "farm_zone"


func get_footprint_cells(origin: Vector2i, grid_size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var w: int = maxi(1, grid_size.x)
	var h: int = maxi(1, grid_size.y)
	for dx: int in range(w):
		for dy: int in range(h):
			cells.append(Vector2i(origin.x + dx, origin.y + dy))
	return cells


func can_place_footprint(origin: Vector2i, grid_size: Vector2i, required_zone: String = "") -> bool:
	var cells: Array[Vector2i] = get_footprint_cells(origin, grid_size)
	for cell: Vector2i in cells:
		if not required_zone.is_empty() and get_cell_zone(cell) != required_zone:
			return false
		var key: String = cell_key(cell)
		if _occupied_buildings.has(key):
			return false
		if _crops.has(key):
			var cdata: Dictionary = _crops[key] as Dictionary
			if not str(cdata.get("crop_id", "")).is_empty():
				return false
	return true


func set_footprint_occupied(origin: Vector2i, grid_size: Vector2i, building_id: String) -> void:
	for cell: Vector2i in get_footprint_cells(origin, grid_size):
		_occupied_buildings[cell_key(cell)] = building_id


# --- Modo, Slots e Cursor ---

func set_mode(new_mode: Mode) -> void:
	if new_mode == Mode.BUILD and not build_mode_enabled:
		return
	if _mode == new_mode:
		return
	_mode = new_mode
	_selected_slot = clampi(_selected_slot, 1, 2)

	if is_instance_valid(player):
		player.allow_combat_actions = (_mode == Mode.NONE)

	if _mode != Mode.NONE:
		_update_cursor_from_input(true)
	else:
		_cursor_valid = false
		_cursor_prompt = ""
		cursor_changed.emit(_cursor_cell, false, "")
	_update_cursor_visual()
	mode_changed.emit(get_mode_name(), _selected_slot)


func toggle_farm_mode() -> void:
	set_mode(Mode.NONE if _mode == Mode.FARM else Mode.FARM)


func toggle_build_mode() -> void:
	if not build_mode_enabled:
		return
	set_mode(Mode.NONE if _mode == Mode.BUILD else Mode.BUILD)


func get_mode() -> Mode:
	return _mode


func get_mode_name() -> String:
	match _mode:
		Mode.FARM:
			return "farm"
		Mode.BUILD:
			return "build"
		_:
			return "none"


func is_build_mode_enabled() -> bool:
	return build_mode_enabled


func select_slot(slot_index: int) -> void:
	var clamped: int = clampi(slot_index, 1, 2)
	if _selected_slot == clamped:
		return
	_selected_slot = clamped
	_refresh_cursor_state(true)
	mode_changed.emit(get_mode_name(), _selected_slot)


func get_selected_slot() -> int:
	return _selected_slot


func get_selected_seed_id() -> String:
	return FARM_SLOTS[clampi(_selected_slot - 1, 0, FARM_SLOTS.size() - 1)]


func get_selected_building_id() -> String:
	return BUILD_SLOTS[clampi(_selected_slot - 1, 0, BUILD_SLOTS.size() - 1)]


func _get_building_grid_size(bdef: Dictionary) -> Vector2i:
	var gs_var: Variant = bdef.get("grid_size", [1, 1])
	if gs_var is Array and (gs_var as Array).size() >= 2:
		var arr: Array = gs_var as Array
		return Vector2i(maxi(1, int(arr[0])), maxi(1, int(arr[1])))
	return Vector2i(1, 1)


func get_footprint_center_world(origin: Vector2i, grid_size: Vector2i, y_offset: float = 0.0) -> Vector3:
	return Vector3(
		(float(origin.x) + float(grid_size.x - 1) * 0.5) * CELL_SIZE,
		y_offset,
		(float(origin.y) + float(grid_size.y - 1) * 0.5) * CELL_SIZE
	)


func resolve_build_origin(cursor_cell: Vector2i, building_id: String) -> Vector2i:
	var bdef: Dictionary = InventoryManager.get_building_def(building_id)
	if bdef.is_empty():
		return cursor_cell
	var gsize: Vector2i = _get_building_grid_size(bdef)
	var req_zone: String = str(bdef.get("build_zone", ""))

	if can_place_footprint(cursor_cell, gsize, req_zone):
		return cursor_cell

	var centered: Vector2i = Vector2i(cursor_cell.x - gsize.x / 2, cursor_cell.y - gsize.y / 2)
	if can_place_footprint(centered, gsize, req_zone):
		return centered

	if req_zone.is_empty() or get_cell_zone(cursor_cell) == req_zone:
		for ox: int in range(gsize.x):
			for oy: int in range(gsize.y):
				var candidate: Vector2i = Vector2i(cursor_cell.x - ox, cursor_cell.y - oy)
				if can_place_footprint(candidate, gsize, req_zone):
					return candidate
	return cursor_cell


func can_place_building(building_id: String, origin_cell: Vector2i) -> Dictionary:
	var bdef: Dictionary = InventoryManager.get_building_def(building_id)
	if bdef.is_empty():
		return { "ok": false, "reason": "unknown_building" }
	if bool(bdef.get("unique", false)) and GameState.has_building(building_id):
		return { "ok": false, "reason": "already_built" }
	var gsize: Vector2i = _get_building_grid_size(bdef)
	var req_zone: String = str(bdef.get("build_zone", ""))
	if not can_place_footprint(origin_cell, gsize, req_zone):
		return { "ok": false, "reason": "invalid_placement" }
	if not InventoryManager.can_afford_building(building_id):
		return { "ok": false, "reason": "insufficient_resources" }
	return { "ok": true, "reason": "ok" }


func place_building(building_id: String, origin_cell: Vector2i, rotation_steps: int = 0) -> String:
	var check: Dictionary = can_place_building(building_id, origin_cell)
	if not bool(check.get("ok", false)):
		var reason: String = str(check.get("reason", "invalid_placement"))
		build_action_feedback.emit(origin_cell, reason, "Não foi possível construir")
		return reason

	if not InventoryManager.pay_building_cost(building_id):
		build_action_feedback.emit(origin_cell, "insufficient_resources", "Recursos insuficientes")
		return "insufficient_resources"

	var bdef: Dictionary = InventoryManager.get_building_def(building_id)
	var gsize: Vector2i = _get_building_grid_size(bdef)
	set_footprint_occupied(origin_cell, gsize, building_id)
	GameState.register_building(building_id, origin_cell, rotation_steps)

	var morale_bonus: int = int(bdef.get("morale_bonus", 0))
	if morale_bonus != 0:
		GameState.modify_morale(morale_bonus)

	var inst: Node3D = _spawn_building_instance(building_id, origin_cell, rotation_steps)

	# Evita prender Alden dentro do colisor de uma estrutura recém-construída.
	if is_instance_valid(player):
		var center: Vector3 = get_footprint_center_world(origin_cell, gsize, 0.0)
		var half_w: float = float(gsize.x) * CELL_SIZE * 0.5
		var half_h: float = float(gsize.y) * CELL_SIZE * 0.5
		if absf(player.global_position.x - center.x) <= half_w + 0.35 and absf(player.global_position.z - center.z) <= half_h + 0.35:
			player.global_position.z = center.z + half_h + 0.85

	_refresh_cursor_state(true)
	_update_cursor_visual()
	building_placed.emit(building_id, origin_cell, inst)
	build_action_feedback.emit(origin_cell, "built", "Construído: %s" % str(bdef.get("name", building_id)))
	return "built"


func get_placed_buildings() -> Array[Node3D]:
	var list: Array[Node3D] = []
	for node_var: Variant in _building_nodes.values():
		var n: Node3D = node_var as Node3D
		if is_instance_valid(n):
			list.append(n)
	return list


func get_building_node(building_id: String) -> Node3D:
	for key_var: Variant in _building_nodes.keys():
		var key: String = str(key_var)
		if key.begins_with(building_id + "@"):
			var n: Node3D = _building_nodes[key_var] as Node3D
			if is_instance_valid(n):
				return n
	return null


func _spawn_building_instance(building_id: String, origin_cell: Vector2i, rotation_steps: int) -> Node3D:
	if _buildings_root == null:
		return null
	var bdef: Dictionary = InventoryManager.get_building_def(building_id)
	var scene_path: String = str(bdef.get("scene_path", ""))
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return null
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		return null
	var inst: Node3D = packed.instantiate() as Node3D
	if inst == null:
		return null
	var gsize: Vector2i = _get_building_grid_size(bdef)
	inst.name = "%s_%d_%d" % [building_id, origin_cell.x, origin_cell.y]
	inst.position = get_footprint_center_world(origin_cell, gsize, 0.0)
	inst.rotation_degrees = Vector3(0.0, float(rotation_steps) * 90.0, 0.0)
	_buildings_root.add_child(inst)
	var inst_key: String = "%s@%d,%d" % [building_id, origin_cell.x, origin_cell.y]
	_building_nodes[inst_key] = inst
	return inst


func set_cursor_cell(cell: Vector2i) -> void:
	_cursor_cell = cell
	_refresh_cursor_state(true)
	_update_cursor_visual()


func get_cursor_cell() -> Vector2i:
	return _cursor_cell


func get_cursor_prompt() -> String:
	return _cursor_prompt


# --- Agricultura (Ticket #6) ---

func interact_farm_cell(cell: Vector2i) -> String:
	var key: String = cell_key(cell)
	if not is_farm_cell(cell) or _occupied_buildings.has(key):
		farm_action_feedback.emit(cell, "invalid", "Fora da área de cultivo")
		return "invalid"

	if not _crops.has(key):
		var tilled: Dictionary = _make_crop_record("", 0, false, 0.0)
		_crops[key] = tilled
		GameState.set_crop_state(cell, tilled)
		_rebuild_crop_visual(cell)
		_refresh_cursor_state(true)
		crop_changed.emit(cell, tilled.duplicate(true))
		farm_action_feedback.emit(cell, "tilled", "Terra arada")
		return "tilled"

	var current: Dictionary = _crops[key] as Dictionary
	var crop_id: String = str(current.get("crop_id", ""))
	if crop_id.is_empty():
		var seed_item_id: String = get_selected_seed_id()
		if InventoryManager.get_item_count(seed_item_id) <= 0:
			farm_action_feedback.emit(cell, "no_seeds", "Sem sementes selecionadas")
			return "no_seeds"
		var item_def: Dictionary = InventoryManager.get_item_def(seed_item_id)
		var target_crop_id: String = str(item_def.get("crop_id", ""))
		if target_crop_id.is_empty():
			return "invalid"
		if not InventoryManager.remove_item(seed_item_id, 1):
			farm_action_feedback.emit(cell, "no_seeds", "Sem sementes selecionadas")
			return "no_seeds"
		var planted: Dictionary = _make_crop_record(target_crop_id, 0, false, 0.0)
		_crops[key] = planted
		GameState.set_crop_state(cell, planted)
		_rebuild_crop_visual(cell)
		_refresh_cursor_state(true)
		crop_changed.emit(cell, planted.duplicate(true))
		farm_action_feedback.emit(cell, "planted", "Semente plantada")
		return "planted"

	var crop_def: Dictionary = InventoryManager.get_crop_def(crop_id)
	var max_stage: int = _get_max_stage(crop_def)
	var stage: int = int(current.get("stage", 0))
	var watered: bool = bool(current.get("watered", false))

	if stage >= max_stage:
		var harvest_item_id: String = str(crop_def.get("harvest_item_id", ""))
		var harvest_amount: int = maxi(1, int(crop_def.get("harvest_amount", 1)))
		if not harvest_item_id.is_empty():
			InventoryManager.add_item(harvest_item_id, harvest_amount)
		var reset_tilled: Dictionary = _make_crop_record("", 0, false, 0.0)
		_crops[key] = reset_tilled
		GameState.set_crop_state(cell, reset_tilled)
		_rebuild_crop_visual(cell)
		_refresh_cursor_state(true)
		crop_harvested.emit(cell, harvest_item_id, harvest_amount)
		crop_changed.emit(cell, reset_tilled.duplicate(true))
		farm_action_feedback.emit(cell, "harvested", "Colhido: %dx %s" % [harvest_amount, str(crop_def.get("name", crop_id))])
		return "harvested"

	if not watered:
		current["watered"] = true
		_crops[key] = current
		GameState.set_crop_state(cell, current)
		_rebuild_crop_visual(cell)
		_refresh_cursor_state(true)
		crop_changed.emit(cell, current.duplicate(true))
		farm_action_feedback.emit(cell, "watered", "Cultivo regado")
		return "watered"

	farm_action_feedback.emit(cell, "growing", "Em crescimento...")
	return "growing"


func step_crop_growth(delta: float) -> int:
	if delta <= 0.0:
		return 0
	var advanced_count: int = 0
	var changed_cursor: bool = false

	for key_var: Variant in _crops.keys():
		var key: String = str(key_var)
		var data: Dictionary = _crops[key] as Dictionary
		var crop_id: String = str(data.get("crop_id", ""))
		if crop_id.is_empty():
			continue

		var crop_def: Dictionary = InventoryManager.get_crop_def(crop_id)
		var max_stage: int = _get_max_stage(crop_def)
		var stage: int = int(data.get("stage", 0))
		if stage >= max_stage:
			continue

		var requires_water: bool = bool(crop_def.get("requires_water", true))
		var watered: bool = bool(data.get("watered", false))
		if requires_water and not watered:
			continue

		var stage_dur: float = maxf(0.1, float(crop_def.get("stage_duration_sec", 20.0)))
		var elapsed: float = float(data.get("elapsed", 0.0)) + delta
		var stepped: bool = false
		while elapsed >= stage_dur and stage < max_stage:
			elapsed -= stage_dur
			stage += 1
			stepped = true
			advanced_count += 1
		if stage >= max_stage:
			elapsed = 0.0

		data["stage"] = stage
		data["elapsed"] = elapsed
		_crops[key] = data

		if stepped:
			var cell: Vector2i = _parse_cell_key(key)
			GameState.set_crop_state(cell, data)
			_rebuild_crop_visual(cell)
			crop_changed.emit(cell, data.duplicate(true))
			if cell == _cursor_cell:
				changed_cursor = true

	if changed_cursor:
		_refresh_cursor_state(true)
	return advanced_count


func advance_all_crops_one_stage(require_watered: bool = true) -> int:
	var advanced_count: int = 0
	for key_var: Variant in _crops.keys():
		var key: String = str(key_var)
		var data: Dictionary = _crops[key] as Dictionary
		var crop_id: String = str(data.get("crop_id", ""))
		if crop_id.is_empty():
			continue
		var crop_def: Dictionary = InventoryManager.get_crop_def(crop_id)
		var max_stage: int = _get_max_stage(crop_def)
		var stage: int = int(data.get("stage", 0))
		if stage >= max_stage:
			continue
		if require_watered and not bool(data.get("watered", false)):
			continue
		data["stage"] = mini(max_stage, stage + 1)
		data["elapsed"] = 0.0
		_crops[key] = data
		var cell: Vector2i = _parse_cell_key(key)
		GameState.set_crop_state(cell, data)
		_rebuild_crop_visual(cell)
		crop_changed.emit(cell, data.duplicate(true))
		advanced_count += 1

	if advanced_count > 0:
		_refresh_cursor_state(true)
	return advanced_count


func sync_crops_to_game_state() -> void:
	for key_var: Variant in _crops.keys():
		var key: String = str(key_var)
		var data: Dictionary = _crops[key] as Dictionary
		var cell: Vector2i = _parse_cell_key(key)
		GameState.set_crop_state(cell, _make_crop_record(
			str(data.get("crop_id", "")),
			int(data.get("stage", 0)),
			bool(data.get("watered", false)),
			float(data.get("elapsed", 0.0))
		))


func reload_from_game_state() -> void:
	_crops.clear()
	_occupied_buildings.clear()
	if _crops_root != null:
		for child: Node in _crops_root.get_children():
			_crops_root.remove_child(child)
			child.queue_free()
	_crop_visuals.clear()

	if _buildings_root != null:
		for child: Node in _buildings_root.get_children():
			_buildings_root.remove_child(child)
			child.queue_free()
	_building_nodes.clear()

	for rec: Dictionary in GameState.pedravale_buildings:
		var bid: String = str(rec.get("building_id", ""))
		var bdef: Dictionary = InventoryManager.get_building_def(bid)
		var gsize: Vector2i = _get_building_grid_size(bdef)
		var origin: Vector2i = Vector2i(int(rec.get("cell_x", 0)), int(rec.get("cell_y", 0)))
		var rot_steps: int = int(rec.get("rotation_steps", 0))
		set_footprint_occupied(origin, gsize, bid)
		_spawn_building_instance(bid, origin, rot_steps)

	for key_var: Variant in GameState.pedravale_crops.keys():
		var key: String = str(key_var)
		var val_var: Variant = GameState.pedravale_crops[key_var]
		if not (val_var is Dictionary):
			continue
		var d: Dictionary = val_var as Dictionary
		var clean: Dictionary = _make_crop_record(
			str(d.get("crop_id", "")),
			int(d.get("stage", 0)),
			bool(d.get("watered", false)),
			float(d.get("elapsed", 0.0))
		)
		_crops[key] = clean
		_rebuild_crop_visual(_parse_cell_key(key))

	if _mode != Mode.NONE:
		_refresh_cursor_state(true)
		_update_cursor_visual()


func get_crop_cell_state(cell: Vector2i) -> Dictionary:
	var key: String = cell_key(cell)
	if not _crops.has(key):
		return {}
	return (_crops[key] as Dictionary).duplicate(true)


func get_crop_visual_stage(cell: Vector2i) -> int:
	var key: String = cell_key(cell)
	if not _crops.has(key):
		return -1
	var data: Dictionary = _crops[key] as Dictionary
	if str(data.get("crop_id", "")).is_empty():
		return -1
	return int(data.get("stage", 0))


# --- Internos de cursor e estado ---

func _make_crop_record(crop_id: String, stage: int, watered: bool, elapsed: float) -> Dictionary:
	return {
		"crop_id": crop_id,
		"stage": stage,
		"watered": watered,
		"elapsed": elapsed,
	}


func _get_max_stage(crop_def: Dictionary) -> int:
	var stages_var: Variant = crop_def.get("stages", [])
	if stages_var is Array and not (stages_var as Array).is_empty():
		return (stages_var as Array).size() - 1
	return 3


func _get_stage_label(crop_def: Dictionary, stage: int) -> String:
	var labels_var: Variant = crop_def.get("stage_labels", [])
	if labels_var is Array:
		var labels: Array = labels_var as Array
		if stage >= 0 and stage < labels.size():
			return str(labels[stage])
	if stage >= 0 and stage < STAGE_LABELS_FALLBACK.size():
		return STAGE_LABELS_FALLBACK[stage]
	return "Estágio %d" % stage


func _update_cursor_from_input(force_emit: bool = false) -> void:
	var target_world: Vector3 = Vector3.ZERO
	var found: bool = false

	if _has_mouse_moved and is_instance_valid(pixel_viewport) and is_inside_tree():
		var hit: Dictionary = pixel_viewport.raycast_ground_plane(pixel_viewport.get_mouse_screen_position(), 0.0)
		if bool(hit.get("hit", false)):
			target_world = hit.get("position", Vector3.ZERO) as Vector3
			found = true

	if not found and is_instance_valid(player):
		target_world = player.global_position + player.get_facing_direction() * 1.1
		found = true

	if not found:
		return

	var next_cell: Vector2i = world_to_cell(target_world)
	var cell_changed: bool = (next_cell != _cursor_cell)
	_cursor_cell = next_cell
	_refresh_cursor_state(force_emit or cell_changed)
	_update_cursor_visual()


func _refresh_cursor_state(force_emit: bool = false) -> void:
	var next_valid: bool = false
	var next_prompt: String = ""

	if _mode == Mode.FARM:
		var key: String = cell_key(_cursor_cell)
		if is_farm_cell(_cursor_cell) and not _occupied_buildings.has(key):
			if not _crops.has(key):
				next_valid = true
				next_prompt = "[E / Clique] Arar terra"
			else:
				var data: Dictionary = _crops[key] as Dictionary
				var crop_id: String = str(data.get("crop_id", ""))
				if crop_id.is_empty():
					var seed_id: String = get_selected_seed_id()
					var seed_count: int = InventoryManager.get_item_count(seed_id)
					var seed_def: Dictionary = InventoryManager.get_item_def(seed_id)
					var seed_name: String = str(seed_def.get("name", seed_id))
					if seed_count > 0:
						next_valid = true
						next_prompt = "[E / Clique] Plantar %s (%d)" % [seed_name, seed_count]
					else:
						next_valid = false
						next_prompt = "Sem %s" % seed_name
				else:
					var cdef: Dictionary = InventoryManager.get_crop_def(crop_id)
					var cname: String = str(cdef.get("name", crop_id))
					var max_stage: int = _get_max_stage(cdef)
					var stage: int = int(data.get("stage", 0))
					var watered: bool = bool(data.get("watered", false))
					if stage >= max_stage:
						next_valid = true
						next_prompt = "[E / Clique] Colher %s" % cname
					elif not watered:
						next_valid = true
						next_prompt = "[E / Clique] Regar %s" % cname
					else:
						next_valid = true
						next_prompt = "%s — %s (regado)" % [cname, _get_stage_label(cdef, stage)]
		else:
			next_valid = false
			next_prompt = "Fora do canteiro"
	elif _mode == Mode.BUILD:
		var bid: String = get_selected_building_id()
		var bdef: Dictionary = InventoryManager.get_building_def(bid)
		var bname: String = str(bdef.get("name", bid))
		var resolved_origin: Vector2i = resolve_build_origin(_cursor_cell, bid)
		var check: Dictionary = can_place_building(bid, resolved_origin)
		if bool(check.get("ok", false)):
			next_valid = true
			next_prompt = "[E / Clique] Construir %s" % bname
		else:
			next_valid = false
			var reason: String = str(check.get("reason", "invalid_placement"))
			match reason:
				"already_built":
					next_prompt = "%s já construída" % bname
				"insufficient_resources":
					next_prompt = "Recursos insuficientes para %s" % bname
				_:
					next_prompt = "Posicione %s na área marcada" % bname

	if force_emit or next_valid != _cursor_valid or next_prompt != _cursor_prompt:
		_cursor_valid = next_valid
		_cursor_prompt = next_prompt
		cursor_changed.emit(_cursor_cell, _cursor_valid, _cursor_prompt)


func _update_cursor_visual() -> void:
	if _cursor_root == null:
		return
	_cursor_root.visible = (_mode != Mode.NONE)
	var fp_size: Vector2i = Vector2i(1, 1)
	if _mode == Mode.BUILD:
		var bid: String = get_selected_building_id()
		var bdef: Dictionary = InventoryManager.get_building_def(bid)
		fp_size = _get_building_grid_size(bdef)
		var resolved_origin: Vector2i = resolve_build_origin(_cursor_cell, bid)
		_cursor_root.position = get_footprint_center_world(resolved_origin, fp_size, 0.07)
	else:
		_cursor_root.position = cell_to_world(_cursor_cell, 0.06)

	var w: float = float(fp_size.x) * CELL_SIZE
	var h: float = float(fp_size.y) * CELL_SIZE
	var thick: float = 0.05
	if _cursor_fill_mi != null:
		var fm: BoxMesh = _cursor_fill_mi.mesh as BoxMesh
		if fm != null:
			fm.size = Vector3(maxf(0.2, w - 0.08), 0.012, maxf(0.2, h - 0.08))
	if _cursor_edge_n != null:
		(_cursor_edge_n.mesh as BoxMesh).size = Vector3(w, 0.025, thick)
		_cursor_edge_n.position = Vector3(0.0, 0.01, -h * 0.5 + thick * 0.5)
	if _cursor_edge_s != null:
		(_cursor_edge_s.mesh as BoxMesh).size = Vector3(w, 0.025, thick)
		_cursor_edge_s.position = Vector3(0.0, 0.01, h * 0.5 - thick * 0.5)
	if _cursor_edge_w != null:
		(_cursor_edge_w.mesh as BoxMesh).size = Vector3(thick, 0.025, maxf(0.1, h - thick * 2.0))
		_cursor_edge_w.position = Vector3(-w * 0.5 + thick * 0.5, 0.01, 0.0)
	if _cursor_edge_e != null:
		(_cursor_edge_e.mesh as BoxMesh).size = Vector3(thick, 0.025, maxf(0.1, h - thick * 2.0))
		_cursor_edge_e.position = Vector3(w * 0.5 - thick * 0.5, 0.01, 0.0)

	var col: Color = Color("#D8B67A") if _cursor_valid else Color("#9B443B")
	if _cursor_fill_mat != null:
		_cursor_fill_mat.albedo_color = Color(col.r, col.g, col.b, 0.16)
	if _cursor_frame_mat != null:
		_cursor_frame_mat.albedo_color = Color(col.r, col.g, col.b, 0.78)


# --- Materiais e Malhas 3D Realistas (zero cartoon / zero outlines) ---

func _init_materials() -> void:
	_mat_cache["soil_dry"] = PixelMaterialFactory.create_matte_material(Color("#45392C"), 0.06, 0.96, 501, 32)
	_mat_cache["soil_wet"] = PixelMaterialFactory.create_matte_material(Color("#282119"), 0.05, 0.62, 502, 32)
	_mat_cache["wheat_0"] = PixelMaterialFactory.create_matte_material(Color("#6A5C44"), 0.05, 0.92, 510, 16)
	_mat_cache["wheat_1"] = PixelMaterialFactory.create_matte_material(Color("#546342"), 0.05, 0.90, 511, 16)
	_mat_cache["wheat_2"] = PixelMaterialFactory.create_matte_material(Color("#6B784E"), 0.055, 0.89, 512, 16)
	_mat_cache["wheat_3"] = PixelMaterialFactory.create_matte_material(Color("#A89A68"), 0.06, 0.88, 513, 16)
	_mat_cache["herb_0"] = PixelMaterialFactory.create_matte_material(Color("#727A76"), 0.05, 0.91, 520, 16)
	_mat_cache["herb_1"] = PixelMaterialFactory.create_matte_material(Color("#475C4D"), 0.05, 0.89, 521, 16)
	_mat_cache["herb_2"] = PixelMaterialFactory.create_matte_material(Color("#62786A"), 0.055, 0.88, 522, 16)
	_mat_cache["herb_3"] = PixelMaterialFactory.create_matte_material(Color("#9FB0A6"), 0.06, 0.84, 523, 16)


func _build_cursor_visual() -> void:
	_cursor_root = Node3D.new()
	_cursor_root.name = "GridCursor"
	_cursor_root.visible = false
	add_child(_cursor_root)

	_cursor_fill_mat = StandardMaterial3D.new()
	_cursor_fill_mat.albedo_color = Color(0.847, 0.714, 0.478, 0.16)
	_cursor_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_cursor_frame_mat = StandardMaterial3D.new()
	_cursor_frame_mat.albedo_color = Color(0.847, 0.714, 0.478, 0.78)
	_cursor_frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_cursor_fill_mi = _add_box(_cursor_root, "Fill", Vector3(0.92, 0.012, 0.92), Vector3.ZERO, _cursor_fill_mat)
	_cursor_edge_n = _add_box(_cursor_root, "EdgeN", Vector3(0.98, 0.025, 0.05), Vector3(0.0, 0.01, -0.465), _cursor_frame_mat)
	_cursor_edge_s = _add_box(_cursor_root, "EdgeS", Vector3(0.98, 0.025, 0.05), Vector3(0.0, 0.01, 0.465), _cursor_frame_mat)
	_cursor_edge_w = _add_box(_cursor_root, "EdgeW", Vector3(0.05, 0.025, 0.88), Vector3(-0.465, 0.01, 0.0), _cursor_frame_mat)
	_cursor_edge_e = _add_box(_cursor_root, "EdgeE", Vector3(0.05, 0.025, 0.88), Vector3(0.465, 0.01, 0.0), _cursor_frame_mat)


func _rebuild_crop_visual(cell: Vector2i) -> void:
	if _crops_root == null:
		return
	var key: String = cell_key(cell)
	if _crop_visuals.has(key):
		var old_node: Node3D = _crop_visuals[key] as Node3D
		if is_instance_valid(old_node):
			_crops_root.remove_child(old_node)
			old_node.queue_free()
		_crop_visuals.erase(key)

	if not _crops.has(key):
		return

	var data: Dictionary = _crops[key] as Dictionary
	var crop_id: String = str(data.get("crop_id", ""))
	var stage: int = clampi(int(data.get("stage", 0)), 0, 3)
	var watered: bool = bool(data.get("watered", false))

	var cell_node: Node3D = Node3D.new()
	cell_node.name = "Crop_%d_%d" % [cell.x, cell.y]
	cell_node.position = cell_to_world(cell, 0.0)
	_crops_root.add_child(cell_node)
	_crop_visuals[key] = cell_node

	# Base de terra arada com 3 sulcos baixos (mais escura e úmida quando regada).
	var soil_mat: StandardMaterial3D = _mat_cache["soil_wet" if watered else "soil_dry"] as StandardMaterial3D
	_add_box(cell_node, "SoilBase", Vector3(0.92, 0.05, 0.92), Vector3(0.0, 0.025, 0.0), soil_mat)
	for r_idx: int in range(-1, 2):
		_add_box(
			cell_node,
			"Furrow_%d" % (r_idx + 1),
			Vector3(0.84, 0.045, 0.16),
			Vector3(0.0, 0.058, float(r_idx) * 0.27),
			soil_mat
		)

	if crop_id.is_empty():
		return

	var is_wheat: bool = (crop_id == "wheat_winter")
	var mat_key: String = "%s_%d" % ["wheat" if is_wheat else "herb", stage]
	var plant_mat: StandardMaterial3D = _mat_cache.get(mat_key, _mat_cache["wheat_0"]) as StandardMaterial3D

	if is_wheat:
		_build_wheat_stage_mesh(cell_node, stage, plant_mat)
	else:
		_build_herb_stage_mesh(cell_node, stage, plant_mat)


func _build_wheat_stage_mesh(parent: Node3D, stage: int, mat: Material) -> void:
	var offsets: Array[Vector2] = [
		Vector2(-0.28, -0.27), Vector2(0.0, -0.27), Vector2(0.28, -0.27),
		Vector2(-0.28, 0.0), Vector2(0.0, 0.0), Vector2(0.28, 0.0),
		Vector2(-0.28, 0.27), Vector2(0.0, 0.27), Vector2(0.28, 0.27),
	]
	match stage:
		0:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "Seed_%d" % i, Vector3(0.05, 0.03, 0.05), Vector3(o.x, 0.09, o.y), mat)
		1:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "Sprout_%d" % i, Vector3(0.04, 0.18, 0.04), Vector3(o.x, 0.15, o.y), mat)
		2:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "Stalk_%d" % i, Vector3(0.05, 0.44, 0.05), Vector3(o.x, 0.28, o.y), mat)
		_:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "Wheat_%d" % i, Vector3(0.06, 0.68, 0.06), Vector3(o.x, 0.40, o.y), mat)
				_add_box(parent, "Head_%d" % i, Vector3(0.09, 0.18, 0.09), Vector3(o.x, 0.72, o.y), mat)


func _build_herb_stage_mesh(parent: Node3D, stage: int, mat: Material) -> void:
	var offsets: Array[Vector2] = [
		Vector2(-0.22, -0.22), Vector2(0.22, -0.22),
		Vector2(-0.22, 0.22), Vector2(0.22, 0.22),
	]
	match stage:
		0:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "HerbSeed_%d" % i, Vector3(0.06, 0.03, 0.06), Vector3(o.x, 0.09, o.y), mat)
		1:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "HerbSprout_%d" % i, Vector3(0.14, 0.10, 0.14), Vector3(o.x, 0.12, o.y), mat)
		2:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "HerbLeaf_%d" % i, Vector3(0.22, 0.18, 0.22), Vector3(o.x, 0.16, o.y), mat)
		_:
			for i: int in range(offsets.size()):
				var o: Vector2 = offsets[i]
				_add_box(parent, "HerbBush_%d" % i, Vector3(0.28, 0.24, 0.28), Vector3(o.x, 0.19, o.y), mat)
				_add_box(parent, "HerbSilver_%d" % i, Vector3(0.12, 0.10, 0.12), Vector3(o.x, 0.34, o.y), mat)


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
