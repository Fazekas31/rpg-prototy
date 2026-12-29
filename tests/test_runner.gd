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
		"test_alden_movement_and_wall_collision",
		"test_alden_combat_stamina_dodge_and_lantern",
		"test_alden_10fps_stepped_animation",
		"test_alden_interaction_sensor",
		"test_combat_feedback_hitstop_and_trauma",
		"test_hud_event_driven_and_layout_multi_size",
		"test_orc_scout_ai_hysteresis_combat_and_death",
		"test_dialogue_ui_focus_navigation_and_layout",
		"test_estrada_bosque_pacing_and_reachability",
		"test_estrada_bosque_vertical_flow_and_portal",
		"test_pedravale_pacing_garrick_and_salvage_economy",
		"test_grid_system_farming_stages_campfire_and_persistence",
		"test_grid_system_construction_buildings_and_blocking",
		"test_vertical_slice_e2e_map01_to_corwin_climax",
		"test_pixel_viewport_forwards_real_input_events",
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

	for bid_var: Variant in buildings_db.keys():
		var bid: String = str(bid_var)
		var bdef: Dictionary = _inv.call("get_building_def", bid) as Dictionary
		var scene_path: String = str(bdef.get("scene_path", ""))
		_assert_true(
			not scene_path.is_empty() and ResourceLoader.exists(scene_path),
			"building %s scene_path exists: %s" % [bid, scene_path]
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
	_mtm.call("register_map", "missing_test_map", "res://scenes/maps/nonexistent_map.tscn")
	_assert_eq(
		int(_mtm.call("transition_to", "missing_test_map", "bridge_south", false, false)),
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


# --- Fase 3 / Ticket #4 tests (Alden, CombatFeedback, HUD) ---

func _spawn_playground() -> Node:
	_gs.call("reset")
	var packed: PackedScene = load("res://scenes/entities/alden_playground.tscn") as PackedScene
	if packed == null:
		return null
	var pg: Node = packed.instantiate()
	root.add_child(pg)
	await process_frame
	await physics_frame
	return pg


func test_alden_movement_and_wall_collision() -> bool:
	var pg: Node = await _spawn_playground()
	_assert_true(pg != null, "alden_playground.tscn loads")
	if pg == null:
		return true

	var alden: CharacterBody3D = pg.call("get_player") as CharacterBody3D
	_assert_true(alden != null, "playground provides Alden")
	if alden != null:
		# Move north-west (W = (0, -1)) em espaço isométrico: X e Z negativos.
		alden.global_position = Vector3(0.0, 0.0, 2.0)
		var start_pos: Vector3 = alden.global_position
		alden.call("set_test_move_input", Vector2(0.0, -1.0))
		for _i: int in range(18):
			await physics_frame
		alden.call("clear_test_move_input")
		_assert_true(alden.global_position.x < start_pos.x - 0.3, "isometric W moves toward -X")
		_assert_true(alden.global_position.z < start_pos.z - 0.3, "isometric W moves toward -Z")

		# Empurra diretamente contra NorthRuinWall (face frontal z = -3.35, cápsula r = 0.34).
		alden.global_position = Vector3(1.4, 0.0, -2.0)
		alden.call("set_test_move_input", Vector2(0.7071, -0.7071))
		for _i: int in range(45):
			await physics_frame
		alden.call("clear_test_move_input")
		_assert_true(
			alden.global_position.z > -3.35,
			"Alden blocked cleanly by NorthRuinWall (z=%.3f)" % alden.global_position.z
		)

	pg.queue_free()
	await process_frame
	return true


func test_alden_combat_stamina_dodge_and_lantern() -> bool:
	var pg: Node = await _spawn_playground()
	if pg == null:
		_assert_true(false, "alden_playground.tscn loads for combat test")
		return true

	var alden: CharacterBody3D = pg.call("get_player") as CharacterBody3D
	var pv: Control = pg.get_node("PixelViewport") as Control
	var world_root: Node3D = pv.call("get_world_root") as Node3D
	var dummy: Node3D = world_root.get_node_or_null("TrainingYard/TrainingDummy") as Node3D
	_assert_true(alden != null and dummy != null, "Alden and TrainingDummy present")

	if alden != null and dummy != null:
		alden.global_position = Vector3(1.8, 0.0, 0.7)
		dummy.global_position = Vector3(1.8, 0.0, -0.4)
		for _i: int in range(4):
			await physics_frame

		var stam_before: int = int(_gs.get("stamina"))
		var expected_dmg: int = int(_gs.call("compute_damage", float(_gs.call("get_derived_stat", "attack")), float(dummy.get("defense"))))
		_assert_true(bool(alden.call("try_attack", Vector3(0.0, 0.0, -1.0))), "try_attack succeeds")
		_assert_eq(int(_gs.get("stamina")), stam_before - 12, "attack consumes 12 stamina")
		_assert_true(not bool(alden.call("try_attack", Vector3(0.0, 0.0, -1.0))), "attack cooldown blocks instant repeat")

		for _i: int in range(20):
			await physics_frame
		_assert_eq(int(dummy.get("hit_count")), 1, "single swing hits dummy exactly once")
		_assert_eq(int(dummy.get("last_damage")), expected_dmg, "attack deals RPG formula damage")

		# Esquiva consome 24 de Vigor e garante i-frames contra dano.
		var stam_pre_dodge: int = int(_gs.get("stamina"))
		_assert_true(bool(alden.call("try_dodge", Vector3(1.0, 0.0, 0.0))), "try_dodge succeeds")
		_assert_eq(int(_gs.get("stamina")), stam_pre_dodge - 24, "dodge consumes 24 stamina")
		_assert_true(bool(alden.call("is_invulnerable")), "Alden invulnerable during dodge")
		var hp_pre_hit: int = int(_gs.get("hp"))
		_assert_eq(int(alden.call("take_damage", 50.0, Vector3.ZERO, null)), 0, "dodge i-frames block damage")
		_assert_eq(int(_gs.get("hp")), hp_pre_hit, "HP unchanged during dodge i-frames")

		# Aguarda tempo suficiente para regeneração de Vigor (delay 0.65s + regen).
		var stam_after_dodge: int = int(_gs.get("stamina"))
		for _i: int in range(65):
			await physics_frame
		_assert_true(
			int(_gs.get("stamina")) > stam_after_dodge,
			"stamina regenerates after delay (%d -> %d)" % [stam_after_dodge, int(_gs.get("stamina"))]
		)

		# Dano fora da esquiva reduz HP corretamente.
		var dealt: int = int(alden.call("take_damage", 20.0, Vector3.BACK, null))
		_assert_true(dealt > 0, "Alden takes mitigated damage outside dodge")
		_assert_eq(int(_gs.get("hp")), hp_pre_hit - dealt, "HP decreased by mitigated damage")

		# Lampião alterna OmniLight3D e GameState.lantern_lit.
		var lantern_light: OmniLight3D = alden.call("get_lantern_light") as OmniLight3D
		_assert_true(lantern_light != null and lantern_light.visible, "lantern initially lit")
		_assert_eq(bool(alden.call("toggle_lantern")), false, "toggle_lantern turns off")
		_assert_true(not lantern_light.visible and not bool(_gs.get("lantern_lit")), "lantern light & state off")
		_assert_eq(bool(alden.call("toggle_lantern")), true, "toggle_lantern turns back on")
		_assert_true(lantern_light.visible and bool(_gs.get("lantern_lit")), "lantern light & state on")

	pg.queue_free()
	await process_frame
	Engine.time_scale = 1.0
	return true


func test_alden_10fps_stepped_animation() -> bool:
	var pg: Node = await _spawn_playground()
	if pg == null:
		_assert_true(false, "alden_playground.tscn loads for anim test")
		return true

	var alden: CharacterBody3D = pg.call("get_player") as CharacterBody3D
	var anim: AnimationPlayer = alden.call("get_animation_player") as AnimationPlayer
	_assert_true(anim != null, "AnimationPlayer exists on Alden")
	if anim != null:
		for clip: String in ["idle", "walk", "attack", "dodge"]:
			_assert_true(anim.has_animation(clip), "Alden has animation clip: %s" % clip)
		_assert_eq(float(alden.call("get_stepped_anim_fps")), 10.0, "stepped animation locked at 10 FPS")
		_assert_eq(anim.speed_scale, 0.0, "AnimationPlayer driven discretely (speed_scale=0)")

		alden.call("set_test_move_input", Vector2(1.0, 0.0))
		for _i: int in range(17):
			await physics_frame
			var qt: float = float(alden.call("get_last_quantized_anim_time"))
			var grid_err: float = absf((qt * 10.0) - roundf(qt * 10.0))
			_assert_true(grid_err < 0.001, "quantized anim time snaps to 0.1s grid (got %.4f)" % qt)
		alden.call("clear_test_move_input")
		_assert_eq(str(alden.call("get_current_anim_state")), "walk", "moving triggers walk clip")

	pg.queue_free()
	await process_frame
	return true


func test_alden_interaction_sensor() -> bool:
	var pg: Node = await _spawn_playground()
	if pg == null:
		_assert_true(false, "alden_playground.tscn loads for interact test")
		return true

	var alden: CharacterBody3D = pg.call("get_player") as CharacterBody3D
	var pv: Control = pg.get_node("PixelViewport") as Control
	var world_root: Node3D = pv.call("get_world_root") as Node3D
	var marker: Area3D = world_root.get_node_or_null("TrainingYard/StoneMarker") as Area3D
	_assert_true(alden != null and marker != null, "Alden and StoneMarker present")

	if alden != null and marker != null:
		var interacted_count: Array[int] = [0]
		var on_interacted: Callable = func(_actor: Node) -> void:
			interacted_count[0] += 1
		marker.connect("interacted", on_interacted)

		alden.global_position = marker.global_position + Vector3(0.0, 0.0, 1.0)
		for _i: int in range(4):
			await physics_frame
		_assert_eq(str(alden.call("get_current_prompt")), "Examinar Marco de Pedravale", "InteractSensor detects marker prompt")
		_assert_true(bool(alden.call("try_interact")), "try_interact invokes marker")
		_assert_eq(interacted_count[0], 1, "marker interacted signal fired once")
		_assert_eq(int(marker.get("interact_count")), 1, "marker interact_count incremented")
		marker.disconnect("interacted", on_interacted)

	pg.queue_free()
	await process_frame
	return true


func test_combat_feedback_hitstop_and_trauma() -> bool:
	var fb_script: GDScript = load("res://scripts/core/combat_feedback.gd") as GDScript
	var rig_script: GDScript = load("res://scripts/core/pixel_camera_rig.gd") as GDScript
	_assert_true(fb_script != null and rig_script != null, "CombatFeedback and PixelCameraRig scripts load")
	if fb_script == null or rig_script == null:
		return true

	var rig: Node3D = rig_script.new() as Node3D
	var fb: Node = fb_script.new() as Node
	root.add_child(rig)
	root.add_child(fb)
	fb.set("camera_rig", rig)
	Engine.time_scale = 1.0

	fb.call("hit_stop", 0.08, 0.05)
	_assert_true(bool(fb.call("is_hit_stop_active")), "first hit_stop active")
	_assert_true(Engine.time_scale < 0.1, "Engine.time_scale slowed by hit_stop")

	fb.call("step_realtime_for_test", 0.03)
	fb.call("hit_stop", 0.12, 0.05)
	fb.call("step_realtime_for_test", 0.06)
	_assert_true(bool(fb.call("is_hit_stop_active")), "overlapping hit_stop keeps longer deadline")
	fb.call("step_realtime_for_test", 0.08)
	_assert_true(not bool(fb.call("is_hit_stop_active")), "hit_stop ended after deadline")
	_assert_eq(Engine.time_scale, 1.0, "Engine.time_scale restored to 1.0")

	fb.call("add_trauma", 0.6)
	fb.call("step_realtime_for_test", 0.5)
	_assert_eq(float(fb.call("get_trauma")), 0.0, "trauma decays to 0.0")
	_assert_eq(rig.get("shake_offset"), Vector2.ZERO, "camera shake_offset reset to ZERO")

	# Freeing mid-hit-stop must restore Engine.time_scale unconditionally.
	fb.call("hit_stop", 0.5, 0.05)
	fb.queue_free()
	rig.queue_free()
	await process_frame
	_assert_eq(Engine.time_scale, 1.0, "freeing CombatFeedback mid-hit-stop restores time_scale")
	Engine.time_scale = 1.0
	return true


func test_hud_event_driven_and_layout_multi_size() -> bool:
	_gs.call("reset")
	var packed: PackedScene = load("res://scenes/ui/hud.tscn") as PackedScene
	_assert_true(packed != null, "hud.tscn loads")
	if packed == null:
		return true

	var sizes: Array[Vector2i] = [
		Vector2i(1280, 720),
		Vector2i(1920, 1080),
		Vector2i(1536, 648),
	]
	for vp_size: Vector2i in sizes:
		var vp: SubViewport = SubViewport.new()
		vp.size = vp_size
		root.add_child(vp)
		var hud: Control = packed.instantiate() as Control
		vp.add_child(hud)
		await process_frame
		await process_frame

		_gs.call("modify_hp", -25)
		_gs.call("modify_stamina", -30)
		_gs.call("modify_morale", 10)
		_gs.call("unlock_objective", "escoltar_ate_pedravale")
		_inv.call("add_item", "tabua_carroca", 6)
		_inv.call("add_item", "pedra_bruta", 4)
		_inv.call("add_item", "sucata_ferro", 2)
		_inv.call("add_item", "item_trigo_semente", 3)
		_inv.call("add_item", "item_erva_prata", 2)
		hud.call("_on_lantern_toggled", false)
		hud.call("_on_interactable_changed", "Descansar na Fogueira (Avançar Cultivos e Salvar)", null)
		await process_frame
		await process_frame

		var hp_lbl: Label = hud.get_node("%HPLabel") as Label
		var stam_lbl: Label = hud.get_node("%StaminaLabel") as Label
		var mor_lbl: Label = hud.get_node("%MoraleLabel") as Label
		var obj_lbl: Label = hud.get_node("%ObjectiveLabel") as Label
		var lantern_lbl: Label = hud.get_node("%LanternLabel") as Label
		var prompt_lbl: Label = hud.get_node("%PromptLabel") as Label
		var res_lbl: Label = hud.get_node("%ResourcesLabel") as Label

		_assert_eq(hp_lbl.text, "HP 75/100", "HUD HP updated at %s" % str(vp_size))
		_assert_eq(stam_lbl.text, "Vigor 70/100", "HUD Stamina updated at %s" % str(vp_size))
		_assert_eq(mor_lbl.text, "Vontade 60/100", "HUD Morale updated at %s" % str(vp_size))
		_assert_true(obj_lbl.text.contains("Pedravale"), "HUD Objective updated at %s" % str(vp_size))
		_assert_true(lantern_lbl.text.contains("Apagado"), "HUD Lantern updated at %s" % str(vp_size))
		_assert_eq(prompt_lbl.text, "[E] Descansar na Fogueira (Avançar Cultivos e Salvar)", "HUD Prompt updated at %s" % str(vp_size))
		_assert_eq(res_lbl.text, "Mad: 6  Ped: 4  Fer: 2  |  Trigo: 3  Prata: 2", "HUD Resources updated at %s" % str(vp_size))

		var screen_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(vp_size))
		for node: Node in hud.find_children("*", "Control", true, false):
			var c: Control = node as Control
			if c != null and c.is_visible_in_tree():
				_assert_true(
					screen_rect.encloses(c.get_global_rect()),
					"HUD control %s fits inside %s (%s)" % [c.name, str(vp_size), str(c.get_global_rect())]
				)
				_assert_eq(
					c.mouse_filter,
					Control.MOUSE_FILTER_IGNORE,
					"HUD control %s ignores mouse clicks" % c.name
				)

		vp.queue_free()
		await process_frame
		_gs.call("reset")

	return true


# --- Fase 3 / Ticket #5 tests (OrcScout AI, DialogueUI, Mapa 01, Portal) ---

func test_orc_scout_ai_hysteresis_combat_and_death() -> bool:
	_gs.call("reset")
	var arena: Node3D = Node3D.new()
	root.add_child(arena)

	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_col: CollisionShape3D = CollisionShape3D.new()
	var floor_shape: BoxShape3D = BoxShape3D.new()
	floor_shape.size = Vector3(40.0, 1.0, 40.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	arena.add_child(floor_body)

	var alden_packed: PackedScene = load("res://scenes/entities/alden.tscn") as PackedScene
	var orc_packed: PackedScene = load("res://scenes/entities/orc_scout.tscn") as PackedScene
	_assert_true(alden_packed != null and orc_packed != null, "alden and orc_scout scenes load")
	if alden_packed == null or orc_packed == null:
		arena.queue_free()
		await process_frame
		return true

	var alden: CharacterBody3D = alden_packed.instantiate() as CharacterBody3D
	alden.set("input_enabled", false)
	alden.position = Vector3(18.0, 0.0, 0.0)
	arena.add_child(alden)

	var orc: CharacterBody3D = orc_packed.instantiate() as CharacterBody3D
	orc.position = Vector3(0.0, 0.0, 0.0)
	var pts: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(3.5, 0.0, 0.0)]
	orc.set("patrol_points", pts)
	arena.add_child(orc)

	var defeated_count: Array[int] = [0]
	var on_defeated: Callable = func(_o: Node) -> void:
		defeated_count[0] += 1
	orc.connect("defeated", on_defeated)

	await process_frame
	for _i: int in range(25):
		await physics_frame
	_assert_eq(str(orc.call("get_state_name")), "patrol", "orc starts in patrol")
	_assert_true(orc.global_position.x > 0.25, "orc moves toward patrol waypoint (x=%.2f)" % orc.global_position.x)

	# Entra no raio de detecção (5.0m <= 7.2m) e inicia perseguição após reaction_delay.
	alden.global_position = orc.global_position + Vector3(5.0, 0.0, 0.0)
	orc.call("force_perceive_now")
	for _i: int in range(32):
		await physics_frame
	_assert_eq(str(orc.call("get_state_name")), "chase", "orc transitions to chase inside detect_range")

	# Histerese: em 8.8m (> 7.2m, < 10.5m) continua perseguindo.
	alden.global_position = orc.global_position + Vector3(8.8, 0.0, 0.0)
	orc.call("force_perceive_now")
	for _i: int in range(10):
		await physics_frame
	_assert_eq(str(orc.call("get_state_name")), "chase", "orc keeps chasing inside hysteresis band")

	# Acima de lose_range (14.0m > 10.5m) retorna para patrulha após min_state_time.
	alden.global_position = orc.global_position + Vector3(14.0, 0.0, 0.0)
	orc.call("force_perceive_now")
	for _i: int in range(32):
		await physics_frame
	_assert_eq(str(orc.call("get_state_name")), "patrol", "orc returns to patrol beyond lose_range")

	# Telegraph -> Attack causa dano em Alden.
	_gs.set("hp", 100)
	alden.global_position = orc.global_position + Vector3(1.3, 0.0, 0.0)
	orc.call("force_perceive_now")
	for _i: int in range(120):
		await physics_frame
		if int(_gs.get("hp")) < 100:
			break
	_assert_true(int(_gs.get("hp")) < 100, "orc telegraph->attack damages Alden (hp=%d)" % int(_gs.get("hp")))

	# Equipa espada_guardiao (22 atk vs 15 def -> 19 dmg): 3 golpes derrotam 55 HP.
	var expected_dmg: int = int(_gs.call("compute_damage", 22.0, float(orc.get("defense"))))
	_assert_eq(expected_dmg, 19, "sword vs orc scout deals 19 mitigated damage")
	orc.call("take_damage", expected_dmg, Vector3.LEFT, alden)
	_assert_true(not bool(orc.call("is_dead")), "orc alive after hit 1")
	orc.call("take_damage", expected_dmg, Vector3.LEFT, alden)
	_assert_true(not bool(orc.call("is_dead")), "orc alive after hit 2")
	orc.call("take_damage", expected_dmg, Vector3.LEFT, alden)
	await physics_frame
	_assert_eq(bool(orc.call("is_dead")), true, "orc dead after hit 3")
	_assert_eq(defeated_count[0], 1, "orc defeated signal emitted once")
	var col_shape: CollisionShape3D = orc.get_node("CollisionShape3D") as CollisionShape3D
	_assert_true(col_shape.disabled, "dead orc collider disabled")

	orc.disconnect("defeated", on_defeated)
	arena.queue_free()
	await process_frame
	Engine.time_scale = 1.0
	return true


func test_dialogue_ui_focus_navigation_and_layout() -> bool:
	_gs.call("reset")
	var packed: PackedScene = load("res://scenes/ui/dialogue_ui.tscn") as PackedScene
	_assert_true(packed != null, "dialogue_ui.tscn loads")
	if packed == null:
		return true

	var sizes: Array[Vector2i] = [
		Vector2i(1280, 720),
		Vector2i(1920, 1080),
		Vector2i(1536, 648),
	]
	for vp_size: Vector2i in sizes:
		_gs.call("reset")
		var vp: SubViewport = SubViewport.new()
		vp.size = vp_size
		root.add_child(vp)
		var ui: Control = packed.instantiate() as Control
		vp.add_child(ui)
		await process_frame
		await process_frame

		_assert_true(bool(_dlg.call("start_dialogue", "carroca_intro")), "start carroca_intro at %s" % str(vp_size))
		await process_frame
		await process_frame
		_assert_true(ui.visible, "DialogueUI visible on start at %s" % str(vp_size))
		_assert_true(vp.gui_get_focus_owner() != null, "choice button has focus at %s" % str(vp_size))

		var screen_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(vp_size))
		for node: Node in ui.find_children("*", "Control", true, false):
			var c: Control = node as Control
			if c != null and c.is_visible_in_tree():
				_assert_true(
					screen_rect.encloses(c.get_global_rect()),
					"DialogueUI control %s fits inside %s (%s)" % [c.name, str(vp_size), str(c.get_global_rect())]
				)

		# Escolhe opção 0 -> reply linear -> continue -> maren_speaks -> encerrar.
		_assert_true(bool(_dlg.call("select_choice", 0)), "select choice 0")
		await process_frame
		_assert_true(vp.gui_get_focus_owner() != null, "continue button focused on linear node")
		_assert_true(bool(_dlg.call("advance")), "advance to maren_speaks")
		await process_frame
		_assert_true(bool(_dlg.call("advance")), "close dialogue on end node")
		await process_frame
		_assert_true(not ui.visible, "DialogueUI hidden after dialogue ends")
		_assert_eq(str(_gs.call("get_flag", "alden_tone", "")), "noble", "alden_tone persisted via UI flow")

		vp.queue_free()
		await process_frame

	return true


func test_estrada_bosque_pacing_and_reachability() -> bool:
	var map_script: GDScript = load("res://scripts/maps/estrada_bosque.gd") as GDScript
	_assert_true(map_script != null, "estrada_bosque.gd loads")
	if map_script == null:
		return true

	var beats: Array = map_script.get_script_constant_map()["LEVEL_BEATS"] as Array
	var rooms: Dictionary = map_script.get_script_constant_map()["ROOM_GRAPH"] as Dictionary
	_assert_true(not beats.is_empty(), "LEVEL_BEATS defined")
	_assert_eq(str((beats[0] as Dictionary).get("type", "")), "teach", "Map 01 opens with teach beat")
	_assert_eq(str((beats[beats.size() - 2] as Dictionary).get("type", "")), "rest", "rest beat before exit")

	# BFS com chaves/estados (level-design Pattern 3).
	var pending: Array[Dictionary] = [{ "room": "road_south", "keys": {} }]
	var visited: Dictionary = {}
	var reached_goal: bool = false
	while not pending.is_empty():
		var st: Dictionary = pending.pop_back() as Dictionary
		var room: String = str(st["room"])
		var have: Dictionary = (st["keys"] as Dictionary).duplicate()
		var info: Dictionary = rooms.get(room, {}) as Dictionary
		if info.has("grants"):
			have[str(info["grants"])] = true
		var key_names: Array[String] = []
		for k_var: Variant in have.keys():
			key_names.append(str(k_var))
		key_names.sort()
		var state_id: String = room + "|" + ",".join(key_names)
		if visited.has(state_id):
			continue
		visited[state_id] = true
		if room == "bridge_portal":
			reached_goal = true
			break
		var exits_var: Variant = info.get("exits", [])
		if exits_var is Array:
			for ex_var: Variant in exits_var as Array:
				var ex: Dictionary = ex_var as Dictionary
				var open: bool = not ex.has("needs") or have.has(str(ex["needs"]))
				if open:
					pending.append({ "room": str(ex["to"]), "keys": have })

	_assert_true(reached_goal, "Map 01 ROOM_GRAPH has no soft-lock from road_south to bridge_portal")
	return true


func test_estrada_bosque_vertical_flow_and_portal() -> bool:
	var default_save: String = str(_gs.get("DEFAULT_SAVE_PATH"))
	_remove_save_bundle(default_save)
	_gs.call("reset")

	var map_packed: PackedScene = load("res://scenes/maps/estrada_bosque.tscn") as PackedScene
	_assert_true(map_packed != null, "estrada_bosque.tscn loads")
	if map_packed == null:
		return true

	var map_node: Node = map_packed.instantiate()
	root.add_child(map_node)
	await process_frame
	await physics_frame

	var alden: CharacterBody3D = map_node.call("get_player") as CharacterBody3D
	var orcs: Array = map_node.call("get_orc_scouts") as Array
	var wagon_npc: Area3D = map_node.call("get_wagon_npc") as Area3D
	var portal: Area3D = map_node.call("get_bridge_portal") as Area3D

	_assert_true(alden != null and wagon_npc != null and portal != null, "Map 01 entities present")
	_assert_eq(orcs.size(), 2, "Map 01 spawns 2 orc scouts")
	_assert_eq(str(_inv.call("get_equipped_item", "main_hand")), "espada_guardiao", "starter sword equipped")
	_assert_eq(str(_inv.call("get_equipped_item", "off_hand")), "lampiao_ferro", "starter lantern equipped")
	_assert_true(bool(wagon_npc.call("is_blocked")), "wagon dialogue blocked while scouts alive")
	_assert_true(not bool(portal.call("is_unlocked")), "bridge portal locked before wagon dialogue")

	# Derrota os 2 batedores orcs.
	for orc_var: Variant in orcs:
		var orc: CharacterBody3D = orc_var as CharacterBody3D
		orc.call("take_damage", 999, Vector3.ZERO, alden)
	await physics_frame
	_assert_true(bool(_gs.call("is_encounter_defeated", "estrada_ambush")), "estrada_ambush marked defeated")
	_assert_true(not bool(wagon_npc.call("is_blocked")), "wagon dialogue unlocked after scouts defeated")

	# Interage com Rurik e Maren e conclui carroca_intro.json.
	wagon_npc.call("interact", alden)
	_assert_true(bool(_dlg.call("is_active")), "wagon interact opens carroca_intro")
	_assert_true(not bool(alden.get("input_enabled")), "player input locked during dialogue")
	_assert_true(bool(_dlg.call("select_choice", 1)), "pick pragmatic choice")
	_assert_true(bool(_dlg.call("advance")), "advance to maren_speaks")
	_assert_true(bool(_dlg.call("advance")), "finish carroca_intro")
	_assert_true(bool(alden.get("input_enabled")), "player input restored after dialogue")
	_assert_eq(str(_gs.call("get_flag", "alden_tone", "")), "pragmatic", "pragmatic flag recorded")
	_assert_eq(int(_inv.call("get_item_count", "flecha_ferro_negro")), 1, "black-iron arrow received")
	_assert_eq(int(_inv.call("get_item_count", "tabua_carroca")), 6, "6 planks received")
	_assert_eq(int(_inv.call("get_item_count", "item_trigo_semente")), 3, "3 wheat seeds received")
	_assert_eq(int(_inv.call("get_item_count", "item_erva_prata")), 2, "2 herb seeds received")
	_assert_eq(str(_gs.call("get_objective_status", "investigar_carroca")), "completed", "investigar_carroca completed")
	_assert_eq(str(_gs.call("get_objective_status", "escoltar_ate_pedravale")), "active", "escort objective active")
	_assert_true(bool(portal.call("is_unlocked")), "bridge portal unlocked after wagon dialogue")

	# Testa acionamento do portal com auto-save (dry_run para manter SceneTree de teste).
	portal.set("dry_run_transition", true)
	portal.call("interact", alden)
	_assert_eq(str(_gs.get("current_map_id")), "pedravale", "portal transitions state to pedravale")
	_assert_true(FileAccess.file_exists(default_save), "portal wrote autosave file")

	map_node.queue_free()
	await process_frame

	# Carrega o stub real pedravale.tscn confirmando consumo de pending_spawn.
	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	_assert_true(ped_packed != null, "pedravale.tscn arrival stub loads")
	if ped_packed != null:
		var ped_node: Node = ped_packed.instantiate()
		root.add_child(ped_node)
		await process_frame
		_assert_eq(str(ped_node.call("get_spawn_used")), "bridge_south", "pedravale consumed bridge_south spawn")
		_assert_eq(str(_gs.get("atmosphere_state")), "dusk_hub", "pedravale switched atmosphere to dusk_hub")
		ped_node.queue_free()
		await process_frame

	_remove_save_bundle(default_save)
	_gs.call("reset")
	Engine.time_scale = 1.0
	return true


