class_name PalisadeWall
extends StaticBody3D

## Paliçada Defensiva (2x1m) construível no perímetro nordeste de Pedravale.
## Bloqueia fisicamente Alden e inimigos (layer 1: world).

var _collider: CollisionShape3D = null


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collider == null:
		_collider = CollisionShape3D.new()
		_collider.name = "CollisionShape3D"
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = Vector3(2.0, 2.2, 0.85)
		_collider.shape = shape
		_collider.position = Vector3(0.0, 1.1, 0.0)
		add_child(_collider)
	if get_node_or_null("VisualRoot") == null:
		_build_palisade_visual()


func blocks_enemies() -> bool:
	return (collision_layer & 1) != 0 and _collider != null and not _collider.disabled


func _build_palisade_visual() -> void:
	var visual: Node3D = Node3D.new()
	visual.name = "VisualRoot"
	add_child(visual)

	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#5C4834"), 0.06, 0.92, 740, 32)
	var timber_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#463628"), 0.055, 0.94, 741, 32)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2D3134"), 0.04, 0.55, 742, 32)
	iron_mat.metallic = 0.72

	var count: int = 7
	for i: int in range(count):
		var t: float = float(i) / float(count - 1)
		var x: float = lerpf(-0.84, 0.84, t)
		var h: float = 1.95 + float(i % 3) * 0.13
		var stake: MeshInstance3D = MeshInstance3D.new()
		stake.name = "Stake_%d" % i
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.045
		cm.bottom_radius = 0.145
		cm.height = h
		cm.radial_segments = 8
		stake.mesh = cm
		stake.position = Vector3(x, h * 0.5, 0.0)
		stake.material_override = wood_mat if i % 2 == 0 else timber_mat
		visual.add_child(stake)

	for by: float in [0.58, 1.28]:
		var beam: MeshInstance3D = MeshInstance3D.new()
		beam.name = "Crossbeam_%d" % int(by * 100.0)
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.98, 0.14, 0.36)
		beam.mesh = bm
		beam.position = Vector3(0.0, by, 0.0)
		beam.material_override = timber_mat
		visual.add_child(beam)

	for sx: float in [-0.72, 0.72]:
		var band: MeshInstance3D = MeshInstance3D.new()
		band.name = "IronBand_%d" % int(sx * 100.0)
		var im: BoxMesh = BoxMesh.new()
		im.size = Vector3(0.10, 0.90, 0.40)
		band.mesh = im
		band.position = Vector3(sx, 0.93, 0.0)
		band.material_override = iron_mat
		visual.add_child(band)
