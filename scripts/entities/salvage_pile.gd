class_name SalvagePile
extends InteractableProp

## Pilha coletável de escombros (pedra e sucata de ferro) ligada ao
## PEDRAVALE_SALVAGE_CATALOG em GameState, garantindo economia sem soft-lock.

signal salvage_collected(salvage_id: String, granted_items: Dictionary)

@export var salvage_id: String = "rubble_forge_west"
@export var pile_label: String = "Escombros da Forja (Oeste)"

var _visual_root: Node3D = null


func _ready() -> void:
	super._ready()
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_build_rubble_visual()
	if not GameState.village_state_changed.is_connected(_sync_collected_state):
		GameState.village_state_changed.connect(_sync_collected_state)
	_sync_collected_state()


func _exit_tree() -> void:
	if GameState.village_state_changed.is_connected(_sync_collected_state):
		GameState.village_state_changed.disconnect(_sync_collected_state)


func is_collected() -> bool:
	return GameState.is_salvage_collected(salvage_id)


func get_interaction_prompt() -> String:
	if is_collected():
		return ""
	return "Vasculhar %s" % pile_label


func interact(actor: Node) -> void:
	if is_collected():
		return
	var catalog_entry: Variant = GameState.PEDRAVALE_SALVAGE_CATALOG.get(salvage_id, {})
	var granted: Dictionary = {}
	if catalog_entry is Dictionary:
		var rewards: Dictionary = catalog_entry as Dictionary
		for item_id_var: Variant in rewards.keys():
			var item_id: String = str(item_id_var)
			var amount: int = int(rewards[item_id_var])
			if amount > 0 and InventoryManager.add_item(item_id, amount):
				granted[item_id] = amount

	GameState.mark_salvage_collected(salvage_id)
	_sync_collected_state()
	interact_count += 1
	salvage_collected.emit(salvage_id, granted)
	interacted.emit(actor)


func _sync_collected_state() -> void:
	var collected: bool = is_collected()
	visible = not collected
	monitorable = not collected
	for child: Node in find_children("*", "CollisionShape3D", false, false):
		var col: CollisionShape3D = child as CollisionShape3D
		if col != null:
			col.disabled = collected


func _build_rubble_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var seed_offset: int = 601 if salvage_id.ends_with("west") else 621
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.065, 0.91, seed_offset, 32)
	var dark_stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3E4445"), 0.06, 0.93, seed_offset + 1, 32)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4E3C33"), 0.05, 0.62, seed_offset + 2, 32)
	iron_mat.metallic = 0.68
	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3A2E23"), 0.05, 0.94, seed_offset + 3, 32)

	_add_box(_visual_root, "SlabBase", Vector3(1.15, 0.30, 0.95), Vector3(0.0, 0.15, 0.0), dark_stone_mat, Vector3(0.0, 12.0, 0.0))
	_add_box(_visual_root, "StoneA", Vector3(0.56, 0.42, 0.50), Vector3(-0.24, 0.38, -0.10), stone_mat, Vector3(8.0, 26.0, -6.0))
	_add_box(_visual_root, "StoneB", Vector3(0.46, 0.32, 0.44), Vector3(0.30, 0.34, 0.16), stone_mat, Vector3(-5.0, -18.0, 7.0))
	_add_box(_visual_root, "CharredBeam", Vector3(1.05, 0.14, 0.16), Vector3(0.05, 0.46, 0.24), wood_mat, Vector3(6.0, -32.0, 14.0))
	_add_box(_visual_root, "IronRod1", Vector3(0.72, 0.06, 0.08), Vector3(-0.14, 0.54, 0.04), iron_mat, Vector3(-12.0, 38.0, 10.0))
	_add_box(_visual_root, "IronRod2", Vector3(0.52, 0.07, 0.12), Vector3(0.28, 0.50, -0.12), iron_mat, Vector3(10.0, -24.0, -8.0))


func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi
