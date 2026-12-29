extends Node

## Pátio de treino jogável para validar Alden, câmera com pixel snapping, combate,
## esquiva, lampião, interação e HUD antes de montar o Mapa 01 (Ticket #5).

const ALDEN_SCENE: PackedScene = preload("res://scenes/entities/alden.tscn")
const ATMOSPHERE_ORDER: Array[String] = [
	"rainy_dusk",
	"dusk_hub",
	"night_raid",
	"campfire_climax",
]

var _atmo_index: int = 0
var _using_chunky: bool = false
var _alden: AldenController = null

@onready var pixel_viewport: PixelViewport = $PixelViewport
@onready var combat_feedback: CombatFeedback = $CombatFeedback
@onready var hud: GameHUD = $UILayer/HUD


func _ready() -> void:
	var yard: Node3D = _build_training_yard()
	pixel_viewport.mount_world(yard)

	_alden = ALDEN_SCENE.instantiate() as AldenController
	_alden.name = "Alden"
	_alden.position = Vector3(-0.6, 0.0, 1.2)
	_alden.pixel_viewport = pixel_viewport
	_alden.combat_feedback = combat_feedback
	yard.add_child(_alden)

	combat_feedback.camera_rig = pixel_viewport.get_camera_rig()
	pixel_viewport.get_camera_rig().set_follow_target(_alden, true)
	hud.bind_player(_alden)

	if GameState.objectives.is_empty():
		GameState.unlock_objective("escoltar_ate_pedravale")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_F1:
		_using_chunky = not _using_chunky
		pixel_viewport.set_resolution_preset("480x270" if _using_chunky else "640x360")
	elif key_event.physical_keycode == KEY_F2:
		_atmo_index = (_atmo_index + 1) % ATMOSPHERE_ORDER.size()
		pixel_viewport.apply_atmosphere(ATMOSPHERE_ORDER[_atmo_index])


func get_player() -> AldenController:
	return _alden


