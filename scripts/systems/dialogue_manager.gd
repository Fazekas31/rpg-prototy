extends Node

## Autoload interpretador de diálogos ramificados via JSON, desacoplado da UI.
## Suporta nós `next`, `choices`, roteadores `branch_by_flag`, filtros declarativos
## `if_flag` (sem eval), proteção contra recompensa duplicada e validação de grafo.

signal dialogue_started(dialogue_id: String)
signal line_presented(speaker: String, text: String, choices: Array[Dictionary], can_continue: bool, is_end: bool)
signal dialogue_event_triggered(event_data: Dictionary)
signal dialogue_ended(dialogue_id: String)

const DIALOGUE_DIR: String = "res://data/dialogue"
const MAX_ROUTER_HOPS: int = 16

var _active: bool = false
var _current_dialogue_id: String = ""
var _default_speaker: String = ""
var _current_graph: Dictionary = {}
var _current_node_id: String = ""
var _current_node: Dictionary = {}
var _current_choices: Array[Dictionary] = []
var _current_is_end: bool = false


func is_active() -> bool:
	return _active


func get_current_dialogue_id() -> String:
	return _current_dialogue_id


func get_current_node_id() -> String:
	return _current_node_id


func get_available_choices() -> Array[Dictionary]:
	return _current_choices.duplicate(true)


func load_dialogue_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Dialogue file not found: %s" % path)
		return {}
	var raw: String = FileAccess.get_file_as_string(path)
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw)
	if err != OK:
		push_error("Dialogue JSON parse error in %s (line %d): %s" % [
			path,
			parser.get_error_line(),
			parser.get_error_message(),
		])
		return {}
	var data: Variant = parser.data
	if data is Dictionary:
		return data as Dictionary
	return {}


func validate_graph(graph: Dictionary, known_items: Dictionary = {}) -> Array[String]:
	var problems: Array[String] = []
	var nodes_var: Variant = graph.get("nodes", {})
	if not (nodes_var is Dictionary):
		problems.append("nodes field must be a Dictionary")
		return problems

	var nodes: Dictionary = nodes_var as Dictionary
	var start_id: String = str(graph.get("start_node", "start"))
	if not nodes.has(start_id):
		problems.append("start node '%s' does not exist" % start_id)
		return problems

	for node_id_var: Variant in nodes.keys():
		var node_id: String = str(node_id_var)
		var node_var: Variant = nodes[node_id_var]
		if not (node_var is Dictionary):
			problems.append("%s: node must be a Dictionary" % node_id)
			continue
		var node: Dictionary = node_var as Dictionary

		var has_choices: bool = node.has("choices")
		var has_next: bool = node.has("next") and not str(node.get("next", "")).is_empty()
		var has_branch: bool = node.has("branch_by_flag")
		var has_end: bool = bool(node.get("end", false))

		var exit_count: int = 0
		if has_choices:
			exit_count += 1
		if has_next:
			exit_count += 1
		if has_branch:
			exit_count += 1
		if has_end:
			exit_count += 1
		if exit_count != 1:
			problems.append("%s: needs exactly one of choices/next/branch_by_flag/end (found %d)" % [node_id, exit_count])

		if has_next:
			var next_id: String = str(node.get("next", ""))
			if not nodes.has(next_id):
				problems.append("%s: next target '%s' does not exist" % [node_id, next_id])

		if has_choices:
			var choices_var: Variant = node.get("choices", [])
			if not (choices_var is Array) or (choices_var as Array).is_empty():
				problems.append("%s: choices must be a non-empty Array" % node_id)
			else:
				var choices: Array = choices_var as Array
				for idx: int in range(choices.size()):
					var c_var: Variant = choices[idx]
					if not (c_var is Dictionary):
						problems.append("%s choice %d: must be a Dictionary" % [node_id, idx])
						continue
					var choice: Dictionary = c_var as Dictionary
					var target: String = str(choice.get("next", ""))
					if not nodes.has(target):
						problems.append("%s choice %d: target '%s' does not exist" % [node_id, idx, target])
					_validate_events("%s choice %d" % [node_id, idx], choice.get("events", []), known_items, problems)

		if has_branch:
			var branch_var: Variant = node.get("branch_by_flag", {})
			if not (branch_var is Dictionary):
				problems.append("%s: branch_by_flag must be a Dictionary" % node_id)
			else:
				var branch: Dictionary = branch_var as Dictionary
				if str(branch.get("flag", "")).is_empty():
					problems.append("%s: branch_by_flag missing flag name" % node_id)
				var cases_var: Variant = branch.get("cases", {})
				if cases_var is Dictionary:
					var cases: Dictionary = cases_var as Dictionary
					for case_key: Variant in cases.keys():
						var case_target: String = str(cases[case_key])
						if not nodes.has(case_target):
							problems.append("%s: branch case '%s' target '%s' does not exist" % [node_id, str(case_key), case_target])
				var default_target: String = str(branch.get("default", ""))
				if default_target.is_empty() or not nodes.has(default_target):
					problems.append("%s: branch default target '%s' does not exist" % [node_id, default_target])

		_validate_events(node_id, node.get("events", []), known_items, problems)

	# Checagem de alcançabilidade a partir de start_node.
	var seen: Dictionary = {}
	var stack: Array[String] = [start_id]
	while not stack.is_empty():
		var cur_id: String = stack.pop_back()
		if seen.has(cur_id) or not nodes.has(cur_id):
			continue
		seen[cur_id] = true
		var cur_node: Dictionary = nodes[cur_id] as Dictionary
		if cur_node.has("next"):
			stack.append(str(cur_node.get("next", "")))
		if cur_node.has("choices") and cur_node["choices"] is Array:
			for c_var: Variant in cur_node["choices"] as Array:
				if c_var is Dictionary:
					stack.append(str((c_var as Dictionary).get("next", "")))
		if cur_node.has("branch_by_flag") and cur_node["branch_by_flag"] is Dictionary:
			var branch: Dictionary = cur_node["branch_by_flag"] as Dictionary
			if branch.has("cases") and branch["cases"] is Dictionary:
				var cases: Dictionary = branch["cases"] as Dictionary
				for ckey: Variant in cases.keys():
					stack.append(str(cases[ckey]))
			if branch.has("default"):
				stack.append(str(branch.get("default", "")))

	for node_id_var: Variant in nodes.keys():
		var node_id: String = str(node_id_var)
		if not seen.has(node_id):
			problems.append("%s: unreachable from '%s'" % [node_id, start_id])

	return problems


