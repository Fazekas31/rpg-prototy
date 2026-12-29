class_name InteractableProp
extends Area3D

## Objeto interativo reutilizável (layer 4: interactables) para NPCs, escombros, fogueira e marcos.

signal interacted(actor: Node)

@export var prompt_text: String = "Examinar Marco de Pedra"

var interact_count: int = 0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	monitorable = true
	if find_children("*", "CollisionShape3D", false, false).is_empty():
		var col: CollisionShape3D = CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var shape: SphereShape3D = SphereShape3D.new()
		shape.radius = 0.75
		col.shape = shape
		col.position = Vector3(0.0, 0.7, 0.0)
		add_child(col)


func get_interaction_prompt() -> String:
	return prompt_text


func interact(actor: Node) -> void:
	interact_count += 1
	interacted.emit(actor)
