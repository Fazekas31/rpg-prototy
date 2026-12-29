# res://tests/test_runner.gd
# Run with: godot --headless --path . --script res://tests/test_runner.gd
# Failure probe: godot --headless --path . --script res://tests/test_runner.gd -- --force-fail
extends SceneTree

const TEST_SAVE_PATH: String = "user://test_save_pedravale.json"

var _passed: int = 0
var _failed: int = 0

var _gs: Node = null
var _inv: Node = null
var _dlg: Node = null
var _mtm: Node = null


func _initialize() -> void:
	await _run_all()


func _run_all() -> void:
	await process_frame

	_gs = root.get_node_or_null("GameState")
	_inv = root.get_node_or_null("InventoryManager")
	_dlg = root.get_node_or_null("DialogueManager")
	_mtm = root.get_node_or_null("MapTransitionManager")

	var tests: Array[String] = [
		"test_required_directories",
		"test_carroca_intro_json",
		"test_visual_references_exist",
		"test_input_map_actions",
		"test_nearest_texture_filter",
		"test_autoloads_registered",
		"test_json_databases_cross_references",
		"test_all_dialogue_graphs_valid",
		"test_dialogue_reactivity_and_no_duplicate_rewards",
		"test_vertical_slice_economy_no_soft_lock",
		"test_rpg_modifier_stack_and_damage",
		"test_save_load_atomic_and_bak_fallback",
		"test_map_transition_preserves_state",
		"test_pixel_shader_compiles_and_no_outlines",
		"test_pixel_viewport_resolutions_and_camera",
		"test_camera_pixel_snapping_and_framerate_independence",
		"test_pixel_viewport_showcase_3d_visibility_and_atmosphere",
	]

	for test_name: String in tests:
		var ok: Variant = await call(test_name)
		if ok != true:
			_failed += 1
			printerr("FAIL: test '%s' did not return true (runtime error?)" % test_name)

	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if "--force-fail" in user_args:
		_assert_true(false, "forced failure probe (--force-fail) must exit non-zero")

	print("TEST SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _assert_true(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s (expected=%s actual=%s)" % [message, str(expected), str(actual)])


func _remove_save_bundle(path: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var full: String = path + suffix
		if FileAccess.file_exists(full):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(full))


func _walk_dialogue_path(dialogue_id: String, choice_indices: Array[int]) -> void:
	var started: bool = bool(_dlg.call("start_dialogue", dialogue_id))
	_assert_true(started, "started dialogue %s" % dialogue_id)
	var choice_cursor: int = 0
	var guard: int = 0
	while bool(_dlg.call("is_active")) and guard < 32:
		guard += 1
		var choices_var: Variant = _dlg.call("get_available_choices")
		var choices: Array = choices_var as Array if choices_var is Array else []
		if not choices.is_empty():
			var idx: int = 0
			if choice_cursor < choice_indices.size():
				idx = choice_indices[choice_cursor]
				choice_cursor += 1
			_assert_true(bool(_dlg.call("select_choice", idx)), "selected choice %d in %s" % [idx, dialogue_id])
		else:
			_assert_true(bool(_dlg.call("advance")), "advanced dialogue %s" % dialogue_id)
	_assert_true(not bool(_dlg.call("is_active")), "dialogue %s terminated cleanly" % dialogue_id)


# --- Fase 1 tests ---

func test_required_directories() -> bool:
	var required_dirs: Array[String] = [
		"res://scenes/core",
		"res://scenes/maps",
		"res://scenes/entities",
		"res://scenes/buildings",
		"res://scenes/ui",
		"res://scripts/core",
		"res://scripts/systems",
		"res://scripts/entities",
		"res://shaders",
		"res://assets/models",
		"res://assets/textures",
		"res://data/dialogue",
		"res://data/items",
		"res://data/buildings",
		"res://data/crops",
		"res://docs/references",
	]
	for dir_path: String in required_dirs:
		_assert_true(DirAccess.dir_exists_absolute(dir_path), "directory exists: %s" % dir_path)
	return true


func test_carroca_intro_json() -> bool:
	var path: String = "res://data/dialogue/carroca_intro.json"
	_assert_true(FileAccess.file_exists(path), "carroca_intro.json exists")
	if not FileAccess.file_exists(path):
		return true

	var raw: String = FileAccess.get_file_as_string(path)
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw)
	_assert_eq(err, OK, "carroca_intro.json parses cleanly")
	if err != OK:
		return true

	var data: Variant = parser.data
	_assert_true(data is Dictionary, "carroca_intro.json root is Dictionary")
	if not (data is Dictionary):
		return true

	var dict: Dictionary = data as Dictionary
	_assert_eq(str(dict.get("id", "")), "carroca_intro", "dialogue id matches carroca_intro")
	var nodes_variant: Variant = dict.get("nodes", {})
	_assert_true(nodes_variant is Dictionary, "nodes is Dictionary")
	if nodes_variant is Dictionary:
		var nodes: Dictionary = nodes_variant as Dictionary
		_assert_true(nodes.has("start"), "nodes has start")
		_assert_true(nodes.has("maren_speaks"), "nodes has maren_speaks")
	return true


func test_visual_references_exist() -> bool:
	_assert_true(
		FileAccess.file_exists("res://docs/references/ref_01_estrada_ruinas.jpg"),
		"ref_01_estrada_ruinas.jpg exists"
	)
	_assert_true(
		FileAccess.file_exists("res://docs/references/ref_02_vila_pedravale.jpg"),
		"ref_02_vila_pedravale.jpg exists"
	)
	return true


func test_input_map_actions() -> bool:
	var required_actions: Array[String] = [
		"move_up",
		"move_down",
		"move_left",
		"move_right",
		"attack",
		"dodge",
		"interact",
		"toggle_lantern",
		"toggle_build_mode",
		"toggle_farm_mode",
		"select_slot_1",
		"select_slot_2",
	]
	for action: String in required_actions:
		_assert_true(InputMap.has_action(action), "InputMap has action: %s" % action)
		if InputMap.has_action(action):
			var events: Array[InputEvent] = InputMap.action_get_events(action)
			_assert_true(events.size() >= 1, "InputMap action has >= 1 event: %s" % action)
	return true


func test_nearest_texture_filter() -> bool:
	var filter_setting: int = int(
		ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)
	)
	_assert_eq(filter_setting, 0, "default canvas texture filter is Nearest (0)")
	return true


# --- Fase 2 tests ---

func test_autoloads_registered() -> bool:
	_assert_true(_gs != null, "autoload registered: GameState")
	_assert_true(_inv != null, "autoload registered: InventoryManager")
	_assert_true(_dlg != null, "autoload registered: DialogueManager")
	_assert_true(_mtm != null, "autoload registered: MapTransitionManager")
	return true


func test_json_databases_cross_references() -> bool:
	var items_db: Dictionary = _inv.get("items_db") as Dictionary
	var buildings_db: Dictionary = _inv.get("buildings_db") as Dictionary
	var crops_db: Dictionary = _inv.get("crops_db") as Dictionary

	_assert_true(items_db.size() >= 10, "items_db loaded >= 10 items")
	_assert_true(buildings_db.has("forja_rurik"), "buildings_db has forja_rurik")
	_assert_true(buildings_db.has("palicada_madeira"), "buildings_db has palicada_madeira")
	_assert_true(crops_db.has("wheat_winter"), "crops_db has wheat_winter")
	_assert_true(crops_db.has("silver_herb"), "crops_db has silver_herb")

	var valid_res_types: Array[String] = ["wood", "stone", "iron"]
	for item_id_var: Variant in items_db.keys():
		var item_id: String = str(item_id_var)
		var def: Dictionary = _inv.call("get_item_def", item_id) as Dictionary
		var item_type: String = str(def.get("type", ""))
		if item_type == "seed":
			var crop_id: String = str(def.get("crop_id", ""))
			_assert_true(crops_db.has(crop_id), "seed %s links valid crop %s" % [item_id, crop_id])
		elif item_type == "resource":
			var rtype: String = str(def.get("resource_type", ""))
			_assert_true(rtype in valid_res_types, "resource %s has valid resource_type %s" % [item_id, rtype])

	for crop_id_var: Variant in crops_db.keys():
		var crop_id: String = str(crop_id_var)
		var cdef: Dictionary = _inv.call("get_crop_def", crop_id) as Dictionary
		_assert_true(
			bool(_inv.call("has_item_def", str(cdef.get("seed_item_id", "")))),
			"crop %s seed_item_id exists" % crop_id
		)
		_assert_true(
			bool(_inv.call("has_item_def", str(cdef.get("harvest_item_id", "")))),
			"crop %s harvest_item_id exists" % crop_id
		)
	return true