func validate_all_dialogues(dir_path: String = DIALOGUE_DIR) -> Dictionary:
	var report: Dictionary = {}
	if not DirAccess.dir_exists_absolute(dir_path):
		report[dir_path] = ["dialogue directory does not exist"]
		return report

	var files: PackedStringArray = DirAccess.get_files_at(dir_path)
	for file_name: String in files:
		if file_name.get_extension() != "json":
			continue
		var full_path: String = dir_path.path_join(file_name)
		var graph: Dictionary = load_dialogue_file(full_path)
		if graph.is_empty():
			report[file_name] = ["failed to parse JSON"]
		else:
			report[file_name] = validate_graph(graph, InventoryManager.items_db)
	return report


func start_dialogue(dialogue_id_or_path: String) -> bool:
	var path: String = dialogue_id_or_path
	if not dialogue_id_or_path.begins_with("res://"):
		path = DIALOGUE_DIR.path_join(dialogue_id_or_path + ".json")

	var graph: Dictionary = load_dialogue_file(path)
	if graph.is_empty():
		return false

	_current_graph = graph
	_current_dialogue_id = str(graph.get("id", dialogue_id_or_path.get_file().get_basename()))
	_default_speaker = str(graph.get("speaker", ""))
	_active = true
	_current_is_end = false
	_current_choices.clear()

	dialogue_started.emit(_current_dialogue_id)
	var start_id: String = str(graph.get("start_node", "start"))
	return _enter_node(start_id, 0)


func select_choice(choice_index: int) -> bool:
	if not _active:
		return false
	if choice_index < 0 or choice_index >= _current_choices.size():
		return false

	var choice: Dictionary = _current_choices[choice_index]
	var flag_patch_var: Variant = choice.get("set_flag", {})
	if flag_patch_var is Dictionary:
		_apply_flag_patch(flag_patch_var as Dictionary)

	var choice_events_var: Variant = choice.get("events", [])
	if choice_events_var is Array:
		_dispatch_events(choice_events_var as Array, GameState.is_dialogue_completed(_current_dialogue_id))

	var target_id: String = str(choice.get("next", ""))
	if target_id.is_empty():
		_finish_dialogue()
		return true
	return _enter_node(target_id, 0)


func advance() -> bool:
	if not _active:
		return false
	if not _current_choices.is_empty():
		return false
	if _current_is_end:
		_finish_dialogue()
		return true
	var next_id: String = str(_current_node.get("next", ""))
	if next_id.is_empty():
		_finish_dialogue()
		return true
	return _enter_node(next_id, 0)


func cancel_dialogue() -> void:
	if not _active:
		return
	var ended_id: String = _current_dialogue_id
	_active = false
	_current_dialogue_id = ""
	_current_graph = {}
	_current_node_id = ""
	_current_node = {}
	_current_choices.clear()
	_current_is_end = false
	dialogue_ended.emit(ended_id)


