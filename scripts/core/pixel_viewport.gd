class_name PixelViewport
extends Control

## Módulo reutilizável 3D-para-Pixel realista:
## SubViewport em baixa resolução (640x360 padrão, 480x270 alternável),
## filtro Nearest, câmera ortográfica com pixel snapping, iluminação fria nublada,
## partículas de chuva fina e shader de color grading + Bayer (zero outlines).

signal resolution_changed(new_resolution: Vector2i)
signal atmosphere_applied(atmosphere_id: String)

const PRESET_STANDARD: Vector2i = Vector2i(640, 360)
const PRESET_CHUNKY: Vector2i = Vector2i(480, 270)

const ATMOSPHERE_PRESETS: Dictionary = {
	"rainy_dusk": {
		"sun_color": Color(0.62, 0.70, 0.78),
		"sun_energy": 0.95,
		"sun_rotation_deg": Vector3(-48.0, -32.0, 0.0),
		"ambient_color": Color(0.28, 0.33, 0.38),
		"ambient_energy": 0.58,
		"bg_color": Color(0.11, 0.13, 0.15),
		"fog_color": Color(0.19, 0.22, 0.25),
		"fog_density": 0.016,
		"rain_enabled": true,
	},
	"dusk_hub": {
		"sun_color": Color(0.68, 0.72, 0.79),
		"sun_energy": 0.85,
		"sun_rotation_deg": Vector3(-42.0, -40.0, 0.0),
		"ambient_color": Color(0.27, 0.30, 0.35),
		"ambient_energy": 0.52,
		"bg_color": Color(0.10, 0.12, 0.14),
		"fog_color": Color(0.18, 0.20, 0.23),
		"fog_density": 0.013,
		"rain_enabled": false,
	},
	"night_raid": {
		"sun_color": Color(0.38, 0.46, 0.62),
		"sun_energy": 0.45,
		"sun_rotation_deg": Vector3(-55.0, 125.0, 0.0),
		"ambient_color": Color(0.15, 0.18, 0.24),
		"ambient_energy": 0.34,
		"bg_color": Color(0.05, 0.06, 0.09),
		"fog_color": Color(0.09, 0.11, 0.15),
		"fog_density": 0.021,
		"rain_enabled": true,
	},
	"campfire_climax": {
		"sun_color": Color(0.48, 0.53, 0.65),
		"sun_energy": 0.52,
		"sun_rotation_deg": Vector3(-50.0, 140.0, 0.0),
		"ambient_color": Color(0.20, 0.22, 0.27),
		"ambient_energy": 0.42,
		"bg_color": Color(0.07, 0.08, 0.10),
		"fog_color": Color(0.13, 0.14, 0.17),
		"fog_density": 0.014,
		"rain_enabled": false,
	},
}

@export var pixel_resolution: Vector2i = PRESET_STANDARD
@export var initial_atmosphere: String = "rainy_dusk"

var _current_atmosphere: String = "rainy_dusk"
var _game_state: Node = null

@onready var pixel_display: TextureRect = $PixelDisplay
@onready var sub_viewport: SubViewport = $SubViewport
@onready var world_environment: WorldEnvironment = $SubViewport/WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SubViewport/SunLight
@onready var camera_rig: PixelCameraRig = $SubViewport/CameraRig
@onready var rain_particles: GPUParticles3D = $SubViewport/RainParticles
@onready var world_root: Node3D = $SubViewport/WorldRoot


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Control = get_node_or_null("LetterboxBg") as Control
	if bg != null:
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pixel_display.mouse_filter = Control.MOUSE_FILTER_IGNORE

	sub_viewport.handle_input_locally = true
	sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	pixel_display.texture = sub_viewport.get_texture()
	pixel_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	set_pixel_resolution(pixel_resolution)
	apply_atmosphere(initial_atmosphere)

	_game_state = get_tree().root.get_node_or_null("GameState")
	if _game_state != null and _game_state.has_signal("atmosphere_changed"):
		if not _game_state.is_connected("atmosphere_changed", _on_game_state_atmosphere_changed):
			_game_state.connect("atmosphere_changed", _on_game_state_atmosphere_changed)


func _unhandled_input(event: InputEvent) -> void:
	if sub_viewport == null or event == null:
		return
	var forwarded: InputEvent = event
	if event is InputEventMouse:
		var mouse_ev: InputEventMouse = event.duplicate() as InputEventMouse
		var remapped: Vector2 = screen_to_viewport_pos((event as InputEventMouse).position)
		mouse_ev.position = remapped
		mouse_ev.global_position = remapped
		forwarded = mouse_ev
	sub_viewport.push_input(forwarded, true)
	if sub_viewport.is_input_handled():
		var root_vp: Viewport = get_viewport()
		if root_vp != null:
			root_vp.set_input_as_handled()


func get_mouse_screen_position() -> Vector2:
	var vp: Viewport = get_viewport()
	return vp.get_mouse_position() if vp != null else Vector2.ZERO


func _exit_tree() -> void:
	if is_instance_valid(_game_state) and _game_state.is_connected("atmosphere_changed", _on_game_state_atmosphere_changed):
		_game_state.disconnect("atmosphere_changed", _on_game_state_atmosphere_changed)