# --- Fase 3 / Ticket #6 tests (Pedravale, Garrick, Salvage, GridSystem Farming, CampfireRest) ---

func test_pedravale_pacing_garrick_and_salvage_economy() -> bool:
	var map_script: GDScript = load("res://scripts/maps/pedravale.gd") as GDScript
	_assert_true(map_script != null, "pedravale.gd loads")
	if map_script == null:
		return true

	var beats: Array = map_script.get_script_constant_map()["LEVEL_BEATS"] as Array
	var rooms: Dictionary = map_script.get_script_constant_map()["ROOM_GRAPH"] as Dictionary
	_assert_true(beats.size() >= 4, "Pedravale LEVEL_BEATS defined")
	_assert_eq(str((beats[0] as Dictionary).get("type", "")), "rest", "Pedravale opens with rest beat")

	# BFS validando alcance sem soft-lock até north_palisade.
	var pending: Array[Dictionary] = [{ "room": "south_gate", "keys": {} }]
	var visited: Dictionary = {}
	var reached_north: bool = false
	while not pending.is_empty():
		var st: Dictionary = pending.pop_back() as Dictionary
		var room: String = str(st["room"])
		var have: Dictionary = (st["keys"] as Dictionary).duplicate()
		var info: Dictionary = rooms.get(room, {}) as Dictionary
		if info.has("grants"):
			have[str(info["grants"])] = true
		var key_names: Array[String] = []
		for k_var: Variant in have.keys():
			key_names.append(str(k_var))
		key_names.sort()
		var state_id: String = room + "|" + ",".join(key_names)
		if visited.has(state_id):
			continue
		visited[state_id] = true
		if room == "north_palisade":
			reached_north = true
			break
		var exits_var: Variant = info.get("exits", [])
		if exits_var is Array:
			for ex_var: Variant in exits_var as Array:
				var ex: Dictionary = ex_var as Dictionary
				var open: bool = not ex.has("needs") or have.has(str(ex["needs"]))
				if open:
					pending.append({ "room": str(ex["to"]), "keys": have })
	_assert_true(reached_north, "Pedravale ROOM_GRAPH has no soft-lock to north_palisade")

	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	_assert_true(ped_packed != null, "pedravale.tscn loads")
	if ped_packed == null:
		return true

	# Verifica os 3 tons de Alden em cena real (noble=0, pragmatic=1, grim=2).
	var tone_cases: Array[Dictionary] = [
		{ "choice": 0, "tone": "noble", "wood": 10, "morale": 60, "rurik_grim": false },
		{ "choice": 1, "tone": "pragmatic", "wood": 12, "morale": 50, "rurik_grim": false },
		{ "choice": 2, "tone": "grim", "wood": 10, "morale": 45, "rurik_grim": true },
	]
	for cfg: Dictionary in tone_cases:
		_gs.call("reset")
		_walk_dialogue_path("carroca_intro", [int(cfg["choice"])])
		var ped: Node = ped_packed.instantiate()
		root.add_child(ped)
		await process_frame
		await physics_frame

		var alden: CharacterBody3D = ped.call("get_player") as CharacterBody3D
		var garrick: Area3D = ped.call("get_garrick_npc") as Area3D
		var pile_w: Area3D = ped.call("get_salvage_pile", "rubble_forge_west") as Area3D
		var pile_e: Area3D = ped.call("get_salvage_pile", "rubble_forge_east") as Area3D
		var return_portal: Area3D = ped.call("get_return_portal") as Area3D
		_assert_true(
			alden != null and garrick != null and pile_w != null and pile_e != null and return_portal != null,
			"Pedravale core entities present (%s)" % str(cfg["tone"])
		)
		_assert_true(bool(return_portal.call("is_unlocked")), "return portal unlocked")

		# Fala com Garrick via NpcInteractable.
		garrick.call("interact", alden)
		_assert_true(bool(_dlg.call("is_active")), "Garrick starts garrick_pedravale (%s)" % str(cfg["tone"]))
		var guard: int = 0
		while bool(_dlg.call("is_active")) and guard < 20:
			guard += 1
			var choices_var: Variant = _dlg.call("get_available_choices")
			var choices: Array = choices_var as Array if choices_var is Array else []
			if not choices.is_empty():
				_assert_true(bool(_dlg.call("select_choice", 0)), "select Garrick choice")
			else:
				_assert_true(bool(_dlg.call("advance")), "advance Garrick line")

		_assert_eq(int(_gs.get("morale")), int(cfg["morale"]), "morale reaction matches tone %s" % str(cfg["tone"]))
		_assert_eq(
			bool(_gs.call("get_flag", "rurik_respect_grim", false)),
			bool(cfg["rurik_grim"]),
			"rurik_respect_grim matches tone %s" % str(cfg["tone"])
		)
		_assert_eq(str(_gs.call("get_objective_status", "reerguer_pedravale")), "active", "reerguer_pedravale unlocked")

		# Coleta escombros da forja e garante não duplicar.
		pile_w.call("interact", alden)
		pile_w.call("interact", alden)
		pile_e.call("interact", alden)
		_assert_true(not pile_w.visible and not pile_w.monitorable, "west salvage hidden after pickup")
		_assert_true(not pile_e.visible and not pile_e.monitorable, "east salvage hidden after pickup")

		var wood: int = int(_inv.call("get_resource_count", "wood"))
		var stone: int = int(_inv.call("get_resource_count", "stone"))
		var iron: int = int(_inv.call("get_resource_count", "iron"))
		_assert_eq(wood, int(cfg["wood"]), "total wood for %s" % str(cfg["tone"]))
		_assert_eq(stone, 10, "total stone for %s" % str(cfg["tone"]))
		_assert_eq(iron, 4, "total iron for %s" % str(cfg["tone"]))
		_assert_true(wood >= 10 and stone >= 10 and iron >= 4, "zero soft-lock resources met (%s)" % str(cfg["tone"]))

		ped.queue_free()
		await process_frame

		# Recarrega cena garantindo que escombros coletados permanecem ocultos/desativados.
		var ped_reload: Node = ped_packed.instantiate()
		root.add_child(ped_reload)
		await process_frame
		var rw: Area3D = ped_reload.call("get_salvage_pile", "rubble_forge_west") as Area3D
		var re: Area3D = ped_reload.call("get_salvage_pile", "rubble_forge_east") as Area3D
		_assert_true(not rw.visible and not re.visible, "salvage stays hidden across scene reload (%s)" % str(cfg["tone"]))
		ped_reload.queue_free()
		await process_frame

	_gs.call("reset")
	return true


