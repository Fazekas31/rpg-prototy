extends Node

## Mapa 02 — Pedravale (Tickets #6 e #7).
## Hub com poço central, casas enxaimel, fogueira central, agricultura/construção
## no GridSystem 1x1m, investida noturna e chegada de Corwin (clímax do Vertical Slice).

signal night_raid_started(raider_count: int)
signal night_raid_repelled()
signal corwin_arrived(corwin: CorwinNpc)
signal vertical_slice_finished()

const ALDEN_SCENE: PackedScene = preload("res://scenes/entities/alden.tscn")
const ORC_SCENE: PackedScene = preload("res://scenes/entities/orc_scout.tscn")
const RAID_ENCOUNTER_ID: String = "pedravale_night_raid"
const CORWIN_GATE_POS: Vector3 = Vector3(0.0, 0.0, 7.2)
const CORWIN_CAMPFIRE_POS: Vector3 = Vector3(-0.05, 0.0, -3.1)

## Estrutura de ritmo do hub validada por testes (`level-design` Pattern 2).
const LEVEL_BEATS: Array[Dictionary] = [
	{ "room": "south_gate", "type": "rest", "intensity": 0.1 },
	{ "room": "central_plaza", "type": "teach", "intensity": 0.2 },
	{ "room": "farm_plots", "type": "rest", "intensity": 0.25 },
	{ "room": "forge_ruins", "type": "explore", "intensity": 0.35 },
	{ "room": "north_palisade", "type": "combat", "intensity": 0.7 },
	{ "room": "central_plaza", "type": "rest", "intensity": 0.15 },
]

## Grafo de progressão do hub validado contra soft-lock (`level-design` Pattern 3).
const ROOM_GRAPH: Dictionary = {
	"south_gate": {
		"exits": [{ "to": "central_plaza" }],
	},
	"central_plaza": {
		"grants": "garrick_supplies",
		"exits": [
			{ "to": "south_gate" },
			{ "to": "farm_plots" },
			{ "to": "forge_ruins", "needs": "garrick_supplies" },
		],
	},
	"farm_plots": {
		"grants": "winter_crops_planted",
		"exits": [{ "to": "central_plaza" }],
	},
	"forge_ruins": {
		"grants": "salvage_collected",
		"exits": [
			{ "to": "central_plaza" },
			{ "to": "north_palisade", "needs": "salvage_collected" },
		],
	},
	"north_palisade": {
		"exits": [{ "to": "forge_ruins" }],
	},
}

const FARM_ZONE_MIN: Vector2i = Vector2i(-5, 3)
const FARM_ZONE_MAX: Vector2i = Vector2i(-2, 6)
const FORGE_SITE_MIN: Vector2i = Vector2i(5, -3)
const FORGE_SITE_MAX: Vector2i = Vector2i(7, -1)
const DEFENSE_ZONE_MIN: Vector2i = Vector2i(2, -9)
const DEFENSE_ZONE_MAX: Vector2i = Vector2i(5, -7)

var climax_save_path_override: String = ""

var _spawn_used: String = ""
var _world_root: Node3D = null
var _alden: AldenController = null
var _grid_system: GridSystem = null
var _garrick_npc: NpcInteractable = null
var _campfire: CampfireRest = null
var _return_portal: MapPortal = null
var _forge_ruins: Node3D = null
var _rurik_visual: Node3D = null
var _corwin_npc: CorwinNpc = null
var _raid_orcs: Array[OrcScout] = []
var _alive_raid_orcs: int = 0
var _raid_active: bool = false
var _salvage_piles: Dictionary = {}
var _using_chunky: bool = false
var _brazier_light: OmniLight3D = null

@onready var pixel_viewport: PixelViewport = $PixelViewport
@onready var combat_feedback: CombatFeedback = $CombatFeedback
@onready var hud: GameHUD = $UILayer/HUD
@onready var dialogue_ui: DialogueUI = $UILayer/DialogueUI


func _ready() -> void:
	GameState.current_map_id = "pedravale"
	_spawn_used = MapTransitionManager.consume_pending_spawn()
	_ensure_starter_gear()

	_world_root = _build_pedravale_world()
	pixel_viewport.mount_world(_world_root)

	var spawn_pos: Vector3 = Vector3(0.0, 0.0, 2.6)
	if _spawn_used == "north_gate":
		spawn_pos = Vector3(3.2, 0.0, -6.2)

	_alden = ALDEN_SCENE.instantiate() as AldenController
	_alden.name = "Alden"
	_alden.position = spawn_pos
	_alden.pixel_viewport = pixel_viewport
	_alden.combat_feedback = combat_feedback
	_world_root.add_child(_alden)

	_grid_system.pixel_viewport = pixel_viewport
	_grid_system.player = _alden
	_campfire.grid_system = _grid_system

	_grid_system.building_placed.connect(_on_building_placed)
	DialogueManager.dialogue_ended.connect(_on_dialogue_ended)

	combat_feedback.camera_rig = pixel_viewport.get_camera_rig()
	pixel_viewport.get_camera_rig().set_follow_target(_alden, true)
	hud.bind_player(_alden)
	hud.bind_grid_system(_grid_system)
	dialogue_ui.bind_player(_alden)

	_sync_village_progression(true)


func _exit_tree() -> void:
	if is_instance_valid(_grid_system) and _grid_system.building_placed.is_connected(_on_building_placed):
		_grid_system.building_placed.disconnect(_on_building_placed)
	if DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.disconnect(_on_dialogue_ended)


