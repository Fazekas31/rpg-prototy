class_name CorwinNpc
extends NpcInteractable

## Corwin, o Mago Errante — chega a Pedravale com a forja acesa e após
## a investida noturna repelida, executando corwin_chegada.json junto à fogueira.

signal arrived_at_campfire()

var _walking: bool = false
var _arrived: bool = false
var _walk_target: Vector3 = Vector3.ZERO
var _walk_speed: float = 2.6
var _bob_clock: float = 0.0
var _visual_root: Node3D = null


func _ready() -> void:
	npc_name = "Corwin, Mago Errante"
	dialogue_id = "corwin_chegada"
	required_defeated_encounter = ""
	talk_prompt = "Falar com Corwin junto à fogueira"
	super._ready()
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_build_wizard_visual()


func _physics_process(delta: float) -> void:
	if not _walking:
		return
	var to_target: Vector3 = Vector3(
		_walk_target.x - position.x,
		0.0,
		_walk_target.z - position.z
	)
	var dist: float = to_target.length()
	if dist <= maxf(0.15, _walk_speed * delta):
		snap_to_target()
		return

	var dir: Vector3 = to_target / dist
	position.x += dir.x * _walk_speed * delta
	position.z += dir.z * _walk_speed * delta
	if _visual_root != null:
		_visual_root.rotation.y = atan2(-dir.x, -dir.z)
		_bob_clock += delta
		var stepped_t: float = floorf(_bob_clock * 10.0) / 10.0
		_visual_root.position.y = absf(sin(stepped_t * 7.5)) * 0.05


func start_entrance_walk(from_pos: Vector3, to_pos: Vector3, speed: float = 2.6) -> void:
	position = from_pos
	_walk_target = to_pos
	_walk_speed = maxf(0.5, speed)
	_walking = true
	_arrived = false
	_bob_clock = 0.0


func snap_to_target() -> void:
	position = _walk_target
	_walking = false
	_arrived = true
	if _visual_root != null:
		_visual_root.position.y = 0.0
		# Volta-se para a fogueira central (-1.2, 0, -3.4).
		var to_fire: Vector3 = Vector3(-1.2 - position.x, 0.0, -3.4 - position.z)
		if to_fire.length_squared() > 0.001:
			_visual_root.rotation.y = atan2(-to_fire.x, -to_fire.z)
	arrived_at_campfire.emit()


func is_walking() -> bool:
	return _walking


func has_arrived() -> bool:
	return _arrived


func _build_wizard_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var robe_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#585E61"), 0.05, 0.93, 761, 32)
	var cloak_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#43494C"), 0.05, 0.94, 762, 32)
	var hat_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4B5054"), 0.045, 0.94, 763, 32)
	var beard_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#B5B9BA"), 0.04, 0.92, 764, 32)
	var skin_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9D826E"), 0.03, 0.85, 765, 32)
	var staff_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4E3A28"), 0.045, 0.91, 766, 32)
	var finial_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#D8A666"), Color("#C98A42"), 1.8)

	# Manto cinza longo realista (~1.82m até o topo do chapéu).
	_add_box(_visual_root, "RobeLower", Vector3(0.46, 0.82, 0.36), Vector3(0.0, 0.41, 0.0), robe_mat)
	_add_box(_visual_root, "RobeTorso", Vector3(0.44, 0.56, 0.32), Vector3(0.0, 1.08, 0.0), robe_mat)
	_add_box(_visual_root, "CloakBack", Vector3(0.50, 1.15, 0.14), Vector3(0.0, 0.78, 0.16), cloak_mat)
	_add_box(_visual_root, "Shoulders", Vector3(0.56, 0.18, 0.36), Vector3(0.0, 1.28, 0.0), cloak_mat)
	_add_box(_visual_root, "Head", Vector3(0.22, 0.24, 0.22), Vector3(0.0, 1.48, -0.02), skin_mat)
	_add_box(_visual_root, "Beard", Vector3(0.22, 0.38, 0.14), Vector3(0.0, 1.28, -0.14), beard_mat)

	# Chapéu de viajante gasto (aba + cone).
	_add_cylinder(_visual_root, "HatBrim", 0.36, 0.38, 0.05, Vector3(0.0, 1.60, 0.0), hat_mat)
	_add_cylinder(_visual_root, "HatCone", 0.05, 0.20, 0.44, Vector3(0.0, 1.82, 0.02), hat_mat)

	# Cajado de carvalho (~2.05m) com remate discretamente aquecido.
	_add_cylinder(_visual_root, "Staff", 0.032, 0.040, 2.02, Vector3(-0.36, 1.01, -0.08), staff_mat)
	_add_box(_visual_root, "StaffFinial", Vector3(0.10, 0.12, 0.10), Vector3(-0.36, 2.04, -0.08), finial_mat)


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
