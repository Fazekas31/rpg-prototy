extends Node

## Mapa 01 — Estrada do Bosque (Ticket #5).
## Entardecer sob chuva fina, carroça emboscada com flechas de ferro negro,
## 2 batedores orcs, diálogo carroca_intro.json com Rurik/Maren e portal da ponte.

const ALDEN_SCENE: PackedScene = preload("res://scenes/entities/alden.tscn")
const ORC_SCENE: PackedScene = preload("res://scenes/entities/orc_scout.tscn")
const ENCOUNTER_ID: String = "estrada_ambush"

## Estrutura de ritmo validada por testes (`level-design` Pattern 2).
const LEVEL_BEATS: Array[Dictionary] = [
	{ "room": "road_south", "type": "teach", "intensity": 0.1 },
	{ "room": "wagon_ambush", "type": "combat", "intensity": 0.6 },
	{ "room": "wagon_camp", "type": "rest", "intensity": 0.15 },
	{ "room": "bridge_portal", "type": "rest", "intensity": 0.2 },
]

## Grafo de progressão validado contra soft-lock (`level-design` Pattern 3).
const ROOM_GRAPH: Dictionary = {
	"road_south": {
		"exits": [{ "to": "wagon_ambush" }],
	},
	"wagon_ambush": {
		"grants": "ambush_cleared",
		"exits": [
			{ "to": "road_south" },
			{ "to": "wagon_camp", "needs": "ambush_cleared" },
		],
	},
	"wagon_camp": {
		"grants": "escoltar_ate_pedravale",
		"exits": [
			{ "to": "wagon_ambush" },
			{ "to": "bridge_portal", "needs": "escoltar_ate_pedravale" },
		],
	},
	"bridge_portal": {
		"exits": [{ "to": "wagon_camp" }],
	},
}

var _alden: AldenController = null
var _orcs: Array[OrcScout] = []
var _alive_orc_count: int = 0
var _wagon_npc: NpcInteractable = null
var _bridge_portal: MapPortal = null
var _using_chunky: bool = false

@onready var pixel_viewport: PixelViewport = $PixelViewport
@onready var combat_feedback: CombatFeedback = $CombatFeedback
@onready var hud: GameHUD = $UILayer/HUD
@onready var dialogue_ui: DialogueUI = $UILayer/DialogueUI


func _ready() -> void:
	GameState.current_map_id = "estrada_bosque"
	GameState.set_atmosphere("rainy_dusk")
	_ensure_starter_gear()
	if not GameState.is_dialogue_completed("carroca_intro"):
		GameState.unlock_objective("investigar_carroca")

	var world: Node3D = _build_road_world()
	pixel_viewport.mount_world(world)

	var spawn_id: String = MapTransitionManager.consume_pending_spawn()
	var spawn_pos: Vector3 = Vector3(-4.8, 0.0, 4.8)
	if spawn_id == "bridge_return":
		spawn_pos = Vector3(7.0, 0.0, -7.0)

	_alden = ALDEN_SCENE.instantiate() as AldenController
	_alden.name = "Alden"
	_alden.position = spawn_pos
	_alden.pixel_viewport = pixel_viewport
	_alden.combat_feedback = combat_feedback
	world.add_child(_alden)

	combat_feedback.camera_rig = pixel_viewport.get_camera_rig()
	pixel_viewport.get_camera_rig().set_follow_target(_alden, true)
	hud.bind_player(_alden)
	dialogue_ui.bind_player(_alden)

	DialogueManager.dialogue_ended.connect(_on_dialogue_ended)


func _exit_tree() -> void:
	if DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.disconnect(_on_dialogue_ended)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_F1:
		_using_chunky = not _using_chunky
		pixel_viewport.set_resolution_preset("480x270" if _using_chunky else "640x360")


func get_player() -> AldenController:
	return _alden


func get_orc_scouts() -> Array[OrcScout]:
	return _orcs


func get_wagon_npc() -> NpcInteractable:
	return _wagon_npc


func get_bridge_portal() -> MapPortal:
	return _bridge_portal


func get_dialogue_ui() -> DialogueUI:
	return dialogue_ui