func _process(_delta: float) -> void:
	if _brazier_light != null:
		var stepped_tick: float = floorf(float(Time.get_ticks_msec()) * 0.01)
		_brazier_light.light_energy = 3.4 + sin(stepped_tick * 2.1) * 0.20


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_F1:
		_using_chunky = not _using_chunky
		pixel_viewport.set_resolution_preset("480x270" if _using_chunky else "640x360")


# --- Getters para sistemas e testes ---

func get_spawn_used() -> String:
	return _spawn_used


func get_player() -> AldenController:
	return _alden


func get_grid_system() -> GridSystem:
	return _grid_system


func get_garrick_npc() -> NpcInteractable:
	return _garrick_npc


func get_campfire() -> CampfireRest:
	return _campfire


func get_salvage_piles() -> Array[SalvagePile]:
	var out: Array[SalvagePile] = []
	for pile_var: Variant in _salvage_piles.values():
		var pile: SalvagePile = pile_var as SalvagePile
		if pile != null:
			out.append(pile)
	return out


func get_salvage_pile(salvage_id: String) -> SalvagePile:
	return _salvage_piles.get(salvage_id, null) as SalvagePile


func get_return_portal() -> MapPortal:
	return _return_portal


func get_hud() -> GameHUD:
	return hud


func get_dialogue_ui() -> DialogueUI:
	return dialogue_ui


func get_raid_orcs() -> Array[OrcScout]:
	return _raid_orcs


func is_night_raid_active() -> bool:
	return _raid_active


func get_corwin_npc() -> CorwinNpc:
	return _corwin_npc


func get_rurik_visual() -> Node3D:
	return _rurik_visual


func get_forge_ruins() -> Node3D:
	return _forge_ruins


# --- Progressão de Pedravale (Forja, Investida Noturna, Chegada de Corwin) ---

func _sync_village_progression(on_initial_load: bool) -> void:
	_sync_forge_visuals()

	if bool(GameState.get_flag("vertical_slice_completed", false)):
		GameState.set_atmosphere("campfire_climax")
		_ensure_corwin(true)
	elif GameState.has_building("forja_rurik") and GameState.is_encounter_defeated(RAID_ENCOUNTER_ID):
		GameState.set_atmosphere("campfire_climax")
		_ensure_corwin(on_initial_load)
		if GameState.get_objective_status("falar_com_corwin").is_empty():
			GameState.unlock_objective("falar_com_corwin")
	elif GameState.has_building("forja_rurik") and GameState.has_building("palicada_madeira") and not GameState.is_encounter_defeated(RAID_ENCOUNTER_ID):
		_start_night_raid()
	else:
		GameState.set_atmosphere("dusk_hub")


func _sync_forge_visuals() -> void:
	if not GameState.has_building("forja_rurik"):
		return
	if is_instance_valid(_forge_ruins):
		_forge_ruins.visible = false
	GameState.set_flag("forge_rebuilt", true)
	if is_instance_valid(_grid_system) and is_instance_valid(_rurik_visual):
		var forge_node: ForgeRurik = _grid_system.get_building_node("forja_rurik") as ForgeRurik
		if forge_node != null:
			_rurik_visual.global_position = forge_node.get_rurik_anchor_world_pos()
			_rurik_visual.rotation_degrees = Vector3(0.0, -90.0, 0.0)


func _on_building_placed(_building_id: String, _origin_cell: Vector2i, _node: Node3D) -> void:
	_sync_forge_visuals()
	if (
		GameState.has_building("forja_rurik")
		and GameState.has_building("palicada_madeira")
		and not GameState.is_encounter_defeated(RAID_ENCOUNTER_ID)
		and not _raid_active
	):
		_start_night_raid()


func _start_night_raid() -> void:
	if _raid_active or _world_root == null:
		return
	_raid_active = true
	if is_instance_valid(_grid_system):
		_grid_system.set_mode(GridSystem.Mode.NONE)

	GameState.set_atmosphere("night_raid")
	GameState.unlock_objective("defender_pedravale")

	_raid_orcs.clear()
	_alive_raid_orcs = 0
	var raid_spawns: Array[Dictionary] = [
		{
			"name": "RaidOrc_1",
			"pos": Vector3(3.4, 0.0, -6.4),
			"patrol": [Vector3(3.4, 0.0, -6.4), Vector3(1.6, 0.0, -2.8)],
		},
		{
			"name": "RaidOrc_2",
			"pos": Vector3(5.2, 0.0, -6.6),
			"patrol": [Vector3(5.2, 0.0, -6.6), Vector3(2.8, 0.0, -3.2)],
		},
	]
	for cfg: Dictionary in raid_spawns:
		var orc: OrcScout = ORC_SCENE.instantiate() as OrcScout
		orc.name = str(cfg["name"])
		orc.position = cfg["pos"] as Vector3
		orc.detect_range = 14.0
		orc.lose_range = 18.0
		var raw_pts: Array = cfg["patrol"] as Array
		var typed_pts: Array[Vector3] = []
		for pt_var: Variant in raw_pts:
			typed_pts.append(pt_var as Vector3)
		orc.patrol_points = typed_pts
		orc.defeated.connect(_on_raid_orc_defeated)
		_world_root.add_child(orc)
		_raid_orcs.append(orc)
		_alive_raid_orcs += 1

	night_raid_started.emit(_raid_orcs.size())


func _on_raid_orc_defeated(_orc: Node) -> void:
	_alive_raid_orcs = maxi(0, _alive_raid_orcs - 1)
	if _alive_raid_orcs > 0:
		return
	_raid_active = false
	GameState.mark_encounter_defeated(RAID_ENCOUNTER_ID)
	GameState.complete_objective("defender_pedravale")
	night_raid_repelled.emit()

	if GameState.has_building("forja_rurik"):
		GameState.set_atmosphere("campfire_climax")
		_ensure_corwin(false)
		GameState.unlock_objective("falar_com_corwin")


func _ensure_corwin(snap_immediately: bool) -> void:
	if _world_root == null:
		return
	if not is_instance_valid(_corwin_npc):
		_corwin_npc = CorwinNpc.new()
		_corwin_npc.name = "CorwinNPC"
		_corwin_npc.arrived_at_campfire.connect(_on_corwin_arrived)
		_world_root.add_child(_corwin_npc)

	if snap_immediately:
		_corwin_npc.start_entrance_walk(CORWIN_CAMPFIRE_POS, CORWIN_CAMPFIRE_POS, 2.6)
		_corwin_npc.snap_to_target()
	elif not _corwin_npc.is_walking() and not _corwin_npc.has_arrived():
		_corwin_npc.start_entrance_walk(CORWIN_GATE_POS, CORWIN_CAMPFIRE_POS, 2.6)


func _on_corwin_arrived() -> void:
	if is_instance_valid(_corwin_npc):
		corwin_arrived.emit(_corwin_npc)


func _on_dialogue_ended(ended_id: String) -> void:
	if ended_id != "corwin_chegada":
		return
	if GameState.get_objective_status("falar_com_corwin") == "active":
		GameState.complete_objective("falar_com_corwin")
	var target_save: String = climax_save_path_override if not climax_save_path_override.is_empty() else GameState.DEFAULT_SAVE_PATH
	GameState.save_game(target_save)
	vertical_slice_finished.emit()


func _ensure_starter_gear() -> void:
	if InventoryManager.get_item_count("espada_guardiao") <= 0:
		InventoryManager.add_item("espada_guardiao", 1)
	if InventoryManager.get_equipped_item("main_hand").is_empty():
		InventoryManager.equip_item("espada_guardiao")
	if InventoryManager.get_item_count("lampiao_ferro") <= 0:
		InventoryManager.add_item("lampiao_ferro", 1)
	if InventoryManager.get_equipped_item("off_hand").is_empty():
		InventoryManager.equip_item("lampiao_ferro")


# --- Construção modular da vila Pedravale ---

