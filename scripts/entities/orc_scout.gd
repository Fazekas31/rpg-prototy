class_name OrcScout
extends CharacterBody3D

## Batedor Orc com IA em camadas (`game-ai`):
## percepção (Blackboard a ~8 Hz) -> decisão (FSM com histerese) -> direção -> animação 10 FPS.

signal damaged(amount: int, remaining_hp: int)
signal defeated(orc: Node)
signal state_changed(old_state: String, new_state: String)

enum State {
	PATROL,
	CHASE,
	TELEGRAPH,
	ATTACK,
	RECOVER,
	STAGGER,
	DEAD,
}

const STATE_NAMES: Dictionary = {
	State.PATROL: "patrol",
	State.CHASE: "chase",
	State.TELEGRAPH: "telegraph",
	State.ATTACK: "attack",
	State.RECOVER: "recover",
	State.STAGGER: "stagger",
	State.DEAD: "dead",
}

@export var max_hp: int = 55
@export var defense: float = 15.0
@export var attack_damage: float = 14.0
@export var patrol_speed: float = 1.9
@export var chase_speed: float = 3.15
@export var gravity: float = 18.0
@export var detect_range: float = 7.2
@export var lose_range: float = 10.5
@export var attack_enter_range: float = 1.75
@export var attack_hit_range: float = 2.0
@export var reaction_delay: float = 0.22
@export var min_state_time: float = 0.35
@export var telegraph_duration: float = 0.38
@export var attack_duration: float = 0.22
@export var recover_duration: float = 0.55
@export var stagger_duration: float = 0.28
@export var stepped_anim_fps: float = 10.0
@export var patrol_points: Array[Vector3] = []

var hp: int = 55

var _state: State = State.PATROL
var _pending_state: int = -1
var _state_time: float = 0.0
var _transition_count: int = 0
var _attack_dealt_this_swing: bool = false

# Blackboard de percepção (atualizado a ~8 Hz).
var _perceive_timer: float = 0.0
var _target: Node3D = null
var _target_dist_sq: float = INF
var _has_target: bool = false
var _last_known_pos: Vector3 = Vector3.ZERO
var _awareness_timer: float = 0.0

var _patrol_index: int = 0
var _facing_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _knockback_velocity: Vector3 = Vector3.ZERO

var _current_anim: String = "idle"
var _anim_clock: float = 0.0
var _skin_mat: StandardMaterial3D = null
var _flash_timer: float = 0.0

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual_rig: Node3D = $VisualRig
@onready var body_pivot: Node3D = $VisualRig/BodyPivot
@onready var leg_left: Node3D = $VisualRig/LegLeft
@onready var leg_right: Node3D = $VisualRig/LegRight
@onready var axe_pivot: Node3D = $VisualRig/AxePivot
@onready var anim_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 7
	hp = max_hp

	_build_visual_placeholder()
	_build_stepped_animations()
	if patrol_points.is_empty():
		patrol_points.append(global_position)
	_change_state(State.PATROL, true)
	_apply_facing(_facing_dir)


func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	_state_time += delta

	if _state == State.DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_gravity(delta)
		move_and_slide()
		_update_stepped_animation(delta)
		return

	_perceive_timer -= delta
	if _perceive_timer <= 0.0:
		_perceive_timer = 0.125
		_perceive()

	_update_decision(delta)
	_flush_pending_state()
	_update_steering(delta)

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, 18.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	_update_stepped_animation(delta)


func get_state_name() -> String:
	return str(STATE_NAMES.get(_state, "patrol"))


func get_state_transition_count() -> int:
	return _transition_count


func is_dead() -> bool:
	return _state == State.DEAD


func force_perceive_now() -> void:
	_perceive()
	_perceive_timer = 0.125


func take_damage(amount: int, knockback_dir: Vector3 = Vector3.ZERO, _source: Node = null) -> void:
	if _state == State.DEAD:
		return
	var safe_dmg: int = maxi(1, amount)
	hp = maxi(0, hp - safe_dmg)
	_trigger_hit_flash()

	var kb: Vector3 = Vector3(knockback_dir.x, 0.0, knockback_dir.z)
	if kb.length_squared() > 0.001:
		_knockback_velocity = kb.normalized() * 4.2

	damaged.emit(safe_dmg, hp)

	if hp <= 0:
		_change_state(State.DEAD)
	else:
		_awareness_timer = reaction_delay
		_change_state(State.STAGGER)


