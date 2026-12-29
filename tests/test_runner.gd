# res://tests/test_runner.gd
# Run with: godot --headless --path . --script res://tests/test_runner.gd
# Failure probe: godot --headless --path . --script res://tests/test_runner.gd -- --force-fail
extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_required_directories",
		"test_carroca_intro_json",
		"test_visual_references_exist",
		"test_input_map_actions",
		"test_nearest_texture_filter",
	]

	for test_name: String in tests:
		call(test_name)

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


func test_required_directories() -> void:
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


func test_carroca_intro_json() -> void:
	var path: String = "res://data/dialogue/carroca_intro.json"
	_assert_true(FileAccess.file_exists(path), "carroca_intro.json exists")
	if not FileAccess.file_exists(path):
		return

	var raw: String = FileAccess.get_file_as_string(path)
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw)
	_assert_eq(err, OK, "carroca_intro.json parses cleanly")
	if err != OK:
		return

	var data: Variant = parser.data
	_assert_true(data is Dictionary, "carroca_intro.json root is Dictionary")
	if not (data is Dictionary):
		return

	var dict: Dictionary = data as Dictionary
	_assert_eq(str(dict.get("id", "")), "carroca_intro", "dialogue id matches carroca_intro")
	var nodes_variant: Variant = dict.get("nodes", {})
	_assert_true(nodes_variant is Dictionary, "nodes is Dictionary")
	if nodes_variant is Dictionary:
		var nodes: Dictionary = nodes_variant as Dictionary
		_assert_true(nodes.has("start"), "nodes has start")
		_assert_true(nodes.has("maren_speaks"), "nodes has maren_speaks")


func test_visual_references_exist() -> void:
	_assert_true(
		FileAccess.file_exists("res://docs/references/ref_01_estrada_ruinas.jpg"),
		"ref_01_estrada_ruinas.jpg exists"
	)
	_assert_true(
		FileAccess.file_exists("res://docs/references/ref_02_vila_pedravale.jpg"),
		"ref_02_vila_pedravale.jpg exists"
	)


func test_input_map_actions() -> void:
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


func test_nearest_texture_filter() -> void:
	var filter_setting: int = int(
		ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)
	)
	_assert_eq(filter_setting, 0, "default canvas texture filter is Nearest (0)")