func _build_pedravale_world() -> Node3D:
	var root_node: Node3D = Node3D.new()
	root_node.name = "PedravaleWorld"

	# Paleta terrosa sombria extraída de docs/references/ref_02_vila_pedravale.jpg.
	var grass_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#384130"), 0.06, 0.96, 201, 64, Vector3(11.0, 11.0, 1.0)
	)
	var mud_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#463E35"), 0.06, 0.95, 202, 64, Vector3(6.0, 6.0, 1.0)
	)
	var loam_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(
		Color("#3B3126"), 0.055, 0.96, 203, 32, Vector3(3.0, 3.0, 1.0)
	)
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.065, 0.90, 204, 64)
	var dark_stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3E4445"), 0.06, 0.92, 205, 64)
	var plaster_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#8E8574"), 0.06, 0.93, 206, 32)
	var timber_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#463628"), 0.055, 0.92, 207, 32)
	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C4834"), 0.06, 0.91, 208, 32)
	var thatch_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#8A7A4E"), 0.075, 0.95, 209, 32)
	var thatch_worn_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#695D3E"), 0.07, 0.96, 210, 32)
	var bark_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3B3027"), 0.05, 0.95, 211, 32)
	var pine_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2B3829"), 0.055, 0.96, 212, 32)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2D3134"), 0.04, 0.50, 213, 32)
	iron_mat.metallic = 0.78
	var puddle_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.16, 0.19, 0.21, 0.88))
	var water_dark_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.08, 0.11, 0.13, 0.96))
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF7A28"), Color("#E86A1C"), 3.0)
	var window_glow_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#C98E44"), Color("#B8762E"), 1.6)

	# Chão físico (layer 1: world) + terreno base musgoso.
	var ground_body: StaticBody3D = StaticBody3D.new()
	ground_body.name = "GroundBody"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_col: CollisionShape3D = CollisionShape3D.new()
	var ground_shape: BoxShape3D = BoxShape3D.new()
	ground_shape.size = Vector3(54.0, 1.0, 54.0)
	ground_col.shape = ground_shape
	ground_col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(ground_col)
	root_node.add_child(ground_body)

	_add_box(root_node, "VillageGround", Vector3(54.0, 0.2, 54.0), Vector3(0.0, -0.1, 0.0), grass_mat)

	# Bordas invisíveis suaves do hub.
	_add_wall_collider(root_node, "BoundNorth", Vector3(28.0, 3.0, 0.8), Vector3(0.0, 1.5, -12.5))
	_add_wall_collider(root_node, "BoundSouth", Vector3(28.0, 3.0, 0.8), Vector3(0.0, 1.5, 12.5))
	_add_wall_collider(root_node, "BoundWest", Vector3(0.8, 3.0, 26.0), Vector3(-13.5, 1.5, 0.0))
	_add_wall_collider(root_node, "BoundEast", Vector3(0.8, 3.0, 26.0), Vector3(13.5, 1.5, 0.0))

	# Praça circular lamacenta + caminhos radiais (poço -> horta, fogueira, forja, saída nordeste e sul).
	_add_cylinder(root_node, "PlazaMud", 4.6, 4.6, 0.04, Vector3(0.0, 0.012, 0.0), mud_mat, Vector3.ZERO)
	_add_box(root_node, "PathSouthGate", Vector3(2.8, 0.04, 8.6), Vector3(0.0, 0.01, 5.2), mud_mat)
	_add_box(root_node, "PathToFarm", Vector3(4.8, 0.04, 2.6), Vector3(-2.6, 0.01, 3.2), mud_mat, Vector3(0.0, -18.0, 0.0))
	_add_box(root_node, "PathToForge", Vector3(7.2, 0.04, 2.5), Vector3(3.4, 0.01, -1.6), mud_mat, Vector3(0.0, 12.0, 0.0))
	_add_box(root_node, "PathToNorth", Vector3(3.0, 0.04, 9.6), Vector3(2.2, 0.01, -5.2), mud_mat, Vector3(0.0, -24.0, 0.0))

	var puddles: Array[Vector3] = [
		Vector3(-1.8, 0.036, 1.4), Vector3(2.1, 0.036, 0.9),
		Vector3(0.9, 0.036, -2.1), Vector3(-2.8, 0.036, -2.4),
	]
	for idx: int in range(puddles.size()):
		_add_box(root_node, "Puddle_%d" % idx, Vector3(1.5, 0.015, 1.0), puddles[idx], puddle_mat, Vector3(0.0, float(idx) * 23.0, 0.0))

	var cobbles: Array[Vector3] = [
		Vector3(-1.0, 0.032, 2.2), Vector3(1.1, 0.032, 2.0), Vector3(-0.3, 0.032, 4.2),
		Vector3(2.0, 0.032, -0.7), Vector3(3.6, 0.032, -0.9), Vector3(-1.9, 0.032, 0.2),
	]
	for i: int in range(cobbles.size()):
		_add_box(root_node, "Cobble_%d" % i, Vector3(0.65, 0.03, 0.55), cobbles[i], stone_mat if i % 2 == 0 else dark_stone_mat)

	# 1. Poço Central (0, 0, 0).
	_build_central_well(root_node, stone_mat, dark_stone_mat, timber_mat, thatch_worn_mat, water_dark_mat)

	# 2. Casas enxaimel ao redor da praça (NW estalagem, N-centro avariada, S-SE casa sul).
	_build_cottage(
		root_node, "TavernCottage", Vector3(-6.2, 0.0, -4.0), 0.0,
		Vector3(4.2, 2.3, 3.2), plaster_mat, timber_mat, thatch_mat, stone_mat, window_glow_mat, false
	)
	_build_barrel_cluster(root_node, "TavernBarrels", Vector3(-4.0, 0.0, -3.5), wood_mat, iron_mat)

	_build_cottage(
		root_node, "NorthDamagedCottage", Vector3(-1.6, 0.0, -6.8), 0.0,
		Vector3(4.0, 2.2, 3.0), plaster_mat, timber_mat, thatch_worn_mat, stone_mat, window_glow_mat, true
	)

	_build_cottage(
		root_node, "SouthCottage", Vector3(6.6, 0.0, 6.2), 90.0,
		Vector3(3.8, 2.2, 2.8), plaster_mat, timber_mat, thatch_mat, stone_mat, window_glow_mat, false
	)

	# 3. Fogueira central de descanso e save (-1.2, 0, -3.4).
	_campfire = CampfireRest.new()
	_campfire.name = "CentralCampfire"
	_campfire.position = Vector3(-1.2, 0.0, -3.4)
	root_node.add_child(_campfire)

	# 4. Garrick (NPC interativo -> garrick_pedravale.json) + Maren e Rurik visuais.
	_garrick_npc = NpcInteractable.new()
	_garrick_npc.name = "GarrickNPC"
	_garrick_npc.npc_name = "Garrick"
	_garrick_npc.dialogue_id = "garrick_pedravale"
	_garrick_npc.required_defeated_encounter = ""
	_garrick_npc.talk_prompt = "Falar com Garrick"
	_garrick_npc.position = Vector3(-2.4, 0.0, -1.2)
	root_node.add_child(_garrick_npc)
	_build_human_npc(_garrick_npc, "GarrickMesh", Color("#5B4636"), Color("#87735B"), 1.72, 311)

	_build_visual_survivors(root_node, iron_mat, wood_mat)

	# 5. GridSystem 1x1m unificado (Agricultura e Construção ativas).
	_grid_system = GridSystem.new()
	_grid_system.name = "GridSystem"
	_grid_system.build_mode_enabled = true
	_grid_system.register_zone_rect("farm_zone", FARM_ZONE_MIN, FARM_ZONE_MAX)
	_grid_system.register_zone_rect("forge_site", FORGE_SITE_MIN, FORGE_SITE_MAX)
	_grid_system.register_zone_rect("defense_perimeter", DEFENSE_ZONE_MIN, DEFENSE_ZONE_MAX)
	root_node.add_child(_grid_system)

	# 6. Canteiros cercados a sudoeste (x in [-5..-2], z in [3..6]).
	_build_farm_enclosure(root_node, loam_mat, wood_mat, timber_mat, iron_mat)

	# 7. Forja arruinada a sudeste (5..7, -3..-1) + 2 escombros coletáveis.
	_build_ruined_forge_site(root_node, stone_mat, dark_stone_mat, timber_mat, iron_mat)
	_add_salvage_pile(root_node, "rubble_forge_west", "Escombros da Forja (Oeste)", Vector3(3.8, 0.0, -1.6))
	_add_salvage_pile(root_node, "rubble_forge_east", "Escombros da Forja (Leste)", Vector3(8.2, 0.0, -0.6))

	# 8. Paliçada com brecha, torre de vigia e braseiro nordeste.
	_build_northeast_palisade(root_node, wood_mat, timber_mat, iron_mat, ember_mat)

	# 9. Portal de retorno à Estrada do Bosque (sul).
	_return_portal = MapPortal.new()
	_return_portal.name = "ReturnToRoadPortal"
	_return_portal.target_map_id = "estrada_bosque"
	_return_portal.target_spawn_id = "bridge_return"
	_return_portal.required_objective = ""
	_return_portal.unlocked_prompt = "Voltar à Estrada do Bosque"
	_return_portal.position = Vector3(0.0, 0.0, 7.8)
	root_node.add_child(_return_portal)
	_add_box(root_node, "SouthGateMarkerL", Vector3(0.45, 1.35, 0.45), Vector3(-1.5, 0.675, 8.4), stone_mat)
	_add_box(root_node, "SouthGateMarkerR", Vector3(0.45, 1.35, 0.45), Vector3(1.5, 0.675, 8.4), stone_mat)

	# 10. Paredão rochoso e pinheiros escuros emoldurando o fundo norte/oeste (sem ocluir).
	_build_scenic_backdrop(root_node, stone_mat, dark_stone_mat, bark_mat, pine_mat)

	return root_node


