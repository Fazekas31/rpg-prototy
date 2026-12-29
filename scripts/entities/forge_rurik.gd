class_name ForgeRurik
extends Node3D

## Forja de Pedra e Ferro (3x3m) — ref_02_vila_pedravale.jpg.
## Acende luz quente (OmniLight3D com flicker 10 FPS), fumaça da chaminé
## (GPUParticles3D com preprocess = 1.0) e expõe âncora para Rurik junto à bigorna.

var _forge_light: OmniLight3D = null
var _chimney_smoke: GPUParticles3D = null
var _fire_base_energy: float = 4.6


func _ready() -> void:
	if get_node_or_null("VisualRoot") == null:
		_build_forge()


func _process(_delta: float) -> void:
	if _forge_light == null:
		return
	var stepped_tick: float = floorf(float(Time.get_ticks_msec()) * 0.01)
	var flicker: float = sin(stepped_tick * 1.8) * 0.24 + sin(stepped_tick * 3.3) * 0.12
	_forge_light.light_energy = _fire_base_energy + flicker


func is_lit() -> bool:
	return _forge_light != null and _forge_light.visible and _forge_light.light_energy > 0.0


func is_smoke_emitting() -> bool:
	return _chimney_smoke != null and _chimney_smoke.emitting


func get_forge_light() -> OmniLight3D:
	return _forge_light


func get_chimney_smoke() -> GPUParticles3D:
	return _chimney_smoke


func get_rurik_anchor_world_pos() -> Vector3:
	return to_global(Vector3(-0.45, 0.0, 0.45))