func _process(_delta: float) -> void:
	if rain_particles != null and camera_rig != null:
		rain_particles.global_position = camera_rig.global_position + Vector3(0.0, 9.0, 0.0)


func set_pixel_resolution(res: Vector2i) -> void:
	var safe_res: Vector2i = Vector2i(maxi(160, res.x), maxi(90, res.y))
	pixel_resolution = safe_res
	if sub_viewport != null:
		sub_viewport.size = safe_res
	if camera_rig != null:
		camera_rig.set_viewport_height(safe_res.y)
	if pixel_display != null and pixel_display.material is ShaderMaterial:
		var sm: ShaderMaterial = pixel_display.material as ShaderMaterial
		sm.set_shader_parameter("pixel_resolution", Vector2(float(safe_res.x), float(safe_res.y)))
	resolution_changed.emit(safe_res)


func set_resolution_preset(preset_name: String) -> bool:
	match preset_name:
		"640x360":
			set_pixel_resolution(PRESET_STANDARD)
			return true
		"480x270":
			set_pixel_resolution(PRESET_CHUNKY)
			return true
		_:
			return false


func get_pixel_resolution() -> Vector2i:
	return pixel_resolution


func get_current_atmosphere() -> String:
	return _current_atmosphere


func apply_atmosphere(atmosphere_id: String) -> bool:
	if not ATMOSPHERE_PRESETS.has(atmosphere_id):
		return false
	var cfg: Dictionary = ATMOSPHERE_PRESETS[atmosphere_id] as Dictionary
	_current_atmosphere = atmosphere_id

	if sun_light != null:
		sun_light.light_color = cfg["sun_color"] as Color
		sun_light.light_energy = float(cfg["sun_energy"])
		sun_light.rotation_degrees = cfg["sun_rotation_deg"] as Vector3

	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.background_color = cfg["bg_color"] as Color
		env.ambient_light_color = cfg["ambient_color"] as Color
		env.ambient_light_energy = float(cfg["ambient_energy"])
		env.fog_light_color = cfg["fog_color"] as Color
		env.fog_density = float(cfg["fog_density"])

	set_rain_enabled(bool(cfg["rain_enabled"]))
	atmosphere_applied.emit(atmosphere_id)
	return true


func set_rain_enabled(enabled: bool) -> void:
	if rain_particles != null:
		rain_particles.emitting = enabled
		rain_particles.visible = enabled


func mount_world(world_node: Node3D) -> void:
	if world_root == null or world_node == null:
		return
	for child: Node in world_root.get_children():
		world_root.remove_child(child)
		child.queue_free()
	world_root.add_child(world_node)


func get_world_root() -> Node3D:
	return world_root


func get_camera_rig() -> PixelCameraRig:
	return camera_rig


func get_camera() -> Camera3D:
	return camera_rig.get_camera() if camera_rig != null else null


func screen_to_viewport_pos(screen_pos: Vector2) -> Vector2:
	if pixel_display == null:
		return screen_pos
	var display_size: Vector2 = pixel_display.size
	if display_size.x <= 0.0 or display_size.y <= 0.0:
		return Vector2(float(pixel_resolution.x) * 0.5, float(pixel_resolution.y) * 0.5)

	var local_pos: Vector2 = screen_pos - pixel_display.global_position
	var tex_aspect: float = float(pixel_resolution.x) / float(maxi(1, pixel_resolution.y))
	var rect_aspect: float = display_size.x / display_size.y

	var draw_size: Vector2 = display_size
	var draw_offset: Vector2 = Vector2.ZERO
	if rect_aspect > tex_aspect:
		draw_size.x = display_size.y * tex_aspect
		draw_offset.x = (display_size.x - draw_size.x) * 0.5
	else:
		draw_size.y = display_size.x / tex_aspect
		draw_offset.y = (display_size.y - draw_size.y) * 0.5

	var uv: Vector2 = (local_pos - draw_offset) / draw_size
	var clamped_uv: Vector2 = Vector2(clampf(uv.x, 0.0, 1.0), clampf(uv.y, 0.0, 1.0))
	return Vector2(clamped_uv.x * float(pixel_resolution.x), clamped_uv.y * float(pixel_resolution.y))


func raycast_ground_plane(screen_pos: Vector2, ground_y: float = 0.0) -> Dictionary:
	var cam: Camera3D = get_camera()
	if cam == null:
		return { "hit": false, "position": Vector3.ZERO }
	var vp_pos: Vector2 = screen_to_viewport_pos(screen_pos)
	var origin: Vector3 = cam.project_ray_origin(vp_pos)
	var dir: Vector3 = cam.project_ray_normal(vp_pos)
	if absf(dir.y) < 0.0001:
		return { "hit": false, "position": Vector3.ZERO }
	var t: float = (ground_y - origin.y) / dir.y
	if t < 0.0:
		return { "hit": false, "position": Vector3.ZERO }
	return { "hit": true, "position": origin + dir * t }


func _on_game_state_atmosphere_changed(atmosphere_id: String) -> void:
	apply_atmosphere(atmosphere_id)