func _build_central_well(
	parent: Node3D,
	stone_mat: Material,
	dark_stone_mat: Material,
	timber_mat: Material,
	roof_mat: Material,
	water_mat: Material
) -> void:
	var well: StaticBody3D = StaticBody3D.new()
	well.name = "CentralWell"
	well.collision_layer = 1
	well.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.88
	shape.height = 1.6
	col.shape = shape
	col.position = Vector3(0.0, 0.8, 0.0)
	well.add_child(col)
	parent.add_child(well)

	_add_cylinder(well, "WellBase", 0.92, 0.96, 0.14, Vector3(0.0, 0.07, 0.0), dark_stone_mat, Vector3.ZERO)
	_add_cylinder(well, "WellRing", 0.76, 0.80, 0.76, Vector3(0.0, 0.48, 0.0), stone_mat, Vector3.ZERO)
	_add_cylinder(well, "WellWater", 0.56, 0.56, 0.06, Vector3(0.0, 0.84, 0.0), water_mat, Vector3.ZERO)
	_add_box(well, "PostL", Vector3(0.12, 1.50, 0.12), Vector3(-0.72, 1.42, 0.0), timber_mat)
	_add_box(well, "PostR", Vector3(0.12, 1.50, 0.12), Vector3(0.72, 1.42, 0.0), timber_mat)
	_add_box(well, "Crossbar", Vector3(1.56, 0.09, 0.09), Vector3(0.0, 1.48, 0.0), timber_mat)
	_add_box(well, "RoofL", Vector3(1.86, 0.10, 0.96), Vector3(0.0, 2.26, -0.38), roof_mat, Vector3(-32.0, 0.0, 0.0))
	_add_box(well, "RoofR", Vector3(1.86, 0.10, 0.96), Vector3(0.0, 2.26, 0.38), roof_mat, Vector3(32.0, 0.0, 0.0))
	_add_box(well, "WellRidge", Vector3(1.90, 0.10, 0.12), Vector3(0.0, 2.52, 0.0), timber_mat)
	_add_cylinder(well, "Bucket", 0.16, 0.14, 0.24, Vector3(0.95, 0.12, 0.35), timber_mat, Vector3.ZERO)


func _build_cottage(
	parent: Node3D,
	node_name: String,
	pos: Vector3,
	yaw_deg: float,
	size: Vector3,
	plaster_mat: Material,
	timber_mat: Material,
	roof_mat: Material,
	stone_mat: Material,
	window_mat: Material,
	damaged: bool
) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	body.collision_layer = 1
	body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, size.y + 0.8, size.z)
	col.shape = shape
	col.position = Vector3(0.0, (size.y + 0.8) * 0.5, 0.0)
	body.add_child(col)
	parent.add_child(body)

	# Paredes enxaimel e fundação de pedra.
	_add_box(body, "Foundation", Vector3(size.x + 0.14, 0.36, size.z + 0.14), Vector3(0.0, 0.18, 0.0), stone_mat)
	_add_box(body, "Walls", Vector3(size.x, size.y, size.z), Vector3(0.0, size.y * 0.5 + 0.2, 0.0), plaster_mat)
	# Vigas estruturais externas discretas.
	for sx: float in [-size.x * 0.49, 0.0, size.x * 0.49]:
		_add_box(body, "VBeam_%d" % int(sx * 10.0), Vector3(0.14, size.y + 0.04, size.z + 0.06), Vector3(sx, size.y * 0.5 + 0.2, 0.0), timber_mat)
	_add_box(body, "HBeamTop", Vector3(size.x + 0.08, 0.14, size.z + 0.08), Vector3(0.0, size.y + 0.18, 0.0), timber_mat)
	_add_box(body, "Door", Vector3(0.76, 1.48, 0.08), Vector3(-0.35, 0.94, size.z * 0.5 + 0.02), timber_mat)
	_add_box(body, "Window", Vector3(0.56, 0.46, 0.07), Vector3(size.x * 0.22, 1.38, size.z * 0.5 + 0.02), window_mat)

	# Telhado de palha gasta duas águas com trigonometria exata e oitão (PrismMesh).
	var pitch_deg: float = 34.0
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var half_span: float = size.z * 0.5
	var eave: float = 0.34
	var ridge_h: float = half_span * tan(pitch_rad)
	var eave_base_y: float = size.y + 0.2
	var ridge_y: float = eave_base_y + ridge_h
	var slope_len: float = (half_span + eave) / cos(pitch_rad)
	var mid_z: float = (slope_len * 0.5) * cos(pitch_rad)
	var mid_y: float = ridge_y - (slope_len * 0.5) * sin(pitch_rad) + 0.06

	var gable_mi: MeshInstance3D = MeshInstance3D.new()
	gable_mi.name = "Gable"
	var prism: PrismMesh = PrismMesh.new()
	prism.left_to_right = 0.5
	prism.size = Vector3(size.z, ridge_h, size.x - 0.04)
	gable_mi.mesh = prism
	gable_mi.position = Vector3(0.0, eave_base_y + ridge_h * 0.5, 0.0)
	gable_mi.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	gable_mi.material_override = plaster_mat
	body.add_child(gable_mi)

	_add_box(body, "RoofFront", Vector3(size.x + 0.56, 0.18, slope_len), Vector3(0.0, mid_y, mid_z), roof_mat, Vector3(pitch_deg, 0.0, 0.0))
	_add_box(body, "RoofBack", Vector3(size.x + 0.56, 0.18, slope_len), Vector3(0.0, mid_y, -mid_z), roof_mat, Vector3(-pitch_deg, 0.0, 0.0))
	_add_box(body, "Ridge", Vector3(size.x + 0.62, 0.18, 0.22), Vector3(0.0, ridge_y + 0.08, 0.0), timber_mat)
	# Chaminé de pedra lateral.
	_add_box(body, "Chimney", Vector3(0.62, ridge_y + 0.65, 0.62), Vector3(-size.x * 0.36, (ridge_y + 0.65) * 0.5, -size.z * 0.22), stone_mat)
	if damaged:
		# Vigas escuras aparentes no telhado avariado.
		_add_box(body, "ExposedRafter1", Vector3(0.10, 0.16, slope_len * 0.85), Vector3(0.6, mid_y + 0.09, mid_z), timber_mat, Vector3(pitch_deg, 0.0, 0.0))
		_add_box(body, "ExposedRafter2", Vector3(0.10, 0.16, slope_len * 0.85), Vector3(0.95, mid_y + 0.09, mid_z), timber_mat, Vector3(pitch_deg, 0.0, 0.0))


func _build_farm_enclosure(
	parent: Node3D,
	loam_mat: Material,
	wood_mat: Material,
	timber_mat: Material,
	iron_mat: Material
) -> void:
	# Base visual do canteiro 4x4 (células x in [-5..-2], z in [3..6]).
	_add_box(parent, "FarmSoilPlot", Vector3(4.2, 0.04, 4.2), Vector3(-3.5, 0.015, 4.5), loam_mat)

	# Cerca rústica ao redor com abertura ampla voltada para a praça (x = -1.35, z in [2.5..4.5]).
	_add_fence_segment(parent, "FenceNorth", Vector3(-5.65, 0.0, 2.35), Vector3(-1.35, 0.0, 2.35), wood_mat, timber_mat)
	_add_fence_segment(parent, "FenceWest", Vector3(-5.65, 0.0, 2.35), Vector3(-5.65, 0.0, 6.65), wood_mat, timber_mat)
	_add_fence_segment(parent, "FenceSouth", Vector3(-5.65, 0.0, 6.65), Vector3(-1.35, 0.0, 6.65), wood_mat, timber_mat)
	_add_fence_segment(parent, "FenceEastLow", Vector3(-1.35, 0.0, 4.65), Vector3(-1.35, 0.0, 6.65), wood_mat, timber_mat)

	# Carroça de mão e barris junto ao canteiro (referência ref_02).
	var cart: Node3D = Node3D.new()
	cart.name = "FarmCart"
	cart.position = Vector3(-0.7, 0.0, 6.2)
	cart.rotation_degrees = Vector3(0.0, 26.0, 0.0)
	parent.add_child(cart)
	_add_box(cart, "CartBed", Vector3(1.15, 0.14, 0.78), Vector3(0.0, 0.42, 0.0), wood_mat)
	_add_box(cart, "CartSideL", Vector3(1.15, 0.36, 0.09), Vector3(0.0, 0.62, -0.35), timber_mat)
	_add_box(cart, "CartSideR", Vector3(1.15, 0.36, 0.09), Vector3(0.0, 0.62, 0.35), timber_mat)
	_add_cylinder(cart, "WheelL", 0.30, 0.30, 0.08, Vector3(-0.2, 0.30, -0.44), timber_mat, Vector3(90.0, 0.0, 0.0))
	_add_cylinder(cart, "WheelR", 0.30, 0.30, 0.08, Vector3(-0.2, 0.30, 0.44), timber_mat, Vector3(90.0, 0.0, 0.0))
	_build_barrel_cluster(parent, "FarmBarrels", Vector3(-6.2, 0.0, 6.0), wood_mat, iron_mat)


