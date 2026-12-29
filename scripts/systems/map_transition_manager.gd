extends Node

## Autoload gerenciador de transição entre mapas segmentados.
## Preserva inventário, flags e estado construído em GameState/InventoryManager
## e realiza auto-save opcional antes da troca de cena.

signal transition_started(from_map: String, to_map: String, spawn_id: String)
signal transition_completed(map_id: String, spawn_id: String)
signal transition_failed(map_id: String, reason: String)

const DEFAULT_MAP_REGISTRY: Dictionary = {
	"estrada_bosque": "res://scenes/maps/estrada_bosque.tscn",
	"pedravale": "res://scenes/maps/pedravale.tscn",
}

var _map_registry: Dictionary = {}
var _is_transitioning: bool = false


func _ready() -> void:
	_map_registry = DEFAULT_MAP_REGISTRY.duplicate(true)


func register_map(map_id: String, scene_path: String) -> void:
	if map_id.is_empty() or scene_path.is_empty():
		return
	_map_registry[map_id] = scene_path


func has_map(map_id: String) -> bool:
	return _map_registry.has(map_id)


func get_map_scene_path(map_id: String) -> String:
	return str(_map_registry.get(map_id, ""))


func is_transitioning() -> bool:
	return _is_transitioning


func consume_pending_spawn() -> String:
	var spawn: String = GameState.pending_spawn_id
	GameState.pending_spawn_id = ""
	return spawn


func transition_to(
	map_id: String,
	spawn_id: String = "default",
	auto_save: bool = true,
	dry_run: bool = false
) -> Error:
	if not has_map(map_id):
		var unknown_reason: String = "Unknown map id: %s" % map_id
		transition_failed.emit(map_id, unknown_reason)
		return ERR_INVALID_PARAMETER

	var scene_path: String = get_map_scene_path(map_id)
	var from_map: String = GameState.current_map_id

	if not dry_run and not ResourceLoader.exists(scene_path):
		var missing_reason: String = "Map scene does not exist: %s" % scene_path
		transition_failed.emit(map_id, missing_reason)
		return ERR_FILE_NOT_FOUND

	_is_transitioning = true
	transition_started.emit(from_map, map_id, spawn_id)

	GameState.current_map_id = map_id
	GameState.current_spawn_id = spawn_id
	GameState.pending_spawn_id = spawn_id

	if auto_save:
		var save_err: Error = GameState.save_game()
		if save_err != OK:
			_is_transitioning = false
			transition_failed.emit(map_id, "Auto-save failed: %s" % GameState.get_last_save_error())
			return save_err

	if dry_run:
		_is_transitioning = false
		transition_completed.emit(map_id, spawn_id)
		return OK

	var tree: SceneTree = get_tree()
	tree.scene_changed.connect(_on_scene_changed.bind(map_id, spawn_id), CONNECT_ONE_SHOT)
	var change_err: Error = tree.change_scene_to_file(scene_path)
	if change_err != OK:
		_is_transitioning = false
		transition_failed.emit(map_id, "change_scene_to_file failed (%d)" % change_err)
		return change_err
	return OK


func _on_scene_changed(map_id: String, spawn_id: String) -> void:
	_is_transitioning = false
	transition_completed.emit(map_id, spawn_id)
