class_name CombatDummy
extends StaticBody3D

## Boneco de treino / alvo de combate para testar hitbox e cálculo de dano (layer 5: hurtboxes).

signal damaged(amount: int, remaining_hp: int)

@export var max_hp: int = 80
@export var defense: float = 10.0

var hp: int = 80
var hit_count: int = 0
var last_damage: int = 0

var _visual: MeshInstance3D = null
var _base_mat: StandardMaterial3D = null
var _flash_timer: float = 0.0
var _recoil_tween: Tween = null


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	hp = max_hp
	if find_children("*", "CollisionShape3D", false, false).is_empty():
		_build_default_geometry()
	else:
		_visual = get_node_or_null("Mesh") as MeshInstance3D
		if _visual != null and _visual.material_override is StandardMaterial3D:
			_base_mat = _visual.material_override as StandardMaterial3D


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _visual != null and _base_mat != null:
			_visual.material_override = _base_mat


func take_damage(amount: int, knockback_dir: Vector3 = Vector3.ZERO, _source: Node = null) -> void:
	hit_count += 1
	last_damage = amount
	hp = maxi(0, hp - amount)
	if _visual != null:
		var flash_mat: StandardMaterial3D = StandardMaterial3D.new()
		flash_mat.albedo_color = Color("#9B4736")
		flash_mat.roughness = 0.78
		_visual.material_override = flash_mat
		_flash_timer = 0.12

		if _recoil_tween != null and _recoil_tween.is_valid():
			_recoil_tween.kill()
		var kb: Vector3 = Vector3(knockback_dir.x, 0.0, knockback_dir.z).normalized()
		if kb.length_squared() < 0.01:
			kb = Vector3(0.0, 0.0, -1.0)
		_visual.position = kb * 0.12
		_recoil_tween = create_tween()
		_recoil_tween.tween_property(_visual, "position", Vector3.ZERO, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	damaged.emit(amount, hp)


func _build_default_geometry() -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.65
	col.shape = shape
	col.position = Vector3(0.0, 0.825, 0.0)
	add_child(col)

	_base_mat = PixelMaterialFactory.create_matte_material(Color("#7C6848"), 0.055, 0.94, 141)
	_visual = MeshInstance3D.new()
	_visual.name = "Mesh"
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.28
	mesh.bottom_radius = 0.34
	mesh.height = 1.55
	mesh.radial_segments = 8
	_visual.mesh = mesh
	_visual.position = Vector3(0.0, 0.775, 0.0)
	_visual.material_override = _base_mat
	add_child(_visual)