func test_all_dialogue_graphs_valid() -> bool:
	var report: Dictionary = _dlg.call("validate_all_dialogues") as Dictionary
	for expected_file: String in ["carroca_intro.json", "garrick_pedravale.json", "corwin_chegada.json"]:
		_assert_true(report.has(expected_file), "dialogue report includes %s" % expected_file)
	for file_name_var: Variant in report.keys():
		var file_name: String = str(file_name_var)
		var probs_var: Variant = report[file_name_var]
		var probs: Array = probs_var as Array if probs_var is Array else ["invalid report"]
		_assert_eq(probs.size(), 0, "dialogue %s valid (%s)" % [file_name, str(probs)])
	return true


func test_dialogue_reactivity_and_no_duplicate_rewards() -> bool:
	var cases: Array[Dictionary] = [
		{ "choice": 0, "tone": "noble", "morale": 60, "garrick_wood": 4, "grim_respect": false },
		{ "choice": 1, "tone": "pragmatic", "morale": 50, "garrick_wood": 6, "grim_respect": false },
		{ "choice": 2, "tone": "grim", "morale": 45, "garrick_wood": 4, "grim_respect": true },
	]
	for cfg: Dictionary in cases:
		_gs.call("reset")
		var choice_idx: int = int(cfg["choice"])
		var expected_tone: String = str(cfg["tone"])
		var expected_morale: int = int(cfg["morale"])
		var expected_garrick_wood: int = int(cfg["garrick_wood"])
		var expected_grim_respect: bool = bool(cfg["grim_respect"])

		_walk_dialogue_path("carroca_intro", [choice_idx])
		_assert_eq(str(_gs.call("get_flag", "alden_tone", "")), expected_tone, "alden_tone set to %s" % expected_tone)
		_assert_eq(int(_inv.call("get_item_count", "flecha_ferro_negro")), 1, "carroca gives flecha_ferro_negro")
		_assert_eq(int(_inv.call("get_item_count", "tabua_carroca")), 6, "carroca gives 6 wood")
		_assert_eq(int(_inv.call("get_item_count", "item_trigo_semente")), 3, "carroca gives 3 wheat seeds")
		_assert_eq(int(_inv.call("get_item_count", "item_erva_prata")), 2, "carroca gives 2 herb seeds")
		_assert_eq(str(_gs.call("get_objective_status", "escoltar_ate_pedravale")), "active", "escort objective unlocked")

		# Replaying completed dialogue must NOT duplicate rewards.
		_walk_dialogue_path("carroca_intro", [choice_idx])
		_assert_eq(int(_inv.call("get_item_count", "tabua_carroca")), 6, "replay does not duplicate wood")
		_assert_eq(int(_inv.call("get_item_count", "item_trigo_semente")), 3, "replay does not duplicate seeds")

		var wood_before_garrick: int = int(_inv.call("get_item_count", "tabua_carroca"))
		_walk_dialogue_path("garrick_pedravale", [0])
		_assert_eq(int(_gs.get("morale")), expected_morale, "garrick morale delta for %s" % expected_tone)
		_assert_eq(
			int(_inv.call("get_item_count", "tabua_carroca")) - wood_before_garrick,
			expected_garrick_wood,
			"garrick wood delta for %s" % expected_tone
		)
		_assert_eq(
			bool(_gs.call("get_flag", "rurik_respect_grim", false)),
			expected_grim_respect,
			"rurik_respect_grim for %s" % expected_tone
		)
		_assert_eq(str(_gs.call("get_objective_status", "escoltar_ate_pedravale")), "completed", "escort completed")
		_assert_eq(str(_gs.call("get_objective_status", "reerguer_pedravale")), "active", "rebuild active")

		_walk_dialogue_path("corwin_chegada", [0])
		_assert_eq(str(_gs.call("get_objective_status", "reerguer_pedravale")), "completed", "rebuild completed")
		_assert_eq(
			str(_gs.call("get_objective_status", "buscar_elfos_mata_batedores")),
			"active",
			"next act objective unlocked"
		)
		_assert_eq(bool(_gs.call("get_flag", "vertical_slice_completed", false)), true, "VS completion flag set")
		_assert_eq(str(_gs.get("atmosphere_state")), "campfire_climax", "atmosphere switched to campfire_climax")
	return true