func test_grid_system_farming_stages_campfire_and_persistence() -> bool:
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")
	_inv.call("add_item", "item_trigo_semente", 3)
	_inv.call("add_item", "item_erva_prata", 2)

	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	_assert_true(ped_packed != null, "pedravale.tscn loads for farming test")
	if ped_packed == null:
		return true

	var ped: Node = ped_packed.instantiate()
	root.add_child(ped)
	await process_frame
	await physics_frame

	var alden: CharacterBody3D = ped.call("get_player") as CharacterBody3D
	var grid: Node3D = ped.call("get_grid_system") as Node3D
	var campfire: Area3D = ped.call("get_campfire") as Area3D
	var hud: Control = ped.call("get_hud") as Control
	_assert_true(alden != null and grid != null and campfire != null and hud != null, "farming scene refs present")
	campfire.set("save_path_override", TEST_SAVE_PATH)

	# Teste de coordenadas 1x1m e zonas compartilhadas (Ticket #6 + #7).
	var sample_cell: Vector2i = Vector2i(-4, 4)
	var world_pt: Vector3 = grid.call("cell_to_world", sample_cell, 0.0) as Vector3
	_assert_eq(grid.call("world_to_cell", world_pt), sample_cell, "world<->cell round-trip")
	_assert_eq(str(grid.call("get_cell_zone", sample_cell)), "farm_zone", "southwest cell in farm_zone")
	_assert_eq(str(grid.call("get_cell_zone", Vector2i(6, -2))), "forge_site", "southeast cell in forge_site")
	_assert_eq(str(grid.call("get_cell_zone", Vector2i(3, -8))), "defense_perimeter", "northeast cell in defense_perimeter")
	_assert_true(bool(grid.call("can_place_footprint", Vector2i(5, -3), Vector2i(3, 3), "forge_site")), "3x3 forge_site footprint free")
	_assert_true(bool(grid.call("can_place_footprint", Vector2i(2, -9), Vector2i(2, 1), "defense_perimeter")), "2x1 defense footprint free")
	_assert_true(not bool(grid.call("can_place_footprint", Vector2i(-4, 4), Vector2i(3, 3), "forge_site")), "rejects forge inside farm_zone")
	_assert_eq(str(grid.call("interact_farm_cell", Vector2i(0, 0))), "invalid", "cannot farm outside farm_zone")

	# Alternância do modo Agricultura trava combate em Alden e atualiza HUD.
	var mode_lbl: Label = hud.get_node("%ModeLabel") as Label
	grid.call("toggle_farm_mode")
	_assert_eq(str(grid.call("get_mode_name")), "farm", "farm mode active")
	_assert_eq(bool(alden.get("allow_combat_actions")), false, "combat actions muted while farming")
	_assert_true(mode_lbl.text.contains("Agricultura"), "HUD mode label shows Agricultura")
	grid.call("toggle_farm_mode")
	_assert_eq(str(grid.call("get_mode_name")), "none", "farm mode closed")
	_assert_eq(bool(alden.get("allow_combat_actions")), true, "combat actions restored outside farm mode")

	# Reentra em modo Agricultura e cultiva Trigo-de-Inverno (slot 1) e Raiz de Prata (slot 2).
	grid.call("toggle_farm_mode")
	var wheat_cell: Vector2i = Vector2i(-4, 4)
	var herb_cell: Vector2i = Vector2i(-3, 4)
	var dry_cell: Vector2i = Vector2i(-4, 5)

	grid.call("select_slot", 1)
	grid.call("set_cursor_cell", wheat_cell)
	_assert_eq(str(grid.call("interact_farm_cell", wheat_cell)), "tilled", "wheat cell tilled")
	_assert_eq(str(grid.call("interact_farm_cell", wheat_cell)), "planted", "wheat planted")
	_assert_eq(int(_inv.call("get_item_count", "item_trigo_semente")), 2, "wheat seed consumed")
	_assert_eq(str(grid.call("interact_farm_cell", wheat_cell)), "watered", "wheat watered")

	# Célula plantada SEM rega não pode avançar.
	_assert_eq(str(grid.call("interact_farm_cell", dry_cell)), "tilled", "dry cell tilled")
	_assert_eq(str(grid.call("interact_farm_cell", dry_cell)), "planted", "dry wheat planted")

	grid.call("select_slot", 2)
	grid.call("set_cursor_cell", herb_cell)
	_assert_eq(str(grid.call("interact_farm_cell", herb_cell)), "tilled", "herb cell tilled")
	_assert_eq(str(grid.call("interact_farm_cell", herb_cell)), "planted", "silver herb planted")
	_assert_eq(int(_inv.call("get_item_count", "item_erva_prata")), 1, "herb seed consumed")
	_assert_eq(str(grid.call("interact_farm_cell", herb_cell)), "watered", "silver herb watered")

	# Progressão por tempo (~20s por estágio) só avança células regadas.
	var grown_by_time: int = int(grid.call("step_crop_growth", 20.0))
	_assert_eq(grown_by_time, 2, "20s grows both watered crops (not dry cell)")
	_assert_eq(int(grid.call("get_crop_visual_stage", wheat_cell)), 1, "wheat reached sprout (1)")
	_assert_eq(int(grid.call("get_crop_visual_stage", herb_cell)), 1, "herb reached sprout (1)")
	_assert_eq(int(grid.call("get_crop_visual_stage", dry_cell)), 0, "unwatered crop stays at seed (0)")

	# Descansar na Fogueira avança 1 estágio, cura HP, restaura Vigor e salva em disco.
	_gs.call("modify_hp", -40)
	_gs.call("modify_stamina", -50)
	campfire.call("interact", alden)
	_assert_eq(int(grid.call("get_crop_visual_stage", wheat_cell)), 2, "campfire advances wheat to growing (2)")
	_assert_eq(int(grid.call("get_crop_visual_stage", herb_cell)), 2, "campfire advances herb to growing (2)")
	_assert_eq(int(grid.call("get_crop_visual_stage", dry_cell)), 0, "campfire skips unwatered cell")
	_assert_eq(int(_gs.get("hp")), 85, "campfire healed 25 HP (60->85)")
	_assert_eq(int(_gs.get("stamina")), 100, "campfire restored stamina to max")
	_assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "campfire saved game atomically")

	# Simula reinício completo: reset -> load_game -> reinstancia pedravale.tscn.
	ped.queue_free()
	await process_frame
	_gs.call("reset")
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), OK, "reloaded campfire save")

	var ped2: Node = ped_packed.instantiate()
	root.add_child(ped2)
	await process_frame
	await physics_frame

	var alden2: CharacterBody3D = ped2.call("get_player") as CharacterBody3D
	var grid2: Node3D = ped2.call("get_grid_system") as Node3D
	var campfire2: Area3D = ped2.call("get_campfire") as Area3D
	campfire2.set("save_path_override", TEST_SAVE_PATH)

	_assert_eq(int(grid2.call("get_crop_visual_stage", wheat_cell)), 2, "wheat stage 2 restored from save")
	_assert_eq(int(grid2.call("get_crop_visual_stage", herb_cell)), 2, "herb stage 2 restored from save")
	var restored_w: Dictionary = grid2.call("get_crop_cell_state", wheat_cell) as Dictionary
	_assert_eq(bool(restored_w.get("watered", false)), true, "wheat watered flag restored")

	# Mais um descanso leva ambos ao estágio 3 (Colheita) e permite colher.
	campfire2.call("interact", alden2)
	_assert_eq(int(grid2.call("get_crop_visual_stage", wheat_cell)), 3, "wheat harvestable (3)")
	_assert_eq(int(grid2.call("get_crop_visual_stage", herb_cell)), 3, "herb harvestable (3)")
	_assert_eq(str(grid2.call("interact_farm_cell", wheat_cell)), "harvested", "wheat harvested")
	_assert_eq(str(grid2.call("interact_farm_cell", herb_cell)), "harvested", "herb harvested")
	_assert_eq(int(_inv.call("get_item_count", "trigo_colhido")), 2, "received 2x trigo_colhido")
	_assert_eq(int(_inv.call("get_item_count", "erva_prata_colhida")), 2, "received 2x erva_prata_colhida")
	_assert_eq(int(grid2.call("get_crop_visual_stage", wheat_cell)), -1, "wheat cell reset to tilled empty")
	var post_harvest_gs: Dictionary = _gs.call("get_crop_state", wheat_cell) as Dictionary
	_assert_eq(str(post_harvest_gs.get("crop_id", "bad")), "", "GameState crop reset after harvest")

	ped2.queue_free()
	await process_frame
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")
	return true