func _build_forge() -> void:
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	add_child(visual)

	var slab_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3F4547"), 0.06, 0.92, 701, 64)
	var stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C6364"), 0.065, 0.90, 702, 64)
	var dark_stone_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3B4042"), 0.06, 0.93, 703, 32)
	var timber_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#463628"), 0.055, 0.92, 704, 32)
	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C4834"), 0.06, 0.91, 705, 32)
	var roof_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#695D3E"), 0.075, 0.95, 706, 32)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2D3134"), 0.04, 0.48, 707, 32)
	iron_mat.metallic = 0.80
	var ember_mat: StandardMaterial3D = PixelMaterialFactory.create_emissive_material(Color("#FF9A3C"), Color("#FF7A28"), 3.6)
	var water_mat: StandardMaterial3D = PixelMaterialFactory.create_wet_puddle_material(Color(0.10, 0.14, 0.16, 0.94))

	# Base física da fornalha/parede traseira (layer 1: world), mantendo frente aberta para leitura.
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "HearthBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(1.2, 2.4, 2.6)
	col.shape = shape
	col.position = Vector3(0.85, 1.2, -0.1)
	body.add_child(col)
	visual.add_child(body)

	# Laje de ardósia 3x3m.
	_add_box(visual, "ForgeSlab", Vector3(3.0, 0.12, 3.0), Vector3(0.0, 0.06, 0.0), slab_mat)

	# 4 pilares pesados de carvalho.
	var post_coords: Array[Vector2] = [
		Vector2(-1.28, -1.28), Vector2(1.28, -1.28),
		Vector2(-1.28, 1.28), Vector2(1.28, 1.28),
	]
	for i: int in range(post_coords.size()):
		var p: Vector2 = post_coords[i]
		_add_box(visual, "Post_%d" % i, Vector3(0.18, 2.25, 0.18), Vector3(p.x, 1.18, p.y), timber_mat)

	# Fornalha de pedra e chaminé alta na borda leste/traseira.
	_add_box(visual, "FurnaceBase", Vector3(1.18, 1.15, 2.15), Vector3(0.82, 0.65, -0.18), stone_mat)
	_add_box(visual, "FurnaceHood", Vector3(1.06, 1.25, 1.45), Vector3(0.86, 1.75, -0.25), dark_stone_mat)
	_add_box(visual, "Chimney", Vector3(0.76, 1.65, 0.76), Vector3(0.92, 3.05, -0.25), stone_mat)
	_add_box(visual, "ChimneyCap", Vector3(0.92, 0.16, 0.92), Vector3(0.92, 3.88, -0.25), dark_stone_mat)

	# Abertura da fornalha com brasas incandescentes.
	_add_box(visual, "FireboxFrameTop", Vector3(0.24, 0.18, 0.88), Vector3(0.22, 1.16, -0.15), dark_stone_mat)
	_add_box(visual, "FireboxCoals", Vector3(0.28, 0.44, 0.66), Vector3(0.26, 0.84, -0.15), ember_mat)

	# Bigorna de ferro sobre cepo de madeira + tanque de têmpera + suporte de ferramentas.
	_add_cylinder(visual, "AnvilStump", 0.28, 0.30, 0.48, Vector3(-0.35, 0.34, -0.18), wood_mat)
	_add_box(visual, "AnvilBase", Vector3(0.32, 0.18, 0.24), Vector3(-0.35, 0.65, -0.18), iron_mat)
	_add_box(visual, "AnvilTop", Vector3(0.58, 0.16, 0.24), Vector3(-0.35, 0.80, -0.18), iron_mat)
	_add_box(visual, "QuenchTrough", Vector3(0.82, 0.46, 0.46), Vector3(-0.78, 0.34, -0.96), wood_mat)
	_add_box(visual, "QuenchWater", Vector3(0.68, 0.06, 0.32), Vector3(-0.78, 0.56, -0.96), water_mat)
	_add_box(visual, "ToolRack", Vector3(0.14, 1.15, 0.92), Vector3(-1.18, 0.70, 0.35), timber_mat)
	_add_box(visual, "ToolBar1", Vector3(0.06, 0.78, 0.06), Vector3(-1.08, 0.86, 0.18), iron_mat)
	_add_box(visual, "ToolBar2", Vector3(0.06, 0.64, 0.08), Vector3(-1.08, 0.80, 0.48), iron_mat)

	# Telhado rústico duas águas aberto com vigas expostas para boa leitura isométrica.
	_add_box(visual, "BeamL", Vector3(0.16, 0.16, 2.76), Vector3(-1.28, 2.26, 0.0), timber_mat)
	_add_box(visual, "BeamR", Vector3(0.16, 0.16, 2.76), Vector3(1.28, 2.26, 0.0), timber_mat)
	_add_box(visual, "RoofBack", Vector3(3.12, 0.14, 1.62), Vector3(0.0, 2.58, -0.68), roof_mat, Vector3(-26.0, 0.0, 0.0))
	_add_box(visual, "RoofFrontTrim", Vector3(3.12, 0.12, 0.72), Vector3(0.0, 2.40, 1.02), roof_mat, Vector3(24.0, 0.0, 0.0))
	_add_box(visual, "ExposedRafter1", Vector3(0.10, 0.12, 1.25), Vector3(-0.72, 2.55, 0.52), timber_mat, Vector3(24.0, 0.0, 0.0))
	_add_box(visual, "ExposedRafter2", Vector3(0.10, 0.12, 1.25), Vector3(-0.08, 2.55, 0.52), timber_mat, Vector3(24.0, 0.0, 0.0))
	_add_box(visual, "RoofRidge", Vector3(3.18, 0.16, 0.20), Vector3(0.0, 2.86, 0.0), timber_mat)

	# Luz quente da forja (ponto focal de contraste com o crepúsculo/noite frios).
	_forge_light = OmniLight3D.new()
	_forge_light.name = "ForgeLight"
	_forge_light.position = Vector3(-0.25, 1.38, 0.15)
	_forge_light.light_color = Color("#FF9A3C")
	_forge_light.light_energy = _fire_base_energy
	_forge_light.omni_range = 10.5
	_forge_light.omni_attenuation = 1.45
	_forge_light.shadow_enabled = true
	visual.add_child(_forge_light)

	# Fumaça discreta da chaminé (preprocess = 1.0 para leitura imediata).
	_chimney_smoke = GPUParticles3D.new()
	_chimney_smoke.name = "ChimneySmoke"
	_chimney_smoke.position = Vector3(0.92, 4.02, -0.25)
	_chimney_smoke.amount = 18
	_chimney_smoke.lifetime = 2.6
	_chimney_smoke.preprocess = 1.0
	_chimney_smoke.emitting = true

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.direction = Vector3(0.28, 1.0, -0.15)
	proc_mat.spread = 20.0
	proc_mat.initial_velocity_min = 0.75
	proc_mat.initial_velocity_max = 1.25
	proc_mat.gravity = Vector3(0.08, 0.12, -0.05)
	proc_mat.scale_min = 0.65
	proc_mat.scale_max = 1.45
	proc_mat.color = Color(0.45, 0.48, 0.50, 0.72)
	_chimney_smoke.process_material = proc_mat

	var puff_mesh: BoxMesh = BoxMesh.new()
	puff_mesh.size = Vector3(0.32, 0.28, 0.32)
	var puff_mat: StandardMaterial3D = StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.48, 0.51, 0.53, 0.62)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.roughness = 1.0
	puff_mesh.material = puff_mat
	_chimney_smoke.draw_pass_1 = puff_mesh
	visual.add_child(_chimney_smoke)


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