func _build_training_yard() -> Node3D:
	var root_node: Node3D = Node3D.new()
	root_node.name = "TrainingYard"

	var mud_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#3B352D"), 0.055, 0.94, 11, 64, Vector3(6.0, 6.0, 1.0)
	)
	var moss_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#3A4331"), 0.06, 0.96, 22, 64, Vector3(3.0, 6.0, 1.0)
	)
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.07, 0.90, 33)
	var dark_stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3E4445"), 0.06, 0.92, 44)
	var bark_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3B3027"), 0.05, 0.95, 55)
	var pine_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2E3B2B"), 0.055, 0.96, 66)
	var puddle_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.15, 0.18, 0.20, 0.90))
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF7A28"), Color("#E86A1C"), 2.8)

	# Chão físico (layer 1: world) para move_and_slide.
	var ground_body: StaticBody3D = StaticBody3D.new()
	ground_body.name = "GroundBody"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_col: CollisionShape3D = CollisionShape3D.new()
	var ground_shape: BoxShape3D = BoxShape3D.new()
	ground_shape.size = Vector3(24.0, 1.0, 24.0)
	ground_col.shape = ground_shape
	ground_col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(ground_col)
	root_node.add_child(ground_body)

	_add_box(root_node, "MudGround", Vector3(24.0, 0.2, 24.0), Vector3(0.0, -0.1, 0.0), mud_mat)
	_add_box(root_node, "MossLeft", Vector3(6.0, 0.08, 20.0), Vector3(-7.6, 0.01, 0.0), moss_mat)
	_add_box(root_node, "MossRight", Vector3(5.0, 0.08, 20.0), Vector3(7.6, 0.01, -0.5), moss_mat)
	_add_box(root_node, "WetPuddle", Vector3(2.8, 0.02, 2.0), Vector3(-0.2, 0.012, 1.6), puddle_mat)

	var cobbles: Array[Vector3] = [
		Vector3(-1.2, 0.02, 2.3), Vector3(0.0, 0.02, 2.2), Vector3(1.1, 0.02, 2.0),
		Vector3(-0.8, 0.02, 1.1), Vector3(0.3, 0.02, 0.9), Vector3(1.4, 0.02, 0.6),
		Vector3(-0.2, 0.02, -0.2), Vector3(0.9, 0.02, -0.5),
	]
	for idx: int in range(cobbles.size()):
		_add_box(
			root_node,
			"Cobble_%d" % idx,
			Vector3(0.86, 0.04, 0.72),
			cobbles[idx],
			stone_mat if idx % 2 == 0 else dark_stone_mat
		)

	# Muro baixo de pedra com colisão física real (layer 1: world).
	var wall_body: StaticBody3D = StaticBody3D.new()
	wall_body.name = "NorthRuinWall"
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	wall_body.position = Vector3(1.4, 0.0, -3.8)
	var wall_col: CollisionShape3D = CollisionShape3D.new()
	var wall_shape: BoxShape3D = BoxShape3D.new()
	wall_shape.size = Vector3(5.0, 3.0, 0.9)
	wall_col.shape = wall_shape
	wall_col.position = Vector3(0.0, 1.5, 0.0)
	wall_body.add_child(wall_col)
	root_node.add_child(wall_body)
	_add_box(wall_body, "PillarL", Vector3(0.85, 3.0, 0.85), Vector3(-2.0, 1.5, 0.0), stone_mat)
	_add_box(wall_body, "PillarR", Vector3(0.85, 3.0, 0.85), Vector3(2.0, 1.5, 0.0), stone_mat)
	_add_box(wall_body, "Lintel", Vector3(5.0, 0.7, 1.0), Vector3(0.0, 3.15, 0.0), dark_stone_mat)
	_add_box(wall_body, "WallBack", Vector3(3.3, 2.5, 0.4), Vector3(0.0, 1.25, -0.25), dark_stone_mat)

	# Braseiro quente.
	_add_cylinder(root_node, "BrazierStand", 0.26, 0.18, 0.72, Vector3(-0.6, 0.36, -2.1), dark_stone_mat)
	_add_box(root_node, "BrazierCoals", Vector3(0.32, 0.14, 0.32), Vector3(-0.6, 0.76, -2.1), ember_mat)
	var brazier_light: OmniLight3D = OmniLight3D.new()
	brazier_light.name = "BrazierLight"
	brazier_light.position = Vector3(-0.6, 1.05, -2.1)
	brazier_light.light_color = Color("#E86A1C")
	brazier_light.light_energy = 2.8
	brazier_light.omni_range = 6.5
	brazier_light.omni_attenuation = 1.7
	root_node.add_child(brazier_light)

	# Árvores escuras em escala realista.
	var tree_spots: Array[Vector3] = [
		Vector3(-4.6, 0.0, -3.0),
		Vector3(-5.4, 0.0, 1.9),
		Vector3(5.4, 0.0, -2.4),
		Vector3(7.0, 0.0, 3.2),
	]
	for i: int in range(tree_spots.size()):
		var pos: Vector3 = tree_spots[i]
		_add_cylinder(root_node, "TreeTrunk_%d" % i, 0.22, 0.30, 3.2, pos + Vector3(0.0, 1.6, 0.0), bark_mat)
		_add_cylinder(root_node, "TreeCanopyLow_%d" % i, 0.08, 1.55, 2.8, pos + Vector3(0.0, 3.1, 0.0), pine_mat)
		_add_cylinder(root_node, "TreeCanopyTop_%d" % i, 0.08, 1.05, 2.2, pos + Vector3(0.0, 4.7, 0.0), pine_mat)

	# Boneco de combate (layer 5: hurtboxes) e marco interativo (layer 4: interactables).
	var dummy: CombatDummy = CombatDummy.new()
	dummy.name = "TrainingDummy"
	dummy.position = Vector3(1.6, 0.0, 0.4)
	root_node.add_child(dummy)

	var marker: InteractableProp = InteractableProp.new()
	marker.name = "StoneMarker"
	marker.position = Vector3(-2.3, 0.0, -0.2)
	marker.prompt_text = "Examinar Marco de Pedravale"
	root_node.add_child(marker)
	_add_box(marker, "StoneMesh", Vector3(0.55, 1.15, 0.42), Vector3(0.0, 0.575, 0.0), stone_mat)

	return root_node


func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_cylinder(
	parent: Node3D,
	node_name: String,
	top_radius: float,
	bottom_radius: float,
	height: float,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 10
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