func test_vertical_slice_economy_no_soft_lock() -> bool:
	var salvage_catalog: Dictionary = _gs.get("PEDRAVALE_SALVAGE_CATALOG") as Dictionary
	for choice_idx: int in [0, 1, 2]:
		_gs.call("reset")
		_walk_dialogue_path("carroca_intro", [choice_idx])
		_walk_dialogue_path("garrick_pedravale", [1])
		for node_id_var: Variant in salvage_catalog.keys():
			var node_id: String = str(node_id_var)
			var drop: Dictionary = salvage_catalog[node_id_var] as Dictionary
			for item_id_var: Variant in drop.keys():
				_inv.call("add_item", str(item_id_var), int(drop[item_id_var]))
			_gs.call("mark_salvage_collected", node_id)

		_assert_true(bool(_inv.call("pay_building_cost", "forja_rurik")), "can pay forge for tone choice %d" % choice_idx)
		_assert_true(bool(_inv.call("pay_building_cost", "palicada_madeira")), "can pay palisade for tone choice %d" % choice_idx)

	# Atomic failure: missing 1 iron must leave wood and stone untouched.
	_gs.call("reset")
	_inv.call("add_item", "tabua_carroca", 6)
	_inv.call("add_item", "pedra_bruta", 10)
	_inv.call("add_item", "sucata_ferro", 3)
	_assert_true(not bool(_inv.call("pay_building_cost", "forja_rurik")), "forge payment rejected when missing 1 iron")
	_assert_eq(int(_inv.call("get_resource_count", "wood")), 6, "wood untouched after failed atomic payment")
	_assert_eq(int(_inv.call("get_resource_count", "stone")), 10, "stone untouched after failed atomic payment")
	_assert_eq(int(_inv.call("get_resource_count", "iron")), 3, "iron untouched after failed atomic payment")
	return true


func test_rpg_modifier_stack_and_damage() -> bool:
	_gs.call("reset")
	var base_atk: int = int(_gs.call("get_derived_stat", "attack"))
	var base_morale_max: int = int(_gs.call("get_derived_stat", "morale"))
	_inv.call("add_item", "espada_guardiao", 1)
	_inv.call("add_item", "lampiao_ferro", 1)
	_assert_true(bool(_inv.call("equip_item", "espada_guardiao")), "equip espada_guardiao")
	_assert_true(bool(_inv.call("equip_item", "lampiao_ferro")), "equip lampiao_ferro")
	_assert_eq(int(_gs.call("get_derived_stat", "attack")), base_atk + 12, "sword adds +12 flat attack")
	_assert_eq(int(_gs.call("get_derived_stat", "morale")), base_morale_max + 5, "lantern adds +5 flat max morale")

	# Raising max HP then shrinking back must never free-heal current HP.
	_gs.set("hp", 60)
	_gs.call("add_stat_modifier", "max_hp", "flat", 40.0, "test_buff")
	_assert_eq(int(_gs.get("hp")), 60, "increasing max_hp does not heal current hp")
	_gs.set("hp", 130)
	_gs.call("remove_stat_modifiers_by_source", "test_buff")
	_assert_eq(int(_gs.get("hp")), 100, "removing max_hp buff clamps hp to derived max")

	_assert_true(bool(_inv.call("unequip_slot", "main_hand")), "unequip main_hand")
	_assert_true(bool(_inv.call("unequip_slot", "off_hand")), "unequip off_hand")
	_assert_eq(int(_gs.call("get_derived_stat", "attack")), base_atk, "attack returns to exact base")
	_assert_eq(int(_gs.call("get_derived_stat", "morale")), base_morale_max, "max morale returns to exact base")

	_assert_true(int(_gs.call("compute_damage", 5.0, 1000.0)) >= 1, "ratio damage formula always deals >= 1")
	_assert_eq(int(_gs.call("compute_damage", 20.0, 100.0)), 10, "K=100 defense halves damage")
	return true