func _perceive() -> void:
	var best_player: Node3D = null
	var best_dist_sq: float = INF
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	for p_node: Node in players:
		if not is_instance_valid(p_node) or not (p_node is Node3D):
			continue
		var p3d: Node3D = p_node as Node3D
		var d_sq: float = global_position.distance_squared_to(p3d.global_position)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_player = p3d

	_target = best_player
	_target_dist_sq = best_dist_sq
	_has_target = best_player != null and GameState.hp > 0
	if _has_target:
		_last_known_pos = _target.global_position


func _update_decision(delta: float) -> void:
	var detect_sq: float = detect_range * detect_range
	var lose_sq: float = lose_range * lose_range
	var atk_enter_sq: float = attack_enter_range * attack_enter_range

	match _state:
		State.PATROL:
			if _has_target and _target_dist_sq <= detect_sq:
				_awareness_timer += delta
				if _awareness_timer >= reaction_delay and _state_time >= min_state_time:
					_queue_state(State.CHASE)
			else:
				_awareness_timer = maxf(0.0, _awareness_timer - delta * 2.0)

		State.CHASE:
			if not _has_target:
				if _state_time >= min_state_time:
					_queue_state(State.PATROL)
			elif _target_dist_sq > lose_sq:
				if _state_time >= min_state_time:
					_awareness_timer = 0.0
					_queue_state(State.PATROL)
			elif _target_dist_sq <= atk_enter_sq and _state_time >= min_state_time:
				_queue_state(State.TELEGRAPH)

		State.TELEGRAPH:
			if _state_time >= telegraph_duration:
				_queue_state(State.ATTACK)

		State.ATTACK:
			if not _attack_dealt_this_swing and _state_time >= 0.08:
				_try_deal_attack_damage()
			if _state_time >= attack_duration:
				_queue_state(State.RECOVER)

		State.RECOVER:
			if _state_time >= recover_duration:
				if _has_target and _target_dist_sq <= lose_sq:
					_queue_state(State.CHASE)
				else:
					_queue_state(State.PATROL)

		State.STAGGER:
			if _state_time >= stagger_duration:
				if _has_target and _target_dist_sq <= lose_sq:
					_queue_state(State.CHASE)
				else:
					_queue_state(State.PATROL)


func _queue_state(next_state: State) -> void:
	if next_state != _state:
		_pending_state = int(next_state)


func _flush_pending_state() -> void:
	if _pending_state < 0:
		return
	var next_state: State = _pending_state as State
	_pending_state = -1
	_change_state(next_state)


func _change_state(next_state: State, is_initial: bool = false) -> void:
	var old_name: String = get_state_name()
	_state = next_state
	_state_time = 0.0
	_anim_clock = 0.0

	if not is_initial:
		_transition_count += 1

	match _state:
		State.ATTACK:
			_attack_dealt_this_swing = false
		State.TELEGRAPH:
			if _has_target and is_instance_valid(_target):
				var to_t: Vector3 = _flat_dir(global_position, _target.global_position)
				if to_t.length_squared() > 0.001:
					_facing_dir = to_t
					_apply_facing(_facing_dir)
		State.DEAD:
			if collision_shape != null:
				collision_shape.set_deferred("disabled", true)
			defeated.emit(self)

	state_changed.emit(old_name, get_state_name())


func _update_steering(delta: float) -> void:
	var desired: Vector3 = Vector3.ZERO
	match _state:
		State.PATROL:
			if not patrol_points.is_empty():
				var wp: Vector3 = patrol_points[_patrol_index]
				var reach: float = maxf(0.45, patrol_speed * delta)
				var to_wp: Vector3 = Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
				if to_wp.length() <= reach:
					_patrol_index = (_patrol_index + 1) % patrol_points.size()
				elif to_wp.length_squared() > 0.001:
					desired = to_wp.normalized() * patrol_speed
		State.CHASE:
			var goal: Vector3 = _last_known_pos
			if _has_target and is_instance_valid(_target):
				goal = _target.global_position
			var to_goal: Vector3 = Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
			if to_goal.length() > 1.1:
				desired = to_goal.normalized() * chase_speed
		_:
			desired = Vector3.ZERO

	velocity.x = desired.x + _knockback_velocity.x
	velocity.z = desired.z + _knockback_velocity.z

	if desired.length_squared() > 0.04:
		_facing_dir = Vector3(desired.x, 0.0, desired.z).normalized()
		_apply_facing(_facing_dir)