func _enter_node(node_id: String, hop_count: int) -> bool:
	if hop_count > MAX_ROUTER_HOPS:
		push_error("Dialogue '%s' exceeded branch router hop limit at '%s'" % [_current_dialogue_id, node_id])
		cancel_dialogue()
		return false

	var nodes_var: Variant = _current_graph.get("nodes", {})
	if not (nodes_var is Dictionary):
		cancel_dialogue()
		return false
	var nodes: Dictionary = nodes_var as Dictionary
	if not nodes.has(node_id):
		push_error("Dialogue '%s' missing node '%s'" % [_current_dialogue_id, node_id])
		cancel_dialogue()
		return false

	var node: Dictionary = nodes[node_id] as Dictionary
	_current_node_id = node_id
	_current_node = node

	var already_completed: bool = GameState.is_dialogue_completed(_current_dialogue_id)
	var events_var: Variant = node.get("events", [])
	if events_var is Array:
		_dispatch_events(events_var as Array, already_completed)

	if node.has("branch_by_flag") and node["branch_by_flag"] is Dictionary:
		var branch: Dictionary = node["branch_by_flag"] as Dictionary
		var flag_name: String = str(branch.get("flag", ""))
		var flag_val: String = str(GameState.get_flag(flag_name, ""))
		var cases_var: Variant = branch.get("cases", {})
		var target_id: String = str(branch.get("default", ""))
		if cases_var is Dictionary:
			var cases: Dictionary = cases_var as Dictionary
			if cases.has(flag_val):
				target_id = str(cases[flag_val])
		return _enter_node(target_id, hop_count + 1)

	var speaker: String = str(node.get("speaker", _default_speaker))
	var text: String = str(node.get("text", ""))
	_current_is_end = bool(node.get("end", false))
	_current_choices.clear()

	if node.has("choices") and node["choices"] is Array:
		for c_var: Variant in node["choices"] as Array:
			if not (c_var is Dictionary):
				continue
			var choice: Dictionary = c_var as Dictionary
			if _matches_flag_condition(choice.get("if_flag", {})):
				_current_choices.append(choice.duplicate(true))

	if _current_is_end:
		GameState.mark_dialogue_completed(_current_dialogue_id)
		if text.is_empty():
			_finish_dialogue()
			return true

	var can_continue: bool = _current_choices.is_empty() and (
		_current_is_end or not str(node.get("next", "")).is_empty()
	)
	line_presented.emit(speaker, text, _current_choices.duplicate(true), can_continue, _current_is_end)
	return true


func _finish_dialogue() -> void:
	var ended_id: String = _current_dialogue_id
	GameState.mark_dialogue_completed(ended_id)
	_active = false
	_current_dialogue_id = ""
	_current_graph = {}
	_current_node_id = ""
	_current_node = {}
	_current_choices.clear()
	_current_is_end = false
	dialogue_ended.emit(ended_id)


func _matches_flag_condition(condition_var: Variant) -> bool:
	if not (condition_var is Dictionary):
		return true
	var condition: Dictionary = condition_var as Dictionary
	if condition.is_empty():
		return true
	for key: Variant in condition.keys():
		var flag_name: String = str(key)
		if GameState.get_flag(flag_name, null) != condition[key]:
			return false
	return true


func _apply_flag_patch(flag_patch: Dictionary) -> void:
	for key: Variant in flag_patch.keys():
		GameState.set_flag(str(key), flag_patch[key])


func _dispatch_events(events: Array, already_completed: bool) -> void:
	for ev_var: Variant in events:
		if not (ev_var is Dictionary):
			continue
		var ev: Dictionary = ev_var as Dictionary
		var repeatable: bool = bool(ev.get("repeatable", false))
		if already_completed and not repeatable:
			continue

		if ev.has("give_item"):
			var item_id: String = str(ev.get("give_item", ""))
			var amount: int = maxi(1, int(ev.get("amount", 1)))
			InventoryManager.add_item(item_id, amount)
		if ev.has("unlock_objective"):
			var obj_id: String = str(ev.get("unlock_objective", ""))
			var target: int = maxi(1, int(ev.get("target", 1)))
			GameState.unlock_objective(obj_id, target)
		if ev.has("complete_objective"):
			GameState.complete_objective(str(ev.get("complete_objective", "")))
		if ev.has("modify_morale"):
			GameState.modify_morale(int(ev.get("modify_morale", 0)))
		if ev.has("set_flag") and ev["set_flag"] is Dictionary:
			_apply_flag_patch(ev["set_flag"] as Dictionary)
		if ev.has("set_atmosphere"):
			GameState.set_atmosphere(str(ev.get("set_atmosphere", "")))

		dialogue_event_triggered.emit(ev.duplicate(true))


func _validate_events(where: String, events_var: Variant, known_items: Dictionary, problems: Array[String]) -> void:
	if not (events_var is Array):
		problems.append("%s: events must be an Array" % where)
		return
	for ev_var: Variant in events_var as Array:
		if not (ev_var is Dictionary):
			problems.append("%s: event must be a Dictionary" % where)
			continue
		var ev: Dictionary = ev_var as Dictionary
		if ev.has("give_item"):
			var item_id: String = str(ev.get("give_item", ""))
			if not known_items.is_empty() and not known_items.has(item_id):
				problems.append("%s: unknown item '%s' in give_item" % [where, item_id])
			var amount: int = int(ev.get("amount", 1))
			if amount <= 0:
				problems.append("%s: give_item '%s' amount must be > 0" % [where, item_id])