# --- Fase 3 / Ticket #7 tests (Construção, Investida Noturna, Corwin e E2E Vertical Slice) ---

func test_grid_system_construction_buildings_and_blocking() -> bool:
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")

	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	_assert_true(ped_packed != null, "pedravale.tscn loads for construction test")
	if ped_packed == null:
		return true

	var ped: Node = ped_packed.instantiate()
	root.add_child(ped)
	await process_frame
	await physics_frame

	var alden: CharacterBody3D = ped.call("get_player") as CharacterBody3D
	var grid: Node3D = ped.call("get_grid_system") as Node3D
	var hud: Control = ped.call("get_hud") as Control
	var forge_ruins: Node3D = ped.call("get_forge_ruins") as Node3D
	var rurik: Node3D = ped.call("get_rurik_visual") as Node3D
	var mode_lbl: Label = hud.get_node("%ModeLabel") as Label

	_assert_true(bool(grid.call("is_build_mode_enabled")), "build mode enabled in Pedravale")
	_assert_true(forge_ruins != null and rurik != null, "forge ruins and Rurik visual present")

	# Alternância do modo Construção (B) trava ações de combate e atualiza HUD.
	grid.call("toggle_build_mode")
	_assert_eq(str(grid.call("get_mode_name")), "build", "build mode active")
	_assert_eq(bool(alden.get("allow_combat_actions")), false, "combat muted in build mode")
	_assert_true(mode_lbl.text.contains("Construção"), "HUD displays Construção mode")
	grid.call("toggle_build_mode")
	_assert_eq(str(grid.call("get_mode_name")), "none", "build mode closed")
	_assert_eq(bool(alden.get("allow_combat_actions")), true, "combat restored outside build mode")

	# Sem recursos suficientes -> falha atômica sem descontar nenhum material.
	_inv.call("add_item", "tabua_carroca", 3)
	_assert_eq(str(grid.call("place_building", "forja_rurik", Vector2i(5, -3))), "insufficient_resources", "forge rejected without full materials")
	_assert_eq(int(_inv.call("get_resource_count", "wood")), 3, "failed build did not consume partial wood")
	_assert_eq(str(grid.call("place_building", "palicada_madeira", Vector2i(-4, 4))), "invalid_placement", "palisade rejected in farm_zone")

	# Concede materiais suficientes (10 madeira, 10 pedra, 4 ferro).
	_inv.call("add_item", "tabua_carroca", 7)
	_inv.call("add_item", "pedra_bruta", 10)
	_inv.call("add_item", "sucata_ferro", 4)

	# Snap automático a partir do centro de forge_site (6, -2) -> origem (5, -3).
	var snapped_origin: Vector2i = grid.call("resolve_build_origin", Vector2i(6, -2), "forja_rurik") as Vector2i
	_assert_eq(snapped_origin, Vector2i(5, -3), "resolve_build_origin snaps center of forge_site to (5, -3)")

	var morale_before: int = int(_gs.get("morale"))
	_assert_eq(str(grid.call("place_building", "forja_rurik", snapped_origin)), "built", "forja_rurik built cleanly")
	await process_frame
	_assert_eq(int(_inv.call("get_resource_count", "wood")), 4, "forge consumed 6 wood")
	_assert_eq(int(_inv.call("get_resource_count", "stone")), 0, "forge consumed 10 stone")
	_assert_eq(int(_inv.call("get_resource_count", "iron")), 0, "forge consumed 4 iron")
	_assert_eq(int(_gs.get("morale")), morale_before + 15, "forge granted +15 morale")
	_assert_true(not forge_ruins.visible, "ForgeRuins hidden after rebuild")
	_assert_eq(bool(_gs.call("get_flag", "forge_rebuilt", false)), true, "forge_rebuilt flag set")
	_assert_eq(str(grid.call("place_building", "forja_rurik", Vector2i(5, -3))), "already_built", "unique forge cannot be built twice")

	var forge_node: Node3D = grid.call("get_building_node", "forja_rurik") as Node3D
	_assert_true(forge_node != null, "ForgeRurik instance spawned")
	if forge_node != null:
		_assert_true(bool(forge_node.call("is_lit")), "ForgeRurik hearth light is lit")
		_assert_true(bool(forge_node.call("is_smoke_emitting")), "ForgeRurik chimney smoke emitting")
		var anchor: Vector3 = forge_node.call("get_rurik_anchor_world_pos") as Vector3
		_assert_true(rurik.global_position.distance_to(anchor) < 0.05, "Rurik relocated to forge anvil")

	# Constrói Paliçada Defensiva (2x1) no perímetro nordeste -> dispara investida noturna.
	var raid_events: Array[int] = [0]
	var on_raid: Callable = func(cnt: int) -> void:
		raid_events[0] = cnt
	ped.connect("night_raid_started", on_raid)
	_assert_eq(str(grid.call("place_building", "palicada_madeira", Vector2i(3, -8))), "built", "palicada_madeira built")
	await physics_frame
	_assert_eq(int(_inv.call("get_resource_count", "wood")), 0, "palisade consumed 4 wood")
	_assert_eq(raid_events[0], 2, "night raid started with 2 raiders")
	_assert_eq(bool(ped.call("is_night_raid_active")), true, "night raid marked active")
	_assert_eq(str(_gs.get("atmosphere_state")), "night_raid", "atmosphere shifted to night_raid")

	var pal_node: StaticBody3D = grid.call("get_building_node", "palicada_madeira") as StaticBody3D
	_assert_true(pal_node != null and bool(pal_node.call("blocks_enemies")), "PalisadeWall blocks enemies")

	# Verifica fisicamente que um batedor orc é bloqueado pela Paliçada Defensiva.
	var orc_packed: PackedScene = load("res://scenes/entities/orc_scout.tscn") as PackedScene
	var test_orc: CharacterBody3D = orc_packed.instantiate() as CharacterBody3D
	test_orc.name = "BlockerProbeOrc"
	test_orc.position = Vector3(3.5, 0.0, -9.2)
	var patrol: Array[Vector3] = [Vector3(3.5, 0.0, -6.0)]
	test_orc.set("patrol_points", patrol)
	test_orc.set("detect_range", 0.0)
	var world_root: Node3D = (ped.get_node("PixelViewport") as Control).call("get_world_root") as Node3D
	world_root.add_child(test_orc)
	for _i: int in range(50):
		await physics_frame
	_assert_true(
		test_orc.global_position.z < -8.2,
		"PalisadeWall physically blocked orc scout (z=%.2f)" % test_orc.global_position.z
	)
	test_orc.queue_free()

	# Salva, recarrega em nova instância e confirma construções restauradas.
	_assert_eq(int(_gs.call("save_game", TEST_SAVE_PATH)), OK, "saved built village state")
	ped.disconnect("night_raid_started", on_raid)
	ped.queue_free()
	await process_frame

	_gs.call("reset")
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), OK, "loaded built village state")
	var ped_reload: Node = ped_packed.instantiate()
	root.add_child(ped_reload)
	await process_frame
	await physics_frame
	var grid_r: Node3D = ped_reload.call("get_grid_system") as Node3D
	var forge_r: Node3D = grid_r.call("get_building_node", "forja_rurik") as Node3D
	var pal_r: Node3D = grid_r.call("get_building_node", "palicada_madeira") as Node3D
	_assert_true(forge_r != null and pal_r != null, "ForgeRurik and PalisadeWall restored on reload")
	_assert_true(not (ped_reload.call("get_forge_ruins") as Node3D).visible, "ForgeRuins stayed hidden on reload")

	ped_reload.queue_free()
	await process_frame
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")
	return true