func _try_deal_attack_damage() -> void:
	_attack_dealt_this_swing = true
	if not _has_target or not is_instance_valid(_target):
		return
	var d_sq: float = global_position.distance_squared_to(_target.global_position)
	if d_sq > attack_hit_range * attack_hit_range:
		return
	if _target.has_method("take_damage"):
		var dir: Vector3 = _flat_dir(global_position, _target.global_position)
		_target.call("take_damage", attack_damage, dir, self)


func _flat_dir(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var v: Vector3 = Vector3(to_pos.x - from_pos.x, 0.0, to_pos.z - from_pos.z)
	if v.length_squared() < 0.0001:
		return _facing_dir
	return v.normalized()


func _apply_facing(dir: Vector3) -> void:
	if visual_rig != null and dir.length_squared() > 0.001:
		visual_rig.rotation.y = atan2(-dir.x, -dir.z)


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= gravity * delta


func _trigger_hit_flash() -> void:
	_flash_timer = 0.14
	if _skin_mat != null:
		_skin_mat.albedo_color = Color("#9B4736")


func _update_hit_flash(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _skin_mat != null:
			_skin_mat.albedo_color = Color("#FFFFFF")


func _update_stepped_animation(delta: float) -> void:
	var desired: String = "idle"
	match _state:
		State.DEAD:
			desired = "dead"
		State.TELEGRAPH:
			desired = "telegraph"
		State.ATTACK:
			desired = "attack"
		State.PATROL, State.CHASE:
			if Vector2(velocity.x, velocity.z).length() > 0.25:
				desired = "walk"
		_:
			desired = "idle"

	if desired != _current_anim:
		_anim_clock = 0.0
	else:
		_anim_clock += delta
	_apply_stepped_anim(desired, _anim_clock)


func _apply_stepped_anim(anim_name: String, raw_time: float) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	var anim: Animation = anim_player.get_animation(anim_name)
	var length: float = maxf(0.1, anim.length)
	var fps: float = maxf(1.0, stepped_anim_fps)
	var t: float = fposmod(raw_time, length) if anim.loop_mode == Animation.LOOP_LINEAR else clampf(raw_time, 0.0, length)
	var quantized: float = clampf(floorf(t * fps) / fps, 0.0, length)
	if _current_anim != anim_name or anim_player.current_animation != anim_name:
		_current_anim = anim_name
		anim_player.play(anim_name)
		anim_player.speed_scale = 0.0
	anim_player.seek(quantized, true)


func _build_visual_placeholder() -> void:
	if body_pivot.get_child_count() > 0:
		return

	_skin_mat = PixelMaterialFactory.create_matte_material(Color("#4D534D"), 0.05, 0.90, 211)
	var hide_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#3B2E26"), 0.05, 0.92, 212)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2B2F32"), 0.04, 0.48, 213)
	iron_mat.metallic = 0.78
	var wood_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4A3828"), 0.04, 0.88, 214)

	# Pernas robustas.
	_add_box(leg_left, "LegL", Vector3(0.18, 0.72, 0.22), Vector3(0.0, -0.36, 0.0), hide_mat)
	_add_box(leg_right, "LegR", Vector3(0.18, 0.72, 0.22), Vector3(0.0, -0.36, 0.0), hide_mat)

	# Tronco curvado/largo realista (~1.92m total).
	_add_box(body_pivot, "Torso", Vector3(0.56, 0.68, 0.34), Vector3(0.0, 0.34, 0.0), hide_mat)
	_add_box(body_pivot, "PauldronL", Vector3(0.24, 0.22, 0.32), Vector3(-0.34, 0.58, 0.0), iron_mat)
	_add_box(body_pivot, "PauldronR", Vector3(0.22, 0.18, 0.30), Vector3(0.32, 0.56, 0.0), iron_mat)
	_add_box(body_pivot, "Head", Vector3(0.26, 0.28, 0.28), Vector3(0.0, 0.82, -0.06), _skin_mat)
	_add_box(body_pivot, "HelmRim", Vector3(0.30, 0.12, 0.30), Vector3(0.0, 0.92, -0.05), iron_mat)

	# Machadinha de ferro negro na mão direita.
	_add_box(axe_pivot, "Handle", Vector3(0.05, 0.05, 0.78), Vector3(0.0, 0.0, -0.36), wood_mat)
	_add_box(axe_pivot, "Blade", Vector3(0.26, 0.05, 0.24), Vector3(-0.10, 0.0, -0.66), iron_mat)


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


func _build_stepped_animations() -> void:
	if anim_player == null:
		return
	var lib: AnimationLibrary = AnimationLibrary.new()

	var idle_anim: Animation = Animation.new()
	idle_anim.length = 0.8
	idle_anim.loop_mode = Animation.LOOP_LINEAR
	_add_vec_track(idle_anim, "VisualRig/BodyPivot:position", [
		[0.0, Vector3(0.0, 0.72, 0.0)],
		[0.4, Vector3(0.0, 0.76, 0.0)],
		[0.8, Vector3(0.0, 0.72, 0.0)],
	])
	_add_vec_track(idle_anim, "VisualRig/AxePivot:rotation", [
		[0.0, Vector3(-0.2, 0.0, 0.0)],
		[0.8, Vector3(-0.2, 0.0, 0.0)],
	])
	lib.add_animation(&"idle", idle_anim)

	var walk_anim: Animation = Animation.new()
	walk_anim.length = 0.6
	walk_anim.loop_mode = Animation.LOOP_LINEAR
	_add_vec_track(walk_anim, "VisualRig/LegLeft:rotation", [
		[0.0, Vector3(0.42, 0.0, 0.0)],
		[0.3, Vector3(-0.42, 0.0, 0.0)],
		[0.6, Vector3(0.42, 0.0, 0.0)],
	])
	_add_vec_track(walk_anim, "VisualRig/LegRight:rotation", [
		[0.0, Vector3(-0.42, 0.0, 0.0)],
		[0.3, Vector3(0.42, 0.0, 0.0)],
		[0.6, Vector3(-0.42, 0.0, 0.0)],
	])
	_add_vec_track(walk_anim, "VisualRig/BodyPivot:position", [
		[0.0, Vector3(0.0, 0.72, 0.0)],
		[0.3, Vector3(0.0, 0.78, 0.0)],
		[0.6, Vector3(0.0, 0.72, 0.0)],
	])
	lib.add_animation(&"walk", walk_anim)

	var tele_anim: Animation = Animation.new()
	tele_anim.length = 0.4
	tele_anim.loop_mode = Animation.LOOP_NONE
	_add_vec_track(tele_anim, "VisualRig/AxePivot:rotation", [
		[0.0, Vector3(0.0, 0.0, 0.0)],
		[0.2, Vector3(1.15, -0.35, 0.0)],
		[0.4, Vector3(1.25, -0.45, 0.0)],
	])
	lib.add_animation(&"telegraph", tele_anim)

	var atk_anim: Animation = Animation.new()
	atk_anim.length = 0.25
	atk_anim.loop_mode = Animation.LOOP_NONE
	_add_vec_track(atk_anim, "VisualRig/AxePivot:rotation", [
		[0.0, Vector3(1.2, -0.4, 0.0)],
		[0.1, Vector3(-0.75, 0.35, 0.0)],
		[0.25, Vector3(-0.4, 0.15, 0.0)],
	])
	lib.add_animation(&"attack", atk_anim)

	var dead_anim: Animation = Animation.new()
	dead_anim.length = 0.4
	dead_anim.loop_mode = Animation.LOOP_NONE
	_add_vec_track(dead_anim, "VisualRig:rotation", [
		[0.0, Vector3(0.0, 0.0, 0.0)],
		[0.3, Vector3(-1.42, 0.0, 0.0)],
		[0.4, Vector3(-1.42, 0.0, 0.0)],
	])
	_add_vec_track(dead_anim, "VisualRig:position", [
		[0.0, Vector3(0.0, 0.0, 0.0)],
		[0.3, Vector3(0.0, 0.24, 0.0)],
		[0.4, Vector3(0.0, 0.24, 0.0)],
	])
	lib.add_animation(&"dead", dead_anim)

	if anim_player.has_animation_library(&""):
		anim_player.remove_animation_library(&"")
	anim_player.add_animation_library(&"", lib)
	anim_player.speed_scale = 0.0


func _add_vec_track(anim: Animation, path: String, keys: Array) -> void:
	var track_idx: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(track_idx, NodePath(path))
	anim.track_set_interpolation_type(track_idx, Animation.INTERPOLATION_NEAREST)
	for pair_var: Variant in keys:
		var pair: Array = pair_var as Array
		anim.track_insert_key(track_idx, float(pair[0]), pair[1])