func test_save_load_atomic_and_bak_fallback() -> bool:
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")
	_gs.call("set_flag", "alden_tone", "pragmatic")
	_gs.set("hp", 77)
	_gs.set("morale", 64)
	_gs.set("current_map_id", "pedravale")
	_gs.call("register_building", "forja_rurik", Vector2i(10, 8), 0)
	_gs.call("set_crop_state", Vector2i(-4, 5), {
		"crop_id": "wheat_winter",
		"stage": 2,
		"watered": true,
		"elapsed": 12.5,
	})
	_gs.call("mark_salvage_collected", "rubble_forge_west")
	_inv.call("add_item", "espada_guardiao", 1)
	_inv.call("equip_item", "espada_guardiao")
	_inv.call("add_item", "tabua_carroca", 8)

	_assert_eq(int(_gs.call("save_game", TEST_SAVE_PATH)), OK, "save state 1 ok")
	_gs.set("hp", 42)
	_assert_eq(int(_gs.call("save_game", TEST_SAVE_PATH)), OK, "save state 2 rotates state 1 to .bak")

	_gs.call("reset")
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), OK, "load state 2 ok")
	_assert_eq(int(_gs.get("hp")), 42, "restored hp == 42")
	_assert_eq(int(_gs.get("morale")), 64, "restored morale == 64")
	_assert_eq(str(_gs.call("get_flag", "alden_tone", "")), "pragmatic", "restored flag alden_tone")
	_assert_eq(int(_inv.call("get_item_count", "tabua_carroca")), 8, "restored wood count == 8")
	_assert_eq(str(_inv.call("get_equipped_item", "main_hand")), "espada_guardiao", "restored equipped sword")
	_assert_eq(int(_gs.call("get_derived_stat", "attack")), 22, "restored derived attack == 22")
	_assert_true(bool(_gs.call("has_building", "forja_rurik")), "restored forge building")
	var crop: Dictionary = _gs.call("get_crop_state", Vector2i(-4, 5)) as Dictionary
	_assert_eq(int(crop.get("stage", -1)), 2, "restored crop stage == 2")
	_assert_true(bool(crop.get("watered", false)), "restored crop watered flag")
	_assert_true(bool(_gs.call("is_salvage_collected", "rubble_forge_west")), "restored salvage node")

	# Truncate primary save to force fallback to .bak (state 1, hp == 77).
	var corrupt: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	corrupt.store_string("{\"version\": 1, \"hp\": ")
	corrupt.close()
	_gs.call("reset")
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), OK, "fallback to .bak succeeds")
	_assert_eq(int(_gs.get("hp")), 77, ".bak restored state 1 hp == 77")

	# Future version save must be rejected without clobbering current state.
	var future_file: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	future_file.store_string("{\"version\": 999, \"hp\": 1}")
	future_file.close()
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), ERR_FILE_UNRECOGNIZED, "future version refused")
	_assert_eq(int(_gs.get("hp")), 77, "state preserved after refusing future save")

	_remove_save_bundle(TEST_SAVE_PATH)
	return true