func _build_ruined_forge_site(
	parent: Node3D,
	stone_mat: Material,
	dark_stone_mat: Material,
	timber_mat: Material,
	iron_mat: Material
) -> void:
	# Laje 3x3 em (5..7, -3..-1) -> centro (6.0, 0.0, -2.0). Sem colisor alto para receber construção no #7.
	var site: Node3D = Node3D.new()
	site.name = "ForgeRuins"
	site.position = Vector3(6.0, 0.0, -2.0)
	parent.add_child(site)
	_forge_ruins = site
	_add_box(site, "ForgeSlab", Vector3(3.15, 0.06, 3.15), Vector3(0.0, 0.025, 0.0), dark_stone_mat)
	_add_box(site, "BrokenWallN", Vector3(2.8, 0.65, 0.32), Vector3(0.0, 0.34, -1.42), stone_mat)
	_add_box(site, "BrokenWallE", Vector3(0.32, 0.85, 2.2), Vector3(1.42, 0.44, -0.2), stone_mat)
	_add_box(site, "FallenPost", Vector3(0.18, 0.18, 2.1), Vector3(-0.9, 0.12, 0.1), timber_mat, Vector3(0.0, 28.0, 0.0))
	_add_box(site, "OldAnvilBase", Vector3(0.45, 0.34, 0.35), Vector3(0.3, 0.20, 0.1), iron_mat)


func _add_salvage_pile(parent: Node3D, salvage_id: String, label: String, pos: Vector3) -> void:
	var pile: SalvagePile = SalvagePile.new()
	pile.name = salvage_id
	pile.salvage_id = salvage_id
	pile.pile_label = label
	pile.position = pos
	parent.add_child(pile)
	_salvage_piles[salvage_id] = pile


func _build_northeast_palisade(
	parent: Node3D,
	wood_mat: Material,
	timber_mat: Material,
	iron_mat: Material,
	ember_mat: Material
) -> void:
	# Torre de vigia deslocada para manter defense_perimeter (x in [2..5], z in [-9..-7]) livre para paliçada.
	var tower: StaticBody3D = StaticBody3D.new()
	tower.name = "WatchtowerNE"
	tower.position = Vector3(0.6, 0.0, -9.8)
	tower.collision_layer = 1
	tower.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(2.0, 4.0, 2.0)
	col.shape = shape
	col.position = Vector3(0.0, 2.0, 0.0)
	tower.add_child(col)
	parent.add_child(tower)

	_add_box(tower, "TowerBase", Vector3(1.9, 2.2, 1.9), Vector3(0.0, 1.1, 0.0), wood_mat)
	for px: float in [-0.75, 0.75]:
		for pz: float in [-0.75, 0.75]:
			_add_box(tower, "Post_%d_%d" % [int(px * 10), int(pz * 10)], Vector3(0.18, 1.9, 0.18), Vector3(px, 3.05, pz), timber_mat)
	_add_box(tower, "TowerRoof", Vector3(2.35, 0.22, 2.35), Vector3(0.0, 4.05, 0.0), timber_mat)

	# Trechos laterais intactos da paliçada deixando a brecha (2..5, -9..-7).
	_build_palisade_stakes(parent, "PalisadeWest", Vector3(-3.8, 0.0, -9.4), 8, 0.0, wood_mat)
	_build_palisade_stakes(parent, "PalisadeEast", Vector3(6.2, 0.0, -8.2), 10, -28.0, wood_mat)

	# Braseiro aceso no portão nordeste (ponto quente de referência).
	var brazier: Node3D = Node3D.new()
	brazier.name = "NorthBrazier"
	brazier.position = Vector3(5.2, 0.0, -9.8)
	parent.add_child(brazier)
	_add_cylinder(brazier, "Stand", 0.26, 0.18, 0.80, Vector3(0.0, 0.40, 0.0), iron_mat, Vector3.ZERO)
	_add_box(brazier, "Coals", Vector3(0.32, 0.16, 0.32), Vector3(0.0, 0.84, 0.0), ember_mat)
	_brazier_light = OmniLight3D.new()
	_brazier_light.name = "BrazierLight"
	_brazier_light.position = Vector3(0.0, 1.35, 0.0)
	_brazier_light.light_color = Color("#E86A1C")
	_brazier_light.light_energy = 3.4
	_brazier_light.omni_range = 8.0
	_brazier_light.omni_attenuation = 1.55
	brazier.add_child(_brazier_light)


func _build_visual_survivors(parent: Node3D, iron_mat: Material, wood_mat: Material) -> void:
	# Maren descansando junto ao alpendre da estalagem.
	var maren_root: Node3D = Node3D.new()
	maren_root.name = "MarenVisual"
	maren_root.position = Vector3(-4.0, 0.0, -2.1)
	parent.add_child(maren_root)
	_build_human_npc(maren_root, "MarenMesh", Color("#6B4E3F"), Color("#8F735D"), 1.62, 322)

	# Rurik observando os escombros da forja.
	var rurik: Node3D = Node3D.new()
	rurik.name = "RurikVisual"
	rurik.position = Vector3(2.4, 0.0, -2.4)
	parent.add_child(rurik)
	_rurik_visual = rurik
	var beard_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#6F4D34"), 0.04, 0.92, 331)
	var armor_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4E5558"), 0.05, 0.62, 332)
	armor_mat.metallic = 0.65
	var skin_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9D7E67"), 0.03, 0.85, 333)
	_add_box(rurik, "Body", Vector3(0.54, 0.92, 0.38), Vector3(0.0, 0.46, 0.0), armor_mat)
	_add_box(rurik, "Head", Vector3(0.28, 0.26, 0.26), Vector3(0.0, 1.06, 0.0), skin_mat)
	_add_box(rurik, "Beard", Vector3(0.28, 0.32, 0.16), Vector3(0.0, 0.88, 0.14), beard_mat)
	_add_box(rurik, "AxeShaft", Vector3(0.06, 0.88, 0.06), Vector3(0.36, 0.56, 0.08), wood_mat)
	_add_box(rurik, "AxeHead", Vector3(0.24, 0.22, 0.06), Vector3(0.42, 0.88, 0.08), iron_mat)


