class_name NpcInteractable
extends InteractableProp

## NPC interativo reutilizável (layer 4: interactables) que inicia um diálogo JSON
## via DialogueManager, podendo exigir que um encontro de combate tenha sido vencido antes.

signal blocked_interaction(actor: Node)

@export var npc_name: String = "Rurik e Maren"
@export var dialogue_id: String = "carroca_intro"
@export var required_defeated_encounter: String = ""
@export var blocked_prompt: String = "Derrote os batedores orcs antes de falar"
@export var talk_prompt: String = "Falar com Rurik e Maren"


func is_blocked() -> bool:
	if required_defeated_encounter.is_empty():
		return false
	return not GameState.is_encounter_defeated(required_defeated_encounter)


func get_interaction_prompt() -> String:
	if is_blocked():
		return blocked_prompt
	return talk_prompt


func interact(actor: Node) -> void:
	if is_blocked():
		blocked_interaction.emit(actor)
		return
	if not dialogue_id.is_empty():
		DialogueManager.start_dialogue(dialogue_id)
	interact_count += 1
	interacted.emit(actor)