func test_vertical_slice_e2e_map01_to_corwin_climax() -> bool:
	var default_save: String = str(_gs.get("DEFAULT_SAVE_PATH"))
	_remove_save_bundle(default_save)
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")

	# 1. Mapa 01 — Estrada do Bosque: derrota 2 orcs, fala com Rurik/Maren (pragmatic), cruza ponte.
	var road_packed: PackedScene = load("res://scenes/maps/estrada_bosque.tscn") as PackedScene
	var road: Node = road_packed.instantiate()
	root.add_child(road)
	await process_frame
	await physics_frame

	var alden_m1: CharacterBody3D = road.call("get_player") as CharacterBody3D
	for orc_var: Variant in road.call("get_orc_scouts") as Array:
		(orc_var as CharacterBody3D).call("take_damage", 999, Vector3.ZERO, alden_m1)
	await physics_frame
	(road.call("get_wagon_npc") as Area3D).call("interact", alden_m1)
	_assert_true(bool(_dlg.call("select_choice", 1)), "E2E picked pragmatic tone at wagon")
	_assert_true(bool(_dlg.call("advance")), "E2E advanced maren_speaks")
	_assert_true(bool(_dlg.call("advance")), "E2E finished carroca_intro")

	var bridge_portal: Area3D = road.call("get_bridge_portal") as Area3D
	bridge_portal.set("dry_run_transition", true)
	bridge_portal.call("interact", alden_m1)
	road.queue_free()
	await process_frame

	# 2. Mapa 02 — Pedravale: Garrick, escombros, agricultura, fogueira, Forja e Paliçada.
	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	var ped: Node = ped_packed.instantiate()
	root.add_child(ped)
	await process_frame
	await physics_frame

	ped.set("climax_save_path_override", TEST_SAVE_PATH)
	var alden_m2: CharacterBody3D = ped.call("get_player") as CharacterBody3D
	var grid: Node3D = ped.call("get_grid_system") as Node3D
	var campfire: Area3D = ped.call("get_campfire") as Area3D
	campfire.set("save_path_override", TEST_SAVE_PATH)

	_assert_eq(str(ped.call("get_spawn_used")), "bridge_south", "E2E arrived at bridge_south")
	_assert_eq(str(_gs.get("atmosphere_state")), "dusk_hub", "E2E Pedravale starts in dusk_hub")

	# Fala com Garrick.
	(ped.call("get_garrick_npc") as Area3D).call("interact", alden_m2)
	var guard: int = 0
	while bool(_dlg.call("is_active")) and guard < 20:
		guard += 1
		var ch: Array = _dlg.call("get_available_choices") as Array
		if not ch.is_empty():
			_dlg.call("select_choice", 0)
		else:
			_dlg.call("advance")

	# Coleta os 2 escombros da forja.
	(ped.call("get_salvage_pile", "rubble_forge_west") as Area3D).call("interact", alden_m2)
	(ped.call("get_salvage_pile", "rubble_forge_east") as Area3D).call("interact", alden_m2)

	# Planta e rega Trigo + Raiz de Prata e descansa na fogueira.
	grid.call("toggle_farm_mode")
	grid.call("select_slot", 1)
	grid.call("interact_farm_cell", Vector2i(-4, 4))
	grid.call("interact_farm_cell", Vector2i(-4, 4))
	grid.call("interact_farm_cell", Vector2i(-4, 4))
	grid.call("select_slot", 2)
	grid.call("interact_farm_cell", Vector2i(-3, 4))
	grid.call("interact_farm_cell", Vector2i(-3, 4))
	grid.call("interact_farm_cell", Vector2i(-3, 4))
	campfire.call("interact", alden_m2)
	_assert_eq(int(grid.call("get_crop_visual_stage", Vector2i(-4, 4))), 1, "E2E wheat sprouted after campfire rest")
	_assert_eq(int(grid.call("get_crop_visual_stage", Vector2i(-3, 4))), 1, "E2E silver herb sprouted after campfire rest")

	# Entra em Construção e ergue Forja de Rurik e Paliçada Defensiva.
	grid.call("toggle_build_mode")
	_assert_eq(str(grid.call("place_building", "forja_rurik", Vector2i(5, -3))), "built", "E2E built forja_rurik")
	_assert_eq(str(grid.call("place_building", "palicada_madeira", Vector2i(3, -8))), "built", "E2E built palicada_madeira")
	await physics_frame

	# 3. Investida noturna automática -> chuva + 2 batedores orcs -> repelir.
	_assert_eq(str(grid.call("get_mode_name")), "none", "E2E exited build mode when raid began")
	_assert_eq(str(_gs.get("atmosphere_state")), "night_raid", "E2E atmosphere is night_raid")
	var rain: GPUParticles3D = ped.get_node("PixelViewport/SubViewport/RainParticles") as GPUParticles3D
	_assert_true(rain.emitting, "E2E rain emitting during night_raid")

	var raiders: Array = ped.call("get_raid_orcs") as Array
	_assert_eq(raiders.size(), 2, "E2E spawned 2 night raid orcs")
	for r_var: Variant in raiders:
		(r_var as CharacterBody3D).call("take_damage", 999, Vector3.ZERO, alden_m2)
	await physics_frame

	_assert_eq(bool(ped.call("is_night_raid_active")), false, "E2E night raid repelled")
	_assert_true(bool(_gs.call("is_encounter_defeated", "pedravale_night_raid")), "E2E raid persisted as defeated")
	_assert_eq(str(_gs.call("get_objective_status", "defender_pedravale")), "completed", "E2E defender_pedravale completed")
	_assert_eq(str(_gs.get("atmosphere_state")), "campfire_climax", "E2E shifted to campfire_climax")

	# 4. Chegada de Corwin caminhando do portão sul até a fogueira + corwin_chegada.json.
	var corwin: Area3D = ped.call("get_corwin_npc") as Area3D
	_assert_true(corwin != null, "E2E Corwin spawned after raid + forge")
	_assert_true(bool(corwin.call("is_walking")), "E2E Corwin begins walking from south gate")
	var start_z: float = corwin.position.z
	for _i: int in range(30):
		await physics_frame
	_assert_true(corwin.position.z < start_z - 0.5, "E2E Corwin walks toward campfire")
	corwin.call("snap_to_target")
	_assert_true(bool(corwin.call("has_arrived")), "E2E Corwin arrived at campfire")

	var finished_flag: Array[bool] = [false]
	var on_finish: Callable = func() -> void:
		finished_flag[0] = true
	ped.connect("vertical_slice_finished", on_finish)

	corwin.call("interact", alden_m2)
	_assert_true(bool(_dlg.call("is_active")), "E2E Corwin opened corwin_chegada")
	var saw_pragmatic: bool = false
	var c_guard: int = 0
	while bool(_dlg.call("is_active")) and c_guard < 20:
		c_guard += 1
		if str(_dlg.call("get_current_node_id")) == "tone_pragmatic":
			saw_pragmatic = true
		var c_choices: Array = _dlg.call("get_available_choices") as Array
		if not c_choices.is_empty():
			_dlg.call("select_choice", 0)
		else:
			_dlg.call("advance")

	_assert_true(saw_pragmatic, "E2E Corwin reacted to pragmatic alden_tone")
	_assert_eq(str(_gs.call("get_objective_status", "reerguer_pedravale")), "completed", "E2E reerguer_pedravale completed")
	_assert_eq(str(_gs.call("get_objective_status", "falar_com_corwin")), "completed", "E2E falar_com_corwin completed")
	_assert_eq(str(_gs.call("get_objective_status", "buscar_elfos_mata_batedores")), "active", "E2E next act objective unlocked")
	_assert_eq(bool(_gs.call("get_flag", "vertical_slice_completed", false)), true, "E2E vertical_slice_completed flag set")
	_assert_true(finished_flag[0], "E2E vertical_slice_finished signal emitted")
	_assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "E2E climax auto-save written")

	ped.disconnect("vertical_slice_finished", on_finish)
	ped.queue_free()
	await process_frame

	# 5. Reload completo do save de clímax em nova instância de Pedravale.
	_gs.call("reset")
	_assert_eq(int(_gs.call("load_game", TEST_SAVE_PATH)), OK, "E2E climax save loaded")
	var ped_final: Node = ped_packed.instantiate()
	root.add_child(ped_final)
	await process_frame
	await physics_frame

	var grid_f: Node3D = ped_final.call("get_grid_system") as Node3D
	var corwin_f: Area3D = ped_final.call("get_corwin_npc") as Area3D
	_assert_eq(str(_gs.get("atmosphere_state")), "campfire_climax", "E2E climax atmosphere preserved")
	_assert_true(grid_f.call("get_building_node", "forja_rurik") != null, "E2E forge preserved")
	_assert_true(grid_f.call("get_building_node", "palicada_madeira") != null, "E2E palisade preserved")
	_assert_eq(int(grid_f.call("get_crop_visual_stage", Vector2i(-4, 4))), 1, "E2E wheat crop preserved")
	_assert_eq(int(grid_f.call("get_crop_visual_stage", Vector2i(-3, 4))), 1, "E2E herb crop preserved")
	_assert_true(corwin_f != null and bool(corwin_f.call("has_arrived")), "E2E Corwin restored at campfire")
	_assert_eq(bool(ped_final.call("is_night_raid_active")), false, "E2E raid does not re-trigger after reload")

	ped_final.queue_free()
	await process_frame
	_remove_save_bundle(default_save)
	_remove_save_bundle(TEST_SAVE_PATH)
	_gs.call("reset")
	return true


