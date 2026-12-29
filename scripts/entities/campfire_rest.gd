class_name CampfireRest
extends InteractableProp

## Fogueira central de Pedravale: avança cultivos regados em 1 estágio,
## restaura Vigor/HP de Alden e executa auto-save atômico em disco.

signal rested(crops_advanced: int, save_error: Error)

@export var heal_amount: int = 25
@export var auto_save_on_rest: bool = true
@export var save_path_override: String = ""

var grid_system: GridSystem = null

var _fire_light: OmniLight3D = null
var _fire_base_energy: float = 4.0


func _ready() -> void:
	prompt_text = "Descansar na Fogueira (Avançar Cultivos e Salvar)"
	super._ready()
	if get_node_or_null("VisualRoot") == null:
		_build_campfire_visual()


func _process(_delta: float) -> void:
	if _fire_light == null:
		return
	var stepped_tick: float = floorf(float(Time.get_ticks_msec()) * 0.01)
	var flicker: float = sin(stepped_tick * 1.9) * 0.22 + sin(stepped_tick * 3.7) * 0.10
	_fire_light.light_energy = _fire_base_energy + flicker


func interact(actor: Node) -> void:
	var advanced: int = 0
	if is_instance_valid(grid_system):
		advanced = grid_system.advance_all_crops_one_stage(true)
		grid_system.sync_crops_to_game_state()

	var max_stam: int = GameState.get_derived_stat("max_stamina")
	GameState.modify_stamina(max_stam)
	if heal_amount > 0:
		GameState.modify_hp(heal_amount)

	var save_err: Error = OK
	if auto_save_on_rest:
		var target_path: String = save_path_override if not save_path_override.is_empty() else GameState.DEFAULT_SAVE_PATH
		save_err = GameState.save_game(target_path)

	interact_count += 1
	rested.emit(advanced, save_err)
	interacted.emit(actor)


func _build_campfire_visual() -> void:
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	add_child(visual)

	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4F5557"), 0.06, 0.92, 650, 32)
	var char_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#26201C"), 0.04, 0.95, 651, 32)
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF9A3C"), Color("#FF7A28"), 3.4)

	# Anel de pedras ao redor da fogueira.
	for i: int in range(8):
		var angle: float = (float(i) / 8.0) * TAU
		var pos: Vector3 = Vector3(cos(angle) * 0.52, 0.11, sin(angle) * 0.52)
		var stone: MeshInstance3D = MeshInstance3D.new()
		stone.name = "RingStone_%d" % i
		var sm: BoxMesh = BoxMesh.new()
		sm.size = Vector3(0.26, 0.22, 0.20)
		stone.mesh = sm
		stone.position = pos
		stone.rotation.y = -angle
		stone.material_override = stone_mat
		visual.add_child(stone)

	# Lenha cruzada e brasas quentes.
	for j: int in range(3):
		var log_mesh: MeshInstance3D = MeshInstance3D.new()
		log_mesh.name = "Log_%d" % j
		var lm: BoxMesh = BoxMesh.new()
		lm.size = Vector3(0.72, 0.11, 0.12)
		log_mesh.mesh = lm
		log_mesh.position = Vector3(0.0, 0.14 + float(j) * 0.03, 0.0)
		log_mesh.rotation_degrees = Vector3(8.0, float(j) * 58.0, 0.0)
		log_mesh.material_override = char_mat
		visual.add_child(log_mesh)

	var coals: MeshInstance3D = MeshInstance3D.new()
	coals.name = "EmberCore"
	var cm: BoxMesh = BoxMesh.new()
	cm.size = Vector3(0.36, 0.20, 0.36)
	coals.mesh = cm
	coals.position = Vector3(0.0, 0.22, 0.0)
	coals.material_override = ember_mat
	visual.add_child(coals)

	var flame_tip: MeshInstance3D = MeshInstance3D.new()
	flame_tip.name = "FlameTip"
	var fm: BoxMesh = BoxMesh.new()
	fm.size = Vector3(0.18, 0.28, 0.18)
	flame_tip.mesh = fm
	flame_tip.position = Vector3(0.0, 0.38, 0.0)
	flame_tip.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	flame_tip.material_override = ember_mat
	visual.add_child(flame_tip)

	_fire_light = OmniLight3D.new()
	_fire_light.name = "CampfireLight"
	_fire_light.position = Vector3(0.0, 1.05, 0.0)
	_fire_light.light_color = Color("#FF9A3C")
	_fire_light.light_energy = _fire_base_energy
	_fire_light.omni_range = 8.5
	_fire_light.omni_attenuation = 1.45
	_fire_light.shadow_enabled = true
	visual.add_child(_fire_light)
