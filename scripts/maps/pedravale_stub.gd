extends Node

## Stub de chegada em Pedravale (Ticket #5).
## Permite testar a transição real pela ponte antes de o Ticket #6 construir
## a vila completa com Garrick, escombros e GridSystem 1x1m.

const ALDEN_SCENE: PackedScene = preload("res://scenes/entities/alden.tscn")

var _alden: AldenController = null
var _spawn_used: String = ""

@onready var pixel_viewport: PixelViewport = $PixelViewport
@onready var combat_feedback: CombatFeedback = $CombatFeedback
@onready var hud: GameHUD = $UILayer/HUD
@onready var dialogue_ui: DialogueUI = $UILayer/DialogueUI


func _ready() -> void:
	GameState.current_map_id = "pedravale"
	GameState.set_atmosphere("dusk_hub")
	_spawn_used = MapTransitionManager.consume_pending_spawn()

	var world: Node3D = Node3D.new()
	world.name = "PedravaleArrivalStub"
	var mud_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#3B352D"), 0.05, 0.94, 41, 64, Vector3(6.0, 6.0, 1.0)
	)
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.06, 0.90, 42)
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF7A28"), Color("#E86A1C"), 2.8)

	var ground_body: StaticBody3D = StaticBody3D.new()
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(22.0, 1.0, 22.0)
	col.shape = shape
	col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(col)
	world.add_child(ground_body)

	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var fm: BoxMesh = BoxMesh.new()
	fm.size = Vector3(22.0, 0.2, 22.0)
	floor_mesh.mesh = fm
	floor_mesh.position = Vector3(0.0, -0.1, 0.0)
	floor_mesh.material_override = mud_mat
	world.add_child(floor_mesh)

	var gate_stone: MeshInstance3D = MeshInstance3D.new()
	var gm: BoxMesh = BoxMesh.new()
	gm.size = Vector3(3.6, 0.14, 3.6)
	gate_stone.mesh = gm
	gate_stone.position = Vector3(0.0, 0.04, 3.2)
	gate_stone.material_override = stone_mat
	world.add_child(gate_stone)

	var brazier: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.35, 0.35, 0.35)
	brazier.mesh = bm
	brazier.position = Vector3(-1.4, 0.55, 1.8)
	brazier.material_override = ember_mat
	world.add_child(brazier)

	var light: OmniLight3D = OmniLight3D.new()
	light.position = Vector3(-1.4, 1.1, 1.8)
	light.light_color = Color("#FF9A3C")
	light.light_energy = 3.2
	light.omni_range = 8.0
	world.add_child(light)

	pixel_viewport.mount_world(world)

	_alden = ALDEN_SCENE.instantiate() as AldenController
	_alden.name = "Alden"
	_alden.position = Vector3(0.0, 0.0, 3.2)
	_alden.pixel_viewport = pixel_viewport
	_alden.combat_feedback = combat_feedback
	world.add_child(_alden)

	combat_feedback.camera_rig = pixel_viewport.get_camera_rig()
	pixel_viewport.get_camera_rig().set_follow_target(_alden, true)
	hud.bind_player(_alden)
	dialogue_ui.bind_player(_alden)


func get_spawn_used() -> String:
	return _spawn_used