func _ensure_starter_gear() -> void:
	if InventoryManager.get_item_count("espada_guardiao") <= 0:
		InventoryManager.add_item("espada_guardiao", 1)
	if InventoryManager.get_equipped_item("main_hand").is_empty():
		InventoryManager.equip_item("espada_guardiao")
	if InventoryManager.get_item_count("lampiao_ferro") <= 0:
		InventoryManager.add_item("lampiao_ferro", 1)
	if InventoryManager.get_equipped_item("off_hand").is_empty():
		InventoryManager.equip_item("lampiao_ferro")


func _on_orc_defeated(_orc: Node) -> void:
	_alive_orc_count = maxi(0, _alive_orc_count - 1)
	if _alive_orc_count == 0:
		GameState.mark_encounter_defeated(ENCOUNTER_ID)


func _on_dialogue_ended(ended_id: String) -> void:
	if ended_id == "carroca_intro":
		GameState.complete_objective("investigar_carroca")


func _build_road_world() -> Node3D:
	var root_node: Node3D = Node3D.new()
	root_node.name = "EstradaBosqueWorld"

	var mud_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#3B352D"), 0.055, 0.94, 11, 64, Vector3(10.0, 3.0, 1.0)
	)
	var moss_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#35402E"), 0.06, 0.96, 22, 64, Vector3(9.0, 9.0, 1.0)
	)
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.065, 0.90, 33)
	var dark_stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3E4445"), 0.06, 0.92, 44)
	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5A4633"), 0.06, 0.91, 51)
	var dark_wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3A2C1F"), 0.05, 0.93, 52)
	var bark_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3B3027"), 0.05, 0.95, 55)
	var pine_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2B3829"), 0.055, 0.96, 66)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#262A2D"), 0.04, 0.45, 70)
	iron_mat.metallic = 0.80
	var puddle_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.14, 0.17, 0.19, 0.90))
	var lantern_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FFBE6B"), Color("#FF9A3C"), 3.0)
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF7A28"), Color("#E86A1C"), 2.8)

	# Chão físico (layer 1: world) + estrada lamacenta diagonal.
	var ground_body: StaticBody3D = StaticBody3D.new()
	ground_body.name = "GroundBody"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_col: CollisionShape3D = CollisionShape3D.new()
	var ground_shape: BoxShape3D = BoxShape3D.new()
	ground_shape.size = Vector3(52.0, 1.0, 52.0)
	ground_col.shape = ground_shape
	ground_col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(ground_col)
	root_node.add_child(ground_body)

	_add_box(root_node, "ForestFloor", Vector3(52.0, 0.2, 52.0), Vector3(0.0, -0.1, 0.0), moss_mat)

	# Faixa da estrada girada a 45 graus para alinhar esquerda->direita na câmera isométrica.
	var road_pivot: Node3D = Node3D.new()
	road_pivot.name = "RoadPivot"
	road_pivot.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	root_node.add_child(road_pivot)

	_add_box(road_pivot, "MudRoad", Vector3(28.0, 0.06, 6.2), Vector3(0.0, 0.01, 0.0), mud_mat)
	# Bordas invisíveis suaves do corredor (evita cair no vazio).
	_add_wall_collider(road_pivot, "NorthBound", Vector3(28.0, 3.0, 0.8), Vector3(0.0, 1.5, -4.6))
	_add_wall_collider(road_pivot, "SouthBound", Vector3(28.0, 3.0, 0.8), Vector3(0.0, 1.5, 4.6))
	_add_wall_collider(road_pivot, "WestBound", Vector3(0.8, 3.0, 10.0), Vector3(-13.5, 1.5, 0.0))
	_add_wall_collider(road_pivot, "EastBound", Vector3(0.8, 3.0, 10.0), Vector3(13.5, 1.5, 0.0))

	# Poças reflexivas e lajes gastas na lama.
	var puddle_x: Array[float] = [-6.2, -2.5, 0.6, 5.2, 8.8]
	for idx: int in range(puddle_x.size()):
		_add_box(
			road_pivot,
			"Puddle_%d" % idx,
			Vector3(2.2, 0.02, 1.4),
			Vector3(puddle_x[idx], 0.045, -0.5 if idx % 2 == 0 else 0.7),
			puddle_mat
		)

	for i: int in range(-9, 12, 2):
		_add_box(
			road_pivot,
			"RoadStone_%d" % i,
			Vector3(0.85, 0.04, 0.68),
			Vector3(float(i), 0.04, 0.25 if i % 4 == 0 else -0.35),
			stone_mat if i % 4 == 0 else dark_stone_mat
		)

	# Árvores escuras e rochas (flanco norte denso; flanco sul espaçado para não ocluir).
	var north_trees: Array[Vector3] = [
		Vector3(-9.5, 0.0, -5.0), Vector3(-6.2, 0.0, -5.4), Vector3(-2.8, 0.0, -5.8),
		Vector3(1.5, 0.0, -6.2), Vector3(5.0, 0.0, -5.3), Vector3(8.5, 0.0, -5.6),
		Vector3(-11.0, 0.0, -3.2),
	]
	for i: int in range(north_trees.size()):
		_add_pine_tree(road_pivot, "NorthPine_%d" % i, north_trees[i], 1.0 + float(i % 2) * 0.15, bark_mat, pine_mat)

	var south_trees: Array[Vector3] = [
		Vector3(-10.2, 0.0, 5.2), Vector3(-4.2, 0.0, 5.8), Vector3(3.4, 0.0, 5.9), Vector3(9.6, 0.0, 5.5),
	]
	for i: int in range(south_trees.size()):
		_add_pine_tree(road_pivot, "SouthPine_%d" % i, south_trees[i], 0.85, bark_mat, pine_mat)

	var rocks: Array[Vector3] = [
		Vector3(-5.0, 0.35, -3.9), Vector3(4.0, 0.42, -3.8), Vector3(-1.4, 0.3, 3.8), Vector3(7.4, 0.4, 3.9),
	]
	for i: int in range(rocks.size()):
		_add_box(road_pivot, "Boulder_%d" % i, Vector3(1.3, 0.85, 1.0), rocks[i], dark_stone_mat)

	# Carroça emboscada tombada (ponto focal central, luz quente + flechas de ferro negro).
	var wagon: StaticBody3D = StaticBody3D.new()
	wagon.name = "AmbushWagon"
	wagon.collision_layer = 1
	wagon.collision_mask = 0
	wagon.position = Vector3(1.2, 0.0, -1.6)
	wagon.rotation_degrees = Vector3(0.0, 28.0, -11.0)
	var wagon_col: CollisionShape3D = CollisionShape3D.new()
	var wagon_shape: BoxShape3D = BoxShape3D.new()
	wagon_shape.size = Vector3(2.8, 1.4, 1.6)
	wagon_col.shape = wagon_shape
	wagon_col.position = Vector3(0.0, 0.7, 0.0)
	wagon.add_child(wagon_col)
	root_node.add_child(wagon)

	_add_box(wagon, "WagonBed", Vector3(2.6, 0.22, 1.45), Vector3(0.0, 0.55, 0.0), wood_mat)
	_add_box(wagon, "WagonSideL", Vector3(2.6, 0.65, 0.14), Vector3(0.0, 0.96, -0.66), dark_wood_mat)
	_add_box(wagon, "WagonSideR", Vector3(2.6, 0.48, 0.14), Vector3(0.0, 0.88, 0.66), wood_mat)
	_add_cylinder(wagon, "WheelRearL", 0.50, 0.50, 0.12, Vector3(-0.85, 0.45, -0.78), dark_wood_mat, Vector3(90.0, 0.0, 0.0))
	_add_cylinder(wagon, "WheelFrontR", 0.42, 0.42, 0.12, Vector3(0.88, 0.38, 0.76), dark_wood_mat, Vector3(90.0, 0.0, 0.0))
	# Flechas de ferro negro cravadas na lateral da carroça.
	_add_box(wagon, "BlackArrow1", Vector3(0.04, 0.04, 0.72), Vector3(-0.35, 1.04, 0.85), iron_mat)
	_add_box(wagon, "BlackArrow2", Vector3(0.04, 0.04, 0.68), Vector3(0.45, 0.92, 0.82), iron_mat)
	# Lampião caído junto à carroça (ponto quente principal da emboscada).
	_add_box(root_node, "WagonLantern", Vector3(0.18, 0.24, 0.18), Vector3(-0.1, 0.18, -0.9), lantern_mat)
	var wagon_light: OmniLight3D = OmniLight3D.new()
	wagon_light.name = "WagonLight"
	wagon_light.position = Vector3(-0.1, 0.85, -0.9)
	wagon_light.light_color = Color("#FF9A3C")
	wagon_light.light_energy = 3.8
	wagon_light.omni_range = 8.2
	wagon_light.omni_attenuation = 1.5
	wagon_light.shadow_enabled = true
	root_node.add_child(wagon_light)

	# Rurik e Maren (NpcInteractable -> carroca_intro.json).
	_wagon_npc = NpcInteractable.new()
	_wagon_npc.name = "WagonSurvivors"
	_wagon_npc.npc_name = "Rurik e Maren"
	_wagon_npc.dialogue_id = "carroca_intro"
	_wagon_npc.required_defeated_encounter = ENCOUNTER_ID
	_wagon_npc.blocked_prompt = "Derrote os batedores orcs antes de falar"
	_wagon_npc.talk_prompt = "Falar com Rurik e Maren"
	_wagon_npc.position = Vector3(-0.3, 0.0, -2.5)
	root_node.add_child(_wagon_npc)
	_build_rurik_and_maren_meshes(_wagon_npc, iron_mat, wood_mat)

	# Ponte de pedra e portal para Pedravale (com braseiro-guia quente).
	var bridge_pos: Vector3 = Vector3(8.5, 0.0, -8.5)
	_bridge_portal = MapPortal.new()
	_bridge_portal.name = "BridgePortal"
	_bridge_portal.target_map_id = "pedravale"
	_bridge_portal.target_spawn_id = "bridge_south"
	_bridge_portal.required_objective = "escoltar_ate_pedravale"
	_bridge_portal.locked_prompt = "Converse com Rurik e Maren na carroça"
	_bridge_portal.unlocked_prompt = "Atravessar a Ponte para Pedravale"
	_bridge_portal.position = bridge_pos
	root_node.add_child(_bridge_portal)

	var bridge_deck: Node3D = Node3D.new()
	bridge_deck.name = "StoneBridge"
	bridge_deck.position = bridge_pos
	bridge_deck.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	root_node.add_child(bridge_deck)
	_add_box(bridge_deck, "BridgeSlab", Vector3(4.2, 0.16, 4.4), Vector3(0.0, 0.08, 0.0), stone_mat)
	_add_box(bridge_deck, "ParapetL", Vector3(4.2, 0.85, 0.45), Vector3(0.0, 0.42, -2.1), dark_stone_mat)
	_add_box(bridge_deck, "ParapetR", Vector3(4.2, 0.85, 0.45), Vector3(0.0, 0.42, 2.1), dark_stone_mat)
	_add_cylinder(bridge_deck, "BridgeBrazierStand", 0.24, 0.18, 0.72, Vector3(-1.4, 0.36, -1.6), iron_mat, Vector3.ZERO)
	_add_box(bridge_deck, "BridgeBrazierCoals", Vector3(0.30, 0.14, 0.30), Vector3(-1.4, 0.76, -1.6), ember_mat)
	var bridge_light: OmniLight3D = OmniLight3D.new()
	bridge_light.name = "BridgeLight"
	bridge_light.position = Vector3(-1.4, 1.25, -1.6)
	bridge_light.light_color = Color("#E86A1C")
	bridge_light.light_energy = 3.2
	bridge_light.omni_range = 7.5
	bridge_light.omni_attenuation = 1.6
	bridge_deck.add_child(bridge_light)

	# 2 Batedores Orcs (se o encontro ainda não foi vencido).
	_orcs.clear()
	_alive_orc_count = 0
	if not GameState.is_encounter_defeated(ENCOUNTER_ID):
		var orc_spawns: Array[Dictionary] = [
			{
				"name": "OrcScout_1",
				"pos": Vector3(-1.9, 0.0, 1.8),
				"patrol": [Vector3(-2.6, 0.0, 2.4), Vector3(-0.9, 0.0, 0.6)],
			},
			{
				"name": "OrcScout_2",
				"pos": Vector3(2.4, 0.0, 0.8),
				"patrol": [Vector3(1.8, 0.0, 1.4), Vector3(3.1, 0.0, -0.3)],
			},
		]
		for cfg: Dictionary in orc_spawns:
			var orc: OrcScout = ORC_SCENE.instantiate() as OrcScout
			orc.name = str(cfg["name"])
			orc.position = cfg["pos"] as Vector3
			var raw_pts: Array = cfg["patrol"] as Array
			var typed_pts: Array[Vector3] = []
			for pt_var: Variant in raw_pts:
				typed_pts.append(pt_var as Vector3)
			orc.patrol_points = typed_pts
			orc.defeated.connect(_on_orc_defeated)
			root_node.add_child(orc)
			_orcs.append(orc)
			_alive_orc_count += 1

	return root_node