func test_map_transition_preserves_state() -> bool:
	var default_save: String = str(_gs.get("DEFAULT_SAVE_PATH"))
	_remove_save_bundle(default_save)
	_gs.call("reset")
	_inv.call("add_item", "flecha_ferro_negro", 1)
	_gs.call("set_flag", "alden_tone", "noble")

	var events: Array[String] = []
	var on_start: Callable = func(_from_map: String, to_map: String, _spawn: String) -> void:
		events.append("start:" + to_map)
	var on_done: Callable = func(map_id: String, spawn_id: String) -> void:
		events.append("done:" + map_id + ":" + spawn_id)

	_mtm.connect("transition_started", on_start)
	_mtm.connect("transition_completed", on_done)

	_assert_eq(
		int(_mtm.call("transition_to", "unknown_map", "x", false, true)),
		ERR_INVALID_PARAMETER,
		"unknown map rejected"
	)
	_assert_eq(
		int(_mtm.call("transition_to", "pedravale", "bridge_south", false, false)),
		ERR_FILE_NOT_FOUND,
		"missing scene rejected when not dry_run"
	)
	_assert_eq(
		int(_mtm.call("transition_to", "pedravale", "bridge_south", true, true)),
		OK,
		"dry_run transition with autosave succeeds"
	)

	_mtm.disconnect("transition_started", on_start)
	_mtm.disconnect("transition_completed", on_done)

	_assert_true("start:pedravale" in events, "transition_started emitted")
	_assert_true("done:pedravale:bridge_south" in events, "transition_completed emitted")
	_assert_eq(str(_gs.get("current_map_id")), "pedravale", "current_map_id updated")
	_assert_eq(str(_mtm.call("consume_pending_spawn")), "bridge_south", "pending spawn consumed once")
	_assert_eq(str(_mtm.call("consume_pending_spawn")), "", "pending spawn cleared after consume")
	_assert_eq(int(_inv.call("get_item_count", "flecha_ferro_negro")), 1, "inventory preserved across transition")
	_assert_eq(str(_gs.call("get_flag", "alden_tone", "")), "noble", "flags preserved across transition")
	_assert_true(FileAccess.file_exists(default_save), "autosave file created on transition")

	_remove_save_bundle(default_save)
	return true


# --- Fase 3 / Ticket #3 tests (PixelViewport) ---

func test_pixel_shader_compiles_and_no_outlines() -> bool:
	var shader_path: String = "res://shaders/pixel_realistic_post.gdshader"
	_assert_true(FileAccess.file_exists(shader_path), "pixel_realistic_post.gdshader exists")
	var shader: Shader = load(shader_path) as Shader
	_assert_true(shader != null, "pixel_realistic_post.gdshader loads")
	if shader == null:
		return true

	var uniforms: Array = shader.get_shader_uniform_list()
	_assert_true(uniforms.size() >= 8, "shader compiled with >= 8 uniforms (got %d)" % uniforms.size())

	var source_lower: String = FileAccess.get_file_as_string(shader_path).to_lower()
	_assert_true(not source_lower.contains("hint_depth_texture"), "shader has no depth texture edge pass")
	_assert_true(
		not source_lower.contains("hint_normal_roughness_texture"),
		"shader has no normal-roughness edge pass"
	)
	_assert_true(not source_lower.contains("sobel"), "shader has no sobel outline pass")
	return true


func test_pixel_viewport_resolutions_and_camera() -> bool:
	var packed: PackedScene = load("res://scenes/core/pixel_viewport.tscn") as PackedScene
	_assert_true(packed != null, "pixel_viewport.tscn loads")
	if packed == null:
		return true

	var pv: Control = packed.instantiate() as Control
	root.add_child(pv)
	await process_frame

	var sv: SubViewport = pv.get_node_or_null("SubViewport") as SubViewport
	var display: TextureRect = pv.get_node_or_null("PixelDisplay") as TextureRect
	var rig: Node3D = pv.get_node_or_null("SubViewport/CameraRig") as Node3D
	var cam: Camera3D = pv.get_node_or_null("SubViewport/CameraRig/Camera3D") as Camera3D

	_assert_true(sv != null and display != null and rig != null and cam != null, "PixelViewport hierarchy intact")
	if sv != null and display != null and rig != null and cam != null:
		_assert_eq(sv.size, Vector2i(640, 360), "default SubViewport resolution is 640x360")
		_assert_eq(display.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "PixelDisplay filter is Nearest")
		_assert_eq(sv.msaa_3d, Viewport.MSAA_DISABLED, "SubViewport MSAA 3D disabled")
		_assert_true(display.texture != null, "PixelDisplay bound to SubViewport texture")

		_assert_true(bool(pv.call("set_resolution_preset", "480x270")), "switch to 480x270 preset")
		_assert_eq(sv.size, Vector2i(480, 270), "SubViewport updated to 480x270")
		var sm: ShaderMaterial = display.material as ShaderMaterial
		_assert_true(sm != null, "PixelDisplay uses ShaderMaterial")
		if sm != null:
			_assert_eq(sm.get_shader_parameter("pixel_resolution"), Vector2(480.0, 270.0), "shader uniform synced to 480x270")

		_assert_true(bool(pv.call("set_resolution_preset", "640x360")), "switch back to 640x360 preset")
		_assert_eq(sv.size, Vector2i(640, 360), "SubViewport restored to 640x360")

		_assert_true(not bool(pv.call("set_resolution_preset", "999x999")), "invalid preset rejected")

		_assert_true(cam.current, "Camera3D is current inside SubViewport")
		_assert_eq(cam.projection, Camera3D.PROJECTION_ORTHOGONAL, "Camera3D is orthogonal")
		_assert_true(absf(rig.rotation_degrees.x - (-35.264)) < 0.05, "CameraRig pitch is -35.264 deg")
		_assert_true(absf(rig.rotation_degrees.y - 45.0) < 0.05, "CameraRig yaw is 45 deg")

	pv.queue_free()
	await process_frame
	return true


func test_camera_pixel_snapping_and_framerate_independence() -> bool:
	var rig_script: GDScript = load("res://scripts/core/pixel_camera_rig.gd") as GDScript
	_assert_true(rig_script != null, "pixel_camera_rig.gd loads")
	if rig_script == null:
		return true

	var rig_30: Node3D = rig_script.new() as Node3D
	var rig_144: Node3D = rig_script.new() as Node3D
	root.add_child(rig_30)
	root.add_child(rig_144)
	rig_30.call("set_viewport_height", 360)
	rig_144.call("set_viewport_height", 360)
	rig_30.set("pixel_snapping_enabled", true)
	rig_144.set("pixel_snapping_enabled", true)

	var target_x: float = 0.0
	var speed: float = 6.0
	for _i: int in range(60):
		target_x += speed * (1.0 / 30.0)
		rig_30.call("step_follow", Vector3(target_x, 0.0, 0.0), 1.0 / 30.0)
	var lag_30: float = absf(target_x - (rig_30.call("get_focus_position") as Vector3).x)

	target_x = 0.0
	for _i: int in range(288):
		target_x += speed * (1.0 / 144.0)
		rig_144.call("step_follow", Vector3(target_x, 0.0, 0.0), 1.0 / 144.0)
	var lag_144: float = absf(target_x - (rig_144.call("get_focus_position") as Vector3).x)

	var max_lag: float = maxf(lag_30, lag_144)
	_assert_true(max_lag > 0.1, "camera follow has expected trailing lag (30fps=%.3f 144fps=%.3f)" % [lag_30, lag_144])
	_assert_true(
		absf(lag_30 - lag_144) <= 0.15 * max_lag,
		"camera follow is framerate independent (30fps=%.3f 144fps=%.3f)" % [lag_30, lag_144]
	)

	var texel: float = float(rig_30.call("get_texel_world_size"))
	var basis: Basis = rig_30.global_transform.basis
	var px: float = rig_30.global_position.dot(basis.x) / texel
	var py: float = rig_30.global_position.dot(basis.y) / texel
	_assert_true(absf(px - roundf(px)) < 0.001, "camera snapped X lies on integer texel grid")
	_assert_true(absf(py - roundf(py)) < 0.001, "camera snapped Y lies on integer texel grid")

	var move_up: Vector3 = rig_30.call("get_isometric_move_direction", Vector2(0.0, -1.0)) as Vector3
	var move_right: Vector3 = rig_30.call("get_isometric_move_direction", Vector2(1.0, 0.0)) as Vector3
	_assert_true(absf(move_up.length() - 1.0) < 0.001, "isometric move_up is normalized")
	_assert_true(absf(move_right.length() - 1.0) < 0.001, "isometric move_right is normalized")
	_assert_true(absf(move_up.dot(move_right)) < 0.001, "isometric move axes are orthogonal")

	rig_30.queue_free()
	rig_144.queue_free()
	await process_frame
	return true