func test_pixel_viewport_forwards_real_input_events() -> bool:
	_gs.call("reset")
	var road_packed: PackedScene = load("res://scenes/maps/estrada_bosque.tscn") as PackedScene
	var road: Node = road_packed.instantiate()
	root.add_child(road)
	await process_frame
	await physics_frame

	var alden: CharacterBody3D = road.call("get_player") as CharacterBody3D
	var hud: Control = road.get_node("UILayer/HUD") as Control
	var lantern_lbl: Label = hud.get_node("%LanternLabel") as Label
	_assert_eq(bool(_gs.get("lantern_lit")), true, "input test starts with lantern lit")

	# Pressiona L via root.push_input -> deve alcançar Alden dentro do SubViewport.
	var ev_l_off: InputEventKey = InputEventKey.new()
	ev_l_off.physical_keycode = KEY_L
	ev_l_off.pressed = true
	root.push_input(ev_l_off)
	await process_frame
	_assert_eq(bool(_gs.get("lantern_lit")), false, "root push_input(KEY_L) turned lantern off")
	_assert_true(lantern_lbl.text.contains("Apagado"), "HUD lantern label updated to Apagado")

	var ev_l_on: InputEventKey = InputEventKey.new()
	ev_l_on.physical_keycode = KEY_L
	ev_l_on.pressed = true
	root.push_input(ev_l_on)
	await process_frame
	_assert_eq(bool(_gs.get("lantern_lit")), true, "root push_input(KEY_L) turned lantern back on")

	# Clique esquerdo via root.push_input -> PixelDisplay não pode engolir; Alden deve atacar.
	var stam_before: int = int(_gs.get("stamina"))
	var ev_click: InputEventMouseButton = InputEventMouseButton.new()
	ev_click.button_index = MOUSE_BUTTON_LEFT
	ev_click.pressed = true
	ev_click.position = Vector2(640.0, 360.0)
	ev_click.global_position = Vector2(640.0, 360.0)
	root.push_input(ev_click)
	await process_frame
	_assert_true(bool(alden.call("is_attacking")), "root push_input(MOUSE_BUTTON_LEFT) triggers Alden attack")
	_assert_true(int(_gs.get("stamina")) < stam_before, "attack via root click consumed stamina")

	road.queue_free()
	await process_frame

	# Pedravale: teclas F e B devem alcançar GridSystem dentro do SubViewport.
	_gs.call("reset")
	var ped_packed: PackedScene = load("res://scenes/maps/pedravale.tscn") as PackedScene
	var ped: Node = ped_packed.instantiate()
	root.add_child(ped)
	await process_frame
	await physics_frame

	var grid: Node3D = ped.call("get_grid_system") as Node3D
	var ev_f: InputEventKey = InputEventKey.new()
	ev_f.physical_keycode = KEY_F
	ev_f.pressed = true
	root.push_input(ev_f)
	await process_frame
	_assert_eq(str(grid.call("get_mode_name")), "farm", "root push_input(KEY_F) opens farm mode")

	var ev_b: InputEventKey = InputEventKey.new()
	ev_b.physical_keycode = KEY_B
	ev_b.pressed = true
	root.push_input(ev_b)
	await process_frame
	_assert_eq(str(grid.call("get_mode_name")), "build", "root push_input(KEY_B) switches to build mode")

	var ev_b2: InputEventKey = InputEventKey.new()
	ev_b2.physical_keycode = KEY_B
	ev_b2.pressed = true
	root.push_input(ev_b2)
	await process_frame
	_assert_eq(str(grid.call("get_mode_name")), "none", "root push_input(KEY_B) closes build mode")

	ped.queue_free()
	await process_frame
	_gs.call("reset")
	return true



