extends Node

## Cena de demonstração do pipeline visual 3D-para-Pixel realista (Ticket #3).
## Monta um pequeno trecho lamacento com ruína de pedra, poça reflexiva e placeholder
## realista de Alden com lampião quente, inspirado em docs/references/ref_01_estrada_ruinas.jpg.

const ATMOSPHERE_ORDER: Array[String] = [
	"rainy_dusk",
	"dusk_hub",
	"night_raid",
	"campfire_climax",
]

var _atmo_index: int = 0
var _using_chunky: bool = false

@onready var pixel_viewport: PixelViewport = $PixelViewport
@onready var info_label: Label = $Overlay/InfoLabel


func _ready() -> void:
	var diorama: Node3D = _build_reference_diorama()
	pixel_viewport.mount_world(diorama)
	pixel_viewport.get_camera_rig().set_focus_position(Vector3(0.0, 0.7, 0.0), true)
	_update_label()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_F1:
		_using_chunky = not _using_chunky
		pixel_viewport.set_resolution_preset("480x270" if _using_chunky else "640x360")
		_update_label()
	elif key_event.physical_keycode == KEY_F2:
		_atmo_index = (_atmo_index + 1) % ATMOSPHERE_ORDER.size()
		pixel_viewport.apply_atmosphere(ATMOSPHERE_ORDER[_atmo_index])
		_update_label()


func _update_label() -> void:
	if info_label == null:
		return
	var res: Vector2i = pixel_viewport.get_pixel_resolution()
	var atmo: String = pixel_viewport.get_current_atmosphere()
	info_label.text = "A Estrada de Pedravale | %dx%d Nearest | %s | F1: Resolucao  F2: Clima" % [
		res.x,
		res.y,
		atmo,
	]


func _build_reference_diorama() -> Node3D:
	var root_node: Node3D = Node3D.new()
	root_node.name = "ShowcaseDiorama"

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
	var cloak_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#48523A"), 0.04, 0.90, 77)
	var leather_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4C3828"), 0.04, 0.85, 88)
	var steel_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9AA4AC"), 0.04, 0.35, 99)
	steel_mat.metallic = 0.82
	var puddle_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.15, 0.18, 0.20, 0.90))
	var lantern_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(
		Color("#FFBE6B"),
		Color("#FF9A3C"),
		3.2
	)
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(
		Color("#FF7A28"),
		Color("#E86A1C"),
		2.8
	)

	# Solo lamacento + margens de musgo dessaturado.
	_add_box(root_node, "MudGround", Vector3(22.0, 0.4, 22.0), Vector3(0.0, -0.2, 0.0), mud_mat)
	_add_box(root_node, "MossLeft", Vector3(6.0, 0.12, 18.0), Vector3(-7.0, 0.02, 0.0), moss_mat)
	_add_box(root_node, "MossRight", Vector3(5.0, 0.12, 18.0), Vector3(7.2, 0.02, -1.0), moss_mat)

	# Lajes de pedra gasta ao longo da estrada e diante da ruina.
	var cobble_coords: Array[Vector3] = [
		Vector3(-1.2, 0.025, 2.6), Vector3(-0.1, 0.025, 2.4), Vector3(0.9, 0.025, 2.5),
		Vector3(-0.8, 0.025, 1.4), Vector3(0.2, 0.025, 1.3), Vector3(1.2, 0.025, 1.5),
		Vector3(-0.4, 0.025, 0.3), Vector3(0.7, 0.025, 0.2), Vector3(1.6, 0.025, -0.8),
		Vector3(0.4, 0.025, -1.1), Vector3(-0.6, 0.025, -1.2), Vector3(2.2, 0.025, -1.9),
	]
	for idx: int in range(cobble_coords.size()):
		_add_box(
			root_node,
			"Cobble_%d" % idx,
			Vector3(0.86, 0.05, 0.72),
			cobble_coords[idx],
			stone_mat if idx % 2 == 0 else dark_stone_mat
		)

	# Poca d'agua reflexiva perto de Alden (reflete o brilho ambar do lampiao).
	_add_box(root_node, "WetPuddle", Vector3(2.6, 0.02, 1.9), Vector3(-0.3, 0.015, 1.8), puddle_mat)

	# Ruina de pedra antiga ao fundo (referencia ref_01_estrada_ruinas.jpg).
	_add_box(root_node, "RuinStep1", Vector3(5.6, 0.24, 1.2), Vector3(1.8, 0.12, -2.2), dark_stone_mat)
	_add_box(root_node, "RuinStep2", Vector3(4.8, 0.48, 1.0), Vector3(1.8, 0.24, -3.1), stone_mat)
	_add_box(root_node, "RuinPillarL", Vector3(0.85, 3.2, 0.85), Vector3(-0.1, 1.6, -3.5), stone_mat)
	_add_box(root_node, "RuinPillarR", Vector3(0.85, 3.2, 0.85), Vector3(3.7, 1.6, -3.5), stone_mat)
	_add_box(root_node, "RuinLintel", Vector3(4.8, 0.7, 1.05), Vector3(1.8, 3.45, -3.5), dark_stone_mat)
	_add_box(root_node, "RuinBackWall", Vector3(3.2, 2.7, 0.3), Vector3(1.8, 1.35, -4.1), dark_stone_mat)

	# Pinheiros/arvores sombrias para leitura realista de escala.
	var tree_spots: Array[Vector3] = [
		Vector3(-4.8, 0.0, -3.2),
		Vector3(-5.6, 0.0, 1.8),
		Vector3(5.6, 0.0, -2.6),
		Vector3(5.2, 0.0, 2.2),
	]
	for i: int in range(tree_spots.size()):
		var pos: Vector3 = tree_spots[i]
		_add_cylinder(root_node, "TreeTrunk_%d" % i, 0.22, 0.30, 3.2, pos + Vector3(0.0, 1.6, 0.0), bark_mat)
		_add_cone(root_node, "TreeCanopyLow_%d" % i, 1.55, 2.8, pos + Vector3(0.0, 3.1, 0.0), pine_mat)
		_add_cone(root_node, "TreeCanopyTop_%d" % i, 1.05, 2.2, pos + Vector3(0.0, 4.7, 0.0), pine_mat)

	# Placeholder realista de Alden (~1.75m: pequeno diante das arvores e da ruina).
	var alden: Node3D = Node3D.new()
	alden.name = "AldenPlaceholder"
	alden.position = Vector3(-0.7, 0.0, 1.1)
	alden.rotation_degrees = Vector3(0.0, -135.0, 0.0)
	root_node.add_child(alden)

	_add_box(alden, "Boots", Vector3(0.32, 0.42, 0.24), Vector3(0.0, 0.21, 0.0), leather_mat)
	_add_box(alden, "CloakBody", Vector3(0.46, 0.92, 0.32), Vector3(0.0, 0.88, 0.0), cloak_mat)
	_add_box(alden, "Shoulders", Vector3(0.56, 0.24, 0.36), Vector3(0.0, 1.32, 0.0), cloak_mat)
	_add_box(alden, "Hood", Vector3(0.30, 0.30, 0.30), Vector3(0.0, 1.58, 0.02), cloak_mat)
	_add_box(alden, "Longsword", Vector3(0.05, 0.04, 1.05), Vector3(0.34, 0.92, -0.45), steel_mat)
	_add_box(alden, "LanternCore", Vector3(0.14, 0.20, 0.14), Vector3(-0.38, 1.08, -0.32), lantern_mat)

	var lantern_light: OmniLight3D = OmniLight3D.new()
	lantern_light.name = "LanternLight"
	lantern_light.position = Vector3(-0.44, 1.32, -0.38)
	lantern_light.light_color = Color("#FF9A3C")
	lantern_light.light_energy = 3.6
	lantern_light.omni_range = 7.2
	lantern_light.omni_attenuation = 1.6
	lantern_light.shadow_enabled = true
	alden.add_child(lantern_light)

	# Braseiro quente junto ao arco da ruina.
	_add_cylinder(root_node, "BrazierStand", 0.28, 0.18, 0.72, Vector3(0.1, 0.36, -2.1), dark_stone_mat)
	_add_box(root_node, "BrazierCoals", Vector3(0.34, 0.14, 0.34), Vector3(0.1, 0.76, -2.1), ember_mat)
	var brazier_light: OmniLight3D = OmniLight3D.new()
	brazier_light.name = "BrazierLight"
	brazier_light.position = Vector3(0.1, 1.05, -2.1)
	brazier_light.light_color = Color("#E86A1C")
	brazier_light.light_energy = 2.8
	brazier_light.omni_range = 6.5
	brazier_light.omni_attenuation = 1.7
	root_node.add_child(brazier_light)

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


func _add_cone(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	return _add_cylinder(parent, node_name, 0.08, radius, height, pos, mat)