func _build_human_npc(
	parent: Node3D,
	node_name: String,
	coat_color: Color,
	accent_color: Color,
	height_m: float,
	seed_val: int
) -> void:
	var n: Node3D = Node3D.new()
	n.name = node_name
	parent.add_child(n)
	var coat_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(coat_color, 0.045, 0.92, seed_val)
	var accent_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(accent_color, 0.04, 0.90, seed_val + 1)
	var skin_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9D7E67"), 0.03, 0.84, seed_val + 2)
	var s: float = height_m / 1.72
	_add_box(n, "Lower", Vector3(0.36, 0.72 * s, 0.28), Vector3(0.0, 0.36 * s, 0.0), coat_mat)
	_add_box(n, "Torso", Vector3(0.40, 0.56 * s, 0.28), Vector3(0.0, 1.00 * s, 0.0), accent_mat)
	_add_box(n, "Head", Vector3(0.22, 0.24 * s, 0.22), Vector3(0.0, 1.46 * s, 0.0), skin_mat)


func _build_barrel_cluster(parent: Node3D, node_name: String, pos: Vector3, wood_mat: Material, iron_mat: Material) -> void:
	var g: Node3D = Node3D.new()
	g.name = node_name
	g.position = pos
	parent.add_child(g)
	for offset: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(0.48, 0.0, 0.16)]:
		_add_cylinder(g, "Barrel", 0.22, 0.20, 0.62, offset + Vector3(0.0, 0.31, 0.0), wood_mat, Vector3.ZERO)
		_add_cylinder(g, "Hoop", 0.23, 0.23, 0.06, offset + Vector3(0.0, 0.45, 0.0), iron_mat, Vector3.ZERO)


func _build_scenic_backdrop(
	parent: Node3D,
	stone_mat: Material,
	dark_stone_mat: Material,
	bark_mat: Material,
	pine_mat: Material
) -> void:
	var crags: Array[Vector3] = [
		Vector3(-9.5, 2.2, -9.8), Vector3(-6.2, 2.8, -11.2), Vector3(-2.5, 2.4, -11.8),
		Vector3(9.8, 1.4, -5.8),
	]
	for i: int in range(crags.size()):
		_add_box(parent, "Cliff_%d" % i, Vector3(3.8, crags[i].y * 2.0, 2.6), crags[i], dark_stone_mat if i % 2 == 0 else stone_mat, Vector3(0.0, float(i) * 17.0, 0.0))

	var pines: Array[Vector3] = [
		Vector3(-10.5, 0.0, -5.5), Vector3(-9.2, 0.0, -1.5), Vector3(-9.5, 0.0, 4.0),
		Vector3(-4.2, 0.0, -9.2), Vector3(8.5, 0.0, -9.5), Vector3(10.8, 0.0, -1.5),
		Vector3(9.5, 0.0, 4.5), Vector3(-7.5, 0.0, 8.8),
	]
	for i: int in range(pines.size()):
		_add_pine_tree(parent, "VillagePine_%d" % i, pines[i], 0.92 + float(i % 2) * 0.14, bark_mat, pine_mat)


func _build_palisade_stakes(parent: Node3D, node_name: String, start_pos: Vector3, count: int, yaw_deg: float, wood_mat: Material) -> void:
	var group: Node3D = Node3D.new()
	group.name = node_name
	group.position = start_pos
	group.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(group)
	for i: int in range(count):
		var h: float = 1.95 + float(i % 3) * 0.14
		_add_cylinder(group, "Stake_%d" % i, 0.05, 0.16, h, Vector3(float(i) * 0.34, h * 0.5, 0.0), wood_mat, Vector3.ZERO)


func _add_fence_segment(
	parent: Node3D,
	node_name: String,
	p1: Vector3,
	p2: Vector3,
	wood_mat: Material,
	timber_mat: Material
) -> void:
	var seg: StaticBody3D = StaticBody3D.new()
	seg.name = node_name
	seg.collision_layer = 1
	seg.collision_mask = 0
	var mid: Vector3 = (p1 + p2) * 0.5
	var dir: Vector3 = p2 - p1
	var length: float = dir.length()
	var yaw: float = atan2(dir.x, dir.z) - PI * 0.5
	seg.position = mid
	seg.rotation.y = yaw
	parent.add_child(seg)

	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(length, 0.85, 0.18)
	col.shape = shape
	col.position = Vector3(0.0, 0.42, 0.0)
	seg.add_child(col)

	var posts: int = maxi(2, int(ceilf(length / 1.4)) + 1)
	for i: int in range(posts):
		var t: float = float(i) / float(posts - 1)
		_add_box(seg, "Post_%d" % i, Vector3(0.11, 0.88, 0.11), Vector3(-length * 0.5 + t * length, 0.44, 0.0), timber_mat)
	_add_box(seg, "RailLow", Vector3(length, 0.08, 0.06), Vector3(0.0, 0.34, 0.0), wood_mat)
	_add_box(seg, "RailHigh", Vector3(length, 0.08, 0.06), Vector3(0.0, 0.68, 0.0), wood_mat)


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


func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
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
