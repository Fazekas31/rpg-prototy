class_name PixelCameraRig
extends Node3D

## Rig de câmera ortográfica isométrica fixa (-35.264°, 45°) com pixel snapping
## no espaço da câmera e suavização exponencial independente da taxa de quadros.

const ISO_PITCH_DEG: float = -35.264
const ISO_YAW_DEG: float = 45.0
const DEFAULT_ORTHO_SIZE: float = 11.5
const DEFAULT_CAMERA_DISTANCE: float = 35.0

@export var ortho_size: float = DEFAULT_ORTHO_SIZE
@export var camera_distance: float = DEFAULT_CAMERA_DISTANCE
@export var follow_rate: float = 8.0
@export var pixel_snapping_enabled: bool = true

var follow_target: Node3D = null
var shake_offset: Vector2 = Vector2.ZERO

var _smooth_focus: Vector3 = Vector3.ZERO
var _viewport_height: int = 360
var _subpixel_offset: Vector2 = Vector2.ZERO

@onready var camera: Camera3D = get_node_or_null("Camera3D") as Camera3D


func _ready() -> void:
	rotation_degrees = Vector3(ISO_PITCH_DEG, ISO_YAW_DEG, 0.0)
	_configure_camera()
	_smooth_focus = global_position
	_apply_snapped_transform()


func _process(delta: float) -> void:
	if is_instance_valid(follow_target):
		step_follow(follow_target.global_position, delta)


func _configure_camera() -> void:
	if camera == null:
		return
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ortho_size
	camera.position = Vector3(0.0, 0.0, camera_distance)
	camera.near = 0.5
	camera.far = 120.0
	camera.current = true


func set_viewport_height(height_px: int) -> void:
	_viewport_height = maxi(1, height_px)
	_apply_snapped_transform()


func set_ortho_size(new_size: float) -> void:
	ortho_size = maxf(1.0, new_size)
	if camera != null:
		camera.size = ortho_size
	_apply_snapped_transform()


func set_follow_target(target: Node3D, snap_immediately: bool = true) -> void:
	follow_target = target
	if is_instance_valid(target) and snap_immediately:
		set_focus_position(target.global_position, true)


func set_focus_position(world_pos: Vector3, snap_immediately: bool = true) -> void:
	_smooth_focus = world_pos
	if snap_immediately:
		_apply_snapped_transform()


func get_focus_position() -> Vector3:
	return _smooth_focus


func get_subpixel_offset() -> Vector2:
	return _subpixel_offset


func get_texel_world_size() -> float:
	return ortho_size / float(maxi(1, _viewport_height))


func step_follow(target_pos: Vector3, delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	var t: float = 1.0 - exp(-follow_rate * dt)
	_smooth_focus = _smooth_focus.lerp(target_pos, t)
	_apply_snapped_transform()


func get_camera() -> Camera3D:
	return camera


func get_isometric_move_direction(input_2d: Vector2) -> Vector3:
	if input_2d.length_squared() < 0.0001:
		return Vector3.ZERO
	var rig_basis: Basis = _get_reference_basis()
	var right_xz: Vector3 = Vector3(rig_basis.x.x, 0.0, rig_basis.x.z).normalized()
	var forward_xz: Vector3 = Vector3(-rig_basis.z.x, 0.0, -rig_basis.z.z).normalized()
	# input_2d.y negativo (W / cima) avança para dentro da cena (-Z da câmera).
	var dir: Vector3 = right_xz * input_2d.x + forward_xz * (-input_2d.y)
	if dir.length_squared() < 0.0001:
		return Vector3.ZERO
	return dir.normalized()


func _apply_snapped_transform() -> void:
	var rig_basis: Basis = _get_reference_basis()
	var right: Vector3 = rig_basis.x
	var up: Vector3 = rig_basis.y
	var depth_axis: Vector3 = rig_basis.z

	var proj_x: float = _smooth_focus.dot(right)
	var proj_y: float = _smooth_focus.dot(up)
	var proj_z: float = _smooth_focus.dot(depth_axis)

	var final_x: float = proj_x
	var final_y: float = proj_y
	if pixel_snapping_enabled:
		var texel: float = get_texel_world_size()
		final_x = roundf(proj_x / texel) * texel
		final_y = roundf(proj_y / texel) * texel
		_subpixel_offset = Vector2(proj_x - final_x, proj_y - final_y)
	else:
		_subpixel_offset = Vector2.ZERO

	var snapped_world: Vector3 = (
		right * (final_x + shake_offset.x)
		+ up * (final_y + shake_offset.y)
		+ depth_axis * proj_z
	)
	if is_inside_tree():
		global_position = snapped_world
	else:
		position = snapped_world


func _get_reference_basis() -> Basis:
	if is_inside_tree():
		return global_transform.basis
	return Basis.from_euler(Vector3(deg_to_rad(ISO_PITCH_DEG), deg_to_rad(ISO_YAW_DEG), 0.0))