func test_pixel_viewport_showcase_3d_visibility_and_atmosphere() -> bool:
	_gs.call("reset")
	var packed: PackedScene = load("res://scenes/core/pixel_viewport_showcase.tscn") as PackedScene
	_assert_true(packed != null, "pixel_viewport_showcase.tscn loads")
	if packed == null:
		return true

	var showcase: Node = packed.instantiate()
	root.add_child(showcase)
	await process_frame
	await process_frame

	var pv: Control = showcase.get_node_or_null("PixelViewport") as Control
	var sv: SubViewport = pv.get_node_or_null("SubViewport") as SubViewport if pv != null else null
	var cam: Camera3D = sv.get_camera_3d() if sv != null else null
	_assert_true(pv != null and sv != null and cam != null, "showcase SubViewport has active Camera3D")

	if pv != null and sv != null and cam != null:
		var env_node: WorldEnvironment = sv.get_node_or_null("WorldEnvironment") as WorldEnvironment
		_assert_true(env_node != null and env_node.environment != null, "WorldEnvironment configured")
		if env_node != null and env_node.environment != null:
			_assert_eq(env_node.environment.tonemap_mode, Environment.TONE_MAPPER_AGX, "tonemapper is AgX")

		var lights: Array = sv.find_children("*", "Light3D", true, false)
		var visible_lights: int = 0
		for l_var: Variant in lights:
			var l: Light3D = l_var as Light3D
			if l != null and l.is_visible_in_tree() and l.light_energy > 0.0:
				visible_lights += 1
		_assert_true(visible_lights >= 2, "showcase has >= 2 visible lights (got %d)" % visible_lights)

		var world_root: Node3D = pv.call("get_world_root") as Node3D
		var meshes: Array = world_root.find_children("*", "MeshInstance3D", true, false)
		_assert_true(meshes.size() >= 10, "showcase diorama built >= 10 meshes")
		for m_var: Variant in meshes:
			var mi: MeshInstance3D = m_var as MeshInstance3D
			if mi == null or not mi.is_visible_in_tree():
				continue
			_assert_true(mi.mesh != null, "mesh resource set on %s" % mi.name)
			_assert_true((mi.layers & cam.cull_mask) != 0, "mesh %s visible to camera cull_mask" % mi.name)
			var centre: Vector3 = mi.global_transform * mi.get_aabb().get_center()
			_assert_true(not cam.is_position_behind(centre), "mesh %s not behind camera" % mi.name)
			_assert_true(cam.global_position.distance_to(centre) <= cam.far, "mesh %s within camera far plane" % mi.name)

		# Testa os 4 climas diretamente e sincronização com GameState.
		var rain: GPUParticles3D = sv.get_node_or_null("RainParticles") as GPUParticles3D
		_assert_true(rain != null, "RainParticles present")
		if rain != null:
			var expected_rain: Dictionary = {
				"rainy_dusk": true,
				"dusk_hub": false,
				"night_raid": true,
				"campfire_climax": false,
			}
			for atmo_var: Variant in expected_rain.keys():
				var atmo_id: String = str(atmo_var)
				_gs.call("set_atmosphere", atmo_id)
				_assert_eq(str(pv.call("get_current_atmosphere")), atmo_id, "PixelViewport synced atmosphere %s" % atmo_id)
				_assert_eq(rain.emitting, bool(expected_rain[atmo_var]), "rain emitting matches %s" % atmo_id)

		# Raycast central no plano Y=0 deve atingir próximo de (-0.7, 0.0, -0.7) (foco em Y=0.7).
		var display: TextureRect = pv.get_node_or_null("PixelDisplay") as TextureRect
		var center_screen: Vector2 = display.global_position + display.size * 0.5
		var hit_info: Dictionary = pv.call("raycast_ground_plane", center_screen, 0.0) as Dictionary
		_assert_true(bool(hit_info.get("hit", false)), "center raycast hits ground plane")
		var hit_pos: Vector3 = hit_info.get("position", Vector3(999.0, 999.0, 999.0)) as Vector3
		_assert_true(
			hit_pos.distance_to(Vector3(-0.7, 0.0, -0.7)) < 0.35,
			"ground raycast matches expected isometric center (got %s)" % str(hit_pos)
		)

	showcase.queue_free()
	await process_frame
	_gs.call("reset")
	return true
