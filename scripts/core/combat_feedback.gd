class_name CombatFeedback
extends Node

## Gerenciador único de feedback de impacto (`game-feel`):
## trauma screen shake em tempo real (sobrevive a slow motion) e hit-stop
## seguro para golpes sobrepostos, sempre restaurando Engine.time_scale.

@export_range(0.0, 1.0, 0.05) var shake_strength: float = 0.7
@export var max_shake_offset: Vector2 = Vector2(0.18, 0.14)
@export_range(0.1, 10.0, 0.1) var trauma_decay: float = 2.4
@export var hit_stop_enabled: bool = true

var camera_rig: PixelCameraRig = null

var _trauma: float = 0.0
var _phase: float = 0.0
var _last_tick_usec: int = 0
var _hit_stop_until_usec: int = 0
var _pre_hit_stop_scale: float = 1.0


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _hit_stop_until_usec > 0 and now >= _hit_stop_until_usec:
		_restore_time_scale()

	if _trauma <= 0.0:
		if camera_rig != null:
			camera_rig.shake_offset = Vector2.ZERO
		return

	var dt: float = maxf(0.0, float(now - _last_tick_usec) / 1_000_000.0)
	_last_tick_usec = now
	_advance_trauma(dt)


func _exit_tree() -> void:
	_restore_time_scale()
	_trauma = 0.0
	if is_instance_valid(camera_rig):
		camera_rig.shake_offset = Vector2.ZERO


func trigger_feedback(tier: String) -> void:
	match tier:
		"small":
			add_trauma(0.14)
		"medium":
			add_trauma(0.36)
			hit_stop(0.045, 0.08)
		"large":
			add_trauma(0.78)
			hit_stop(0.10, 0.05)


func add_trauma(amount: float) -> void:
	if amount <= 0.0:
		return
	if _trauma <= 0.0:
		_last_tick_usec = Time.get_ticks_usec()
	_trauma = minf(_trauma + amount, 1.0)


func hit_stop(duration: float = 0.045, slow_scale: float = 0.08) -> void:
	if not hit_stop_enabled or duration <= 0.0 or not is_inside_tree():
		return
	var now: int = Time.get_ticks_usec()
	if _hit_stop_until_usec == 0:
		_pre_hit_stop_scale = Engine.time_scale
	var deadline: int = now + ceili(duration * 1_000_000.0)
	_hit_stop_until_usec = maxi(_hit_stop_until_usec, deadline)
	Engine.time_scale = minf(Engine.time_scale, maxf(slow_scale, 0.01))


func get_trauma() -> float:
	return _trauma


func is_hit_stop_active() -> bool:
	return _hit_stop_until_usec > 0


func step_realtime_for_test(elapsed_sec: float) -> void:
	var dt: float = maxf(0.0, elapsed_sec)
	if _hit_stop_until_usec > 0:
		_hit_stop_until_usec -= roundi(dt * 1_000_000.0)
		if _hit_stop_until_usec <= Time.get_ticks_usec():
			_restore_time_scale()
	if _trauma > 0.0:
		_advance_trauma(dt)


func _advance_trauma(dt: float) -> void:
	_trauma = maxf(_trauma - trauma_decay * dt, 0.0)
	if _trauma <= 0.0:
		if is_instance_valid(camera_rig):
			camera_rig.shake_offset = Vector2.ZERO
		return
	_phase += dt * 30.0
	var mag: float = _trauma * _trauma * shake_strength
	var offset: Vector2 = Vector2(
		sin(_phase * 1.7) * max_shake_offset.x * mag,
		sin(_phase * 2.3) * max_shake_offset.y * mag
	)
	if is_instance_valid(camera_rig):
		camera_rig.shake_offset = offset


func _restore_time_scale() -> void:
	if _hit_stop_until_usec > 0:
		Engine.time_scale = _pre_hit_stop_scale
		_hit_stop_until_usec = 0
