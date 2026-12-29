class_name MapPortal
extends InteractableProp

## Portal de transição entre mapas segmentados (layer 4: interactables).

signal portal_triggered(target_map_id: String, target_spawn_id: String)
signal portal_blocked(reason: String)

@export var target_map_id: String = "pedravale"
@export var target_spawn_id: String = "bridge_south"
@export var required_objective: String = "escoltar_ate_pedravale"
@export var locked_prompt: String = "Converse com Rurik e Maren na carroça"
@export var unlocked_prompt: String = "Atravessar a Ponte para Pedravale"
@export var auto_save: bool = true
@export var dry_run_transition: bool = false


func is_unlocked() -> bool:
	if required_objective.is_empty():
		return true
	return GameState.get_objective_status(required_objective) != ""


func get_interaction_prompt() -> String:
	if is_unlocked():
		return unlocked_prompt
	return locked_prompt


func interact(_actor: Node) -> void:
	if not is_unlocked():
		portal_blocked.emit(locked_prompt)
		return
	var err: Error = MapTransitionManager.transition_to(
		target_map_id,
		target_spawn_id,
		auto_save,
		dry_run_transition
	)
	if err == OK:
		interact_count += 1
		portal_triggered.emit(target_map_id, target_spawn_id)
	else:
		portal_blocked.emit("Transição falhou (%d)" % err)