func _build_rurik_and_maren_meshes(parent: Node3D, iron_mat: Material, wood_mat: Material) -> void:
	var beard_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#6F4D34"), 0.04, 0.92, 301)
	var armor_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4E5558"), 0.05, 0.62, 302)
	armor_mat.metallic = 0.65
	var maren_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#6B4E3F"), 0.045, 0.92, 303)
	var skin_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9D7E67"), 0.03, 0.85, 304)

	# Rurik (anão robusto ~1.38m, cota e machado).
	var rurik: Node3D = Node3D.new()
	rurik.name = "RurikMesh"
	rurik.position = Vector3(-0.35, 0.0, 0.25)
	parent.add_child(rurik)
	_add_box(rurik, "Body", Vector3(0.54, 0.92, 0.38), Vector3(0.0, 0.46, 0.0), armor_mat)
	_add_box(rurik, "Head", Vector3(0.28, 0.26, 0.26), Vector3(0.0, 1.06, 0.0), skin_mat)
	_add_box(rurik, "Beard", Vector3(0.28, 0.32, 0.16), Vector3(0.0, 0.88, 0.14), beard_mat)
	_add_box(rurik, "AxeShaft", Vector3(0.06, 0.88, 0.06), Vector3(0.36, 0.56, 0.08), wood_mat)
	_add_box(rurik, "AxeHead", Vector3(0.24, 0.22, 0.06), Vector3(0.42, 0.88, 0.08), iron_mat)

	# Maren (mercadora ferida sentada junto aos caixotes).
	var maren: Node3D = Node3D.new()
	maren.name = "MarenMesh"
	maren.position = Vector3(0.48, 0.0, -0.10)
	parent.add_child(maren)
	_add_box(maren, "Dress", Vector3(0.42, 0.72, 0.36), Vector3(0.0, 0.36, 0.0), maren_mat)
	_add_box(maren, "Head", Vector3(0.21, 0.23, 0.21), Vector3(0.0, 0.84, 0.0), skin_mat)
	_add_box(maren, "Crate", Vector3(0.65, 0.48, 0.55), Vector3(0.52, 0.24, -0.25), wood_mat)


func _add_pine_tree(
	parent: Node3D,
	node_name: String,
	pos: Vector3,
	scale_factor: float,
	bark_mat: Material,
	pine_mat: Material
) -> void:
	_add_cylinder(
		parent, node_name + "_Trunk",
		0.20 * scale_factor, 0.28 * scale_factor, 3.0 * scale_factor,
		pos + Vector3(0.0, 1.5 * scale_factor, 0.0), bark_mat, Vector3.ZERO
	)
	_add_cylinder(
		parent, node_name + "_Low",
		0.08 * scale_factor, 1.45 * scale_factor, 2.6 * scale_factor,
		pos + Vector3(0.0, 2.9 * scale_factor, 0.0), pine_mat, Vector3.ZERO
	)
	_add_cylinder(
		parent, node_name + "_Top",
		0.06 * scale_factor, 1.0 * scale_factor, 2.1 * scale_factor,
		pos + Vector3(0.0, 4.4 * scale_factor, 0.0), pine_mat, Vector3.ZERO
	)


func _add_wall_collider(parent: Node3D, node_name: String, size: Vector3, pos: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)
	parent.add_child(body)


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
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
	mat: Material,
	rot_deg: Vector3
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
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi
