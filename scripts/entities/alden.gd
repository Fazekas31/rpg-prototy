class_name AldenController
extends CharacterBody3D

## Controlador jogável de Alden (Ticket #4):
## movimento isométrico em 8 direções, colisão 3D, lampião quente alternável,
## ataque corpo a corpo direcional, esquiva com i-frames e Vigor, sensor de
## interação e animações 3D travadas em 10 FPS (stepped).

signal attack_started(direction: Vector3)
signal attack_landed(target: Node, damage: int, world_position: Vector3)
signal dodge_started(direction: Vector3)
signal lantern_toggled(is_lit: bool)
signal interactable_changed(prompt_label: String, target: Node)
signal damaged(amount: int, remaining_hp: int)
signal died()

enum AttackState {
	NONE,
	WINDUP,
	ACTIVE,
	RECOVERY,
}

@export var move_speed: float = 4.4
@export var gravity: float = 18.0
@export var attack_stamina_cost: int = 12
@export var attack_windup: float = 0.08
@export var attack_active_duration: float = 0.14
@export var attack_cooldown: float = 0.42
@export var dodge_stamina_cost: int = 24
@export var dodge_speed: float = 9.5
@export var dodge_duration: float = 0.22
@export var dodge_cooldown: float = 0.45
@export var stamina_regen_delay: float = 0.65
@export var stamina_regen_rate: float = 22.0
@export var stepped_anim_fps: float = 10.0

var pixel_viewport: PixelViewport = null
var combat_feedback: CombatFeedback = null
var input_enabled: bool = true
var allow_combat_actions: bool = true

var _facing_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _test_move_input: Vector2 = Vector2.ZERO
var _use_test_input: bool = false
var _has_mouse_moved: bool = false
var _is_dead: bool = false

var _attack_state: AttackState = AttackState.NONE
var _attack_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _hit_instance_ids: Dictionary = {}

var _dodge_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _knockback_velocity: Vector3 = Vector3.ZERO

var _stamina_regen_wait: float = 0.0
var _stamina_regen_accum: float = 0.0

var _current_interactable: Node = null
var _current_prompt: String = ""

var _current_anim: String = "idle"
var _anim_clock: float = 0.0
var _last_quantized_anim_time: float = 0.0
var _lantern_core_mat: StandardMaterial3D = null
var _lantern_base_energy: float = 3.6

@onready var visual_rig: Node3D = $VisualRig
@onready var body_pivot: Node3D = $VisualRig/BodyPivot
@onready var leg_left: Node3D = $VisualRig/LegLeft
@onready var leg_right: Node3D = $VisualRig/LegRight
@onready var sword_pivot: Node3D = $VisualRig/SwordPivot
@onready var lantern_pivot: Node3D = $VisualRig/LanternPivot
@onready var lantern_light: OmniLight3D = $VisualRig/LanternPivot/LanternLight
@onready var attack_hitbox: Area3D = $VisualRig/AttackHitbox
@onready var interact_sensor: Area3D = $InteractSensor
@onready var anim_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 5
	attack_hitbox.collision_layer = 0
	attack_hitbox.collision_mask = 20
	attack_hitbox.monitoring = true
	interact_sensor.collision_layer = 0
	interact_sensor.collision_mask = 8
	interact_sensor.monitoring = true

	_build_visual_placeholder()
	_build_stepped_animations()
	_apply_facing(_facing_dir)
	set_lantern_lit(GameState.lantern_lit, false)
	_apply_stepped_anim("idle", 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_has_mouse_moved = true


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or _is_dead:
		return
	if event.is_action_pressed("attack"):
		if allow_combat_actions:
			try_attack()
	elif event.is_action_pressed("dodge"):
		try_dodge()
	elif event.is_action_pressed("toggle_lantern"):
		toggle_lantern()
	elif event.is_action_pressed("interact"):
		if allow_combat_actions:
			try_interact()


func _physics_process(delta: float) -> void:
	_update_timers(delta)
	_update_stamina_regen(delta)
	_update_interactable_focus()

	if _is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_gravity(delta)
		move_and_slide()
		return

	if _dodge_timer > 0.0:
		velocity.x = _dodge_dir.x * dodge_speed
		velocity.z = _dodge_dir.z * dodge_speed
	else:
		var move_dir: Vector3 = _compute_move_direction()
		if _attack_state != AttackState.NONE:
			velocity.x = move_dir.x * move_speed * 0.25 + _knockback_velocity.x
			velocity.z = move_dir.z * move_speed * 0.25 + _knockback_velocity.z
		else:
			velocity.x = move_dir.x * move_speed + _knockback_velocity.x
			velocity.z = move_dir.z * move_speed + _knockback_velocity.z
			if move_dir.length_squared() > 0.001:
				_facing_dir = move_dir
				_apply_facing(_facing_dir)

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, 20.0 * delta)
	_apply_gravity(delta)
	move_and_slide()

	if _attack_state == AttackState.ACTIVE:
		_poll_attack_hits()

	_update_stepped_animation(delta)
	_update_lantern_flicker()


# --- API de controle / teste ---

func set_test_move_input(input_2d: Vector2) -> void:
	_test_move_input = input_2d
	_use_test_input = true


func clear_test_move_input() -> void:
	_test_move_input = Vector2.ZERO
	_use_test_input = false


func get_facing_direction() -> Vector3:
	return _facing_dir


func is_invulnerable() -> bool:
	return _dodge_timer > 0.0


func is_attacking() -> bool:
	return _attack_state != AttackState.NONE


func get_current_anim_state() -> String:
	return _current_anim


func get_stepped_anim_fps() -> float:
	return stepped_anim_fps


func get_last_quantized_anim_time() -> float:
	return _last_quantized_anim_time


func get_animation_player() -> AnimationPlayer:
	return anim_player


func get_lantern_light() -> OmniLight3D:
	return lantern_light


func is_lantern_lit() -> bool:
	return GameState.lantern_lit


func get_current_interactable() -> Node:
	return _current_interactable


func get_current_prompt() -> String:
	return _current_prompt


func try_attack(explicit_dir: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or _dodge_timer > 0.0 or _attack_state != AttackState.NONE:
		return false
	if _attack_cooldown_timer > 0.0:
		return false
	if GameState.stamina < attack_stamina_cost:
		return false

	var aim_dir: Vector3 = _resolve_attack_direction(explicit_dir)
	_facing_dir = aim_dir
	_apply_facing(_facing_dir)

	GameState.modify_stamina(-attack_stamina_cost)
	_stamina_regen_wait = stamina_regen_delay
	_hit_instance_ids.clear()
	_attack_state = AttackState.WINDUP
	_attack_timer = attack_windup
	_attack_cooldown_timer = attack_cooldown
	_anim_clock = 0.0
	_apply_stepped_anim("attack", 0.0)
	attack_started.emit(aim_dir)
	return true


func try_dodge(explicit_dir: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or _dodge_timer > 0.0 or _dodge_cooldown_timer > 0.0:
		return false
	if GameState.stamina < dodge_stamina_cost:
		return false

	var dir: Vector3 = Vector3(explicit_dir.x, 0.0, explicit_dir.z)
	if dir.length_squared() < 0.001:
		dir = _compute_move_direction()
	if dir.length_squared() < 0.001:
		dir = _facing_dir
	_dodge_dir = dir.normalized()
	_facing_dir = _dodge_dir
	_apply_facing(_facing_dir)

	# Permite cancelar ataque em esquiva responsiva.
	_attack_state = AttackState.NONE
	_hit_instance_ids.clear()

	GameState.modify_stamina(-dodge_stamina_cost)
	_stamina_regen_wait = stamina_regen_delay
	_dodge_timer = dodge_duration
	_dodge_cooldown_timer = dodge_cooldown
	_anim_clock = 0.0
	_apply_stepped_anim("dodge", 0.0)
	dodge_started.emit(_dodge_dir)
	return true


func toggle_lantern() -> bool:
	var next_state: bool = not GameState.lantern_lit
	set_lantern_lit(next_state, true)
	return next_state


func set_lantern_lit(lit: bool, emit_signal_flag: bool = true) -> void:
	GameState.lantern_lit = lit
	if lantern_light != null:
		lantern_light.visible = lit
		lantern_light.light_energy = _lantern_base_energy if lit else 0.0
	if _lantern_core_mat != null:
		_lantern_core_mat.emission_enabled = lit
		_lantern_core_mat.emission_energy_multiplier = 3.2 if lit else 0.0
	if emit_signal_flag:
		lantern_toggled.emit(lit)


func try_interact() -> bool:
	if _is_dead or not is_instance_valid(_current_interactable):
		return false
	if _current_interactable.has_method("interact"):
		_current_interactable.call("interact", self)
		return true
	return false


func take_damage(raw_damage: float, knockback_dir: Vector3 = Vector3.ZERO, _source: Node = null) -> int:
	if _is_dead or is_invulnerable():
		return 0
	var dmg: int = GameState.compute_damage(raw_damage, float(GameState.get_derived_stat("defense")))
	GameState.modify_hp(-dmg)
	var kb: Vector3 = Vector3(knockback_dir.x, 0.0, knockback_dir.z)
	if kb.length_squared() > 0.001:
		_knockback_velocity = kb.normalized() * 5.0
	if combat_feedback != null:
		combat_feedback.trigger_feedback("medium")
	damaged.emit(dmg, GameState.hp)
	if GameState.hp <= 0:
		_is_dead = true
		died.emit()
	return dmg


# --- Internos de movimento, combate e sensores ---

func _compute_move_direction() -> Vector3:
	if not input_enabled and not _use_test_input:
		return Vector3.ZERO
	var input_2d: Vector2 = _test_move_input if _use_test_input else Input.get_vector(
		"move_left", "move_right", "move_up", "move_down"
	)
	if input_2d.length_squared() < 0.001:
		return Vector3.ZERO
	if pixel_viewport != null and pixel_viewport.get_camera_rig() != null:
		return pixel_viewport.get_camera_rig().get_isometric_move_direction(input_2d)
	var rig_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0.0))
	var right_xz: Vector3 = Vector3(rig_basis.x.x, 0.0, rig_basis.x.z).normalized()
	var forward_xz: Vector3 = Vector3(-rig_basis.z.x, 0.0, -rig_basis.z.z).normalized()
	return (right_xz * input_2d.x + forward_xz * (-input_2d.y)).normalized()


func _resolve_attack_direction(explicit_dir: Vector3) -> Vector3:
	var flat_explicit: Vector3 = Vector3(explicit_dir.x, 0.0, explicit_dir.z)
	if flat_explicit.length_squared() > 0.001:
		return flat_explicit.normalized()

	var right_stick: Vector2 = Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if right_stick.length() > 0.35:
		if pixel_viewport != null and pixel_viewport.get_camera_rig() != null:
			return pixel_viewport.get_camera_rig().get_isometric_move_direction(right_stick)
		return Vector3(right_stick.x, 0.0, right_stick.y).normalized()

	if _has_mouse_moved and pixel_viewport != null and is_inside_tree():
		var mouse_pos: Vector2 = pixel_viewport.get_mouse_screen_position()
		var hit: Dictionary = pixel_viewport.raycast_ground_plane(mouse_pos, global_position.y)
		if bool(hit.get("hit", false)):
			var hit_pos: Vector3 = hit.get("position", global_position) as Vector3
			var to_mouse: Vector3 = Vector3(hit_pos.x - global_position.x, 0.0, hit_pos.z - global_position.z)
			if to_mouse.length_squared() > 0.04:
				return to_mouse.normalized()

	return _facing_dir


func _apply_facing(dir: Vector3) -> void:
	if visual_rig == null:
		return
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.001:
		visual_rig.rotation.y = atan2(-flat.x, -flat.z)


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= gravity * delta


func _update_timers(delta: float) -> void:
	_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	if _dodge_timer > 0.0:
		_dodge_timer = maxf(0.0, _dodge_timer - delta)

	if _attack_state != AttackState.NONE:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			match _attack_state:
				AttackState.WINDUP:
					_attack_state = AttackState.ACTIVE
					_attack_timer = attack_active_duration
				AttackState.ACTIVE:
					_attack_state = AttackState.RECOVERY
					_attack_timer = maxf(0.06, attack_cooldown - attack_windup - attack_active_duration)
				AttackState.RECOVERY:
					_attack_state = AttackState.NONE


func _update_stamina_regen(delta: float) -> void:
	if _stamina_regen_wait > 0.0:
		_stamina_regen_wait = maxf(0.0, _stamina_regen_wait - delta)
		_stamina_regen_accum = 0.0
		return
	var max_stam: int = GameState.get_derived_stat("max_stamina")
	if GameState.stamina >= max_stam:
		_stamina_regen_accum = 0.0
		return
	_stamina_regen_accum += stamina_regen_rate * delta
	if _stamina_regen_accum >= 1.0:
		var whole: int = int(floorf(_stamina_regen_accum))
		_stamina_regen_accum -= float(whole)
		GameState.modify_stamina(whole)


func _poll_attack_hits() -> void:
	if attack_hitbox == null:
		return
	var candidates: Array[Node] = []
	for body: Node3D in attack_hitbox.get_overlapping_bodies():
		candidates.append(body)
	for area: Area3D in attack_hitbox.get_overlapping_areas():
		candidates.append(area)

	var atk_raw: float = float(GameState.get_derived_stat("attack"))
	for target: Node in candidates:
		if target == self or not is_instance_valid(target):
			continue
		var id: int = target.get_instance_id()
		if _hit_instance_ids.has(id):
			continue
		if not target.has_method("take_damage"):
			continue
		_hit_instance_ids[id] = true
		var target_def: float = 0.0
		var def_var: Variant = target.get("defense")
		if def_var is int or def_var is float:
			target_def = float(def_var)
		var dmg: int = GameState.compute_damage(atk_raw, target_def)
		target.call("take_damage", dmg, _facing_dir, self)
		if combat_feedback != null:
			combat_feedback.trigger_feedback("medium")
		var hit_pos: Vector3 = global_position
		if target is Node3D:
			hit_pos = (target as Node3D).global_position
		attack_landed.emit(target, dmg, hit_pos)


func _update_interactable_focus() -> void:
	if interact_sensor == null:
		return
	var best: Node = null
	var best_dist_sq: float = INF

	var candidates: Array[Node] = []
	for area: Area3D in interact_sensor.get_overlapping_areas():
		candidates.append(area)
	for body: Node3D in interact_sensor.get_overlapping_bodies():
		candidates.append(body)

	for cand: Node in candidates:
		if not is_instance_valid(cand) or not cand.has_method("interact"):
			continue
		if cand is Node3D:
			var dist_sq: float = global_position.distance_squared_to((cand as Node3D).global_position)
			if dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best = cand

	var prompt: String = ""
	if best != null and best.has_method("get_interaction_prompt"):
		prompt = str(best.call("get_interaction_prompt"))

	if best != _current_interactable or prompt != _current_prompt:
		_current_interactable = best
		_current_prompt = prompt
		interactable_changed.emit(_current_prompt, _current_interactable)


# --- Animação 3D travada em 10 FPS (stepped) ---

func _update_stepped_animation(delta: float) -> void:
	var desired: String = "idle"
	if _dodge_timer > 0.0:
		desired = "dodge"
	elif _attack_state != AttackState.NONE:
		desired = "attack"
	elif Vector2(velocity.x, velocity.z).length() > 0.2:
		desired = "walk"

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
	var step_sec: float = 1.0 / fps

	var t: float = raw_time
	if anim.loop_mode == Animation.LOOP_LINEAR:
		t = fposmod(t, length)
	else:
		t = clampf(t, 0.0, length)

	var quantized: float = floorf(t * fps) * step_sec
	quantized = clampf(quantized, 0.0, length)

	if _current_anim != anim_name or anim_player.current_animation != anim_name:
		_current_anim = anim_name
		anim_player.play(anim_name)
		anim_player.speed_scale = 0.0
	_last_quantized_anim_time = quantized
	anim_player.seek(quantized, true)


func _update_lantern_flicker() -> void:
	if lantern_light == null or not GameState.lantern_lit:
		return
	var stepped_tick: float = floorf(float(Time.get_ticks_msec()) * 0.01)
	var flicker: float = sin(stepped_tick * 1.7) * 0.14 + sin(stepped_tick * 3.1) * 0.07
	lantern_light.light_energy = _lantern_base_energy + flicker


# --- Placeholder humano realista (1.75m) ---

func _build_visual_placeholder() -> void:
	if body_pivot.get_child_count() > 0:
		return

	var cloak_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#48523A"), 0.045, 0.90, 77)
	var tunic_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#34302B"), 0.04, 0.92, 78)
	var leather_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#4C3828"), 0.04, 0.86, 88)
	var skin_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9D7E67"), 0.025, 0.82, 89)
	var iron_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#2D3235"), 0.04, 0.55, 91)
	iron_mat.metallic = 0.72
	var steel_mat: StandardMaterial3D = PixelMaterialFactory.create_matte_material(Color("#9AA4AC"), 0.035, 0.32, 99)
	steel_mat.metallic = 0.85

	_lantern_core_mat = PixelMaterialFactory.create_emissive_material(
		Color("#FFBE6B"),
		Color("#FF9A3C"),
		3.2
	)

	# Pernas e botas realistas.
	_add_mesh_box(leg_left, "BootL", Vector3(0.14, 0.74, 0.18), Vector3(0.0, -0.37, 0.0), leather_mat)
	_add_mesh_box(leg_right, "BootR", Vector3(0.14, 0.74, 0.18), Vector3(0.0, -0.37, 0.0), leather_mat)

	# Tronco, capa oliva com ombros e capuz (~1.75m altura total).
	_add_mesh_box(body_pivot, "Tunic", Vector3(0.36, 0.58, 0.24), Vector3(0.0, 0.29, 0.0), tunic_mat)
	_add_mesh_box(body_pivot, "CloakBack", Vector3(0.44, 0.86, 0.14), Vector3(0.0, 0.12, 0.14), cloak_mat)
	_add_mesh_box(body_pivot, "Shoulders", Vector3(0.50, 0.20, 0.30), Vector3(0.0, 0.54, 0.0), cloak_mat)
	_add_mesh_box(body_pivot, "Head", Vector3(0.21, 0.24, 0.22), Vector3(0.0, 0.76, -0.02), skin_mat)
	_add_mesh_box(body_pivot, "Hood", Vector3(0.28, 0.30, 0.30), Vector3(0.0, 0.79, 0.03), cloak_mat)

	# Espada longa na mão direita.
	_add_mesh_box(sword_pivot, "Hilt", Vector3(0.06, 0.06, 0.20), Vector3(0.0, 0.0, -0.08), leather_mat)
	_add_mesh_box(sword_pivot, "Crossguard", Vector3(0.24, 0.04, 0.05), Vector3(0.0, 0.0, -0.18), iron_mat)
	_add_mesh_box(sword_pivot, "Blade", Vector3(0.05, 0.03, 0.96), Vector3(0.0, 0.0, -0.68), steel_mat)

	# Lampião de ferro na mão esquerda.
	_add_mesh_box(lantern_pivot, "LanternCap", Vector3(0.18, 0.05, 0.18), Vector3(0.0, 0.11, 0.0), iron_mat)
	_add_mesh_box(lantern_pivot, "LanternBase", Vector3(0.18, 0.04, 0.18), Vector3(0.0, -0.10, 0.0), iron_mat)
	_add_mesh_box(lantern_pivot, "LanternCore", Vector3(0.13, 0.17, 0.13), Vector3(0.0, 0.0, 0.0), _lantern_core_mat)


func _add_mesh_box(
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


func _build_stepped_animations() -> void:
	if anim_player == null:
		return
	var lib: AnimationLibrary = AnimationLibrary.new()

	# IDLE (loop 0.8s): respiração sutil e balanço leve do lampião.
	var idle_anim: Animation = Animation.new()
	idle_anim.length = 0.8
	idle_anim.loop_mode = Animation.LOOP_LINEAR
	_add_vec_track(idle_anim, "VisualRig/BodyPivot:position", [
		[0.0, Vector3(0.0, 0.74, 0.0)],
		[0.4, Vector3(0.0, 0.77, 0.0)],
		[0.8, Vector3(0.0, 0.74, 0.0)],
	])
	_add_vec_track(idle_anim, "VisualRig/LanternPivot:rotation", [
		[0.0, Vector3(0.0, 0.0, 0.0)],
		[0.4, Vector3(0.06, 0.0, 0.05)],
		[0.8, Vector3(0.0, 0.0, 0.0)],
	])
	_add_vec_track(idle_anim, "VisualRig/SwordPivot:rotation", [
		[0.0, Vector3(-0.18, 0.0, 0.0)],
		[0.8, Vector3(-0.18, 0.0, 0.0)],
	])
	lib.add_animation(&"idle", idle_anim)

	# WALK (loop 0.6s): passada realista alternada das pernas e leve oscilação da capa.
	var walk_anim: Animation = Animation.new()
	walk_anim.length = 0.6
	walk_anim.loop_mode = Animation.LOOP_LINEAR
	_add_vec_track(walk_anim, "VisualRig/BodyPivot:position", [
		[0.0, Vector3(0.0, 0.74, 0.0)],
		[0.15, Vector3(0.0, 0.79, 0.0)],
		[0.3, Vector3(0.0, 0.74, 0.0)],
		[0.45, Vector3(0.0, 0.79, 0.0)],
		[0.6, Vector3(0.0, 0.74, 0.0)],
	])
	_add_vec_track(walk_anim, "VisualRig/LegLeft:rotation", [
		[0.0, Vector3(0.45, 0.0, 0.0)],
		[0.3, Vector3(-0.45, 0.0, 0.0)],
		[0.6, Vector3(0.45, 0.0, 0.0)],
	])
	_add_vec_track(walk_anim, "VisualRig/LegRight:rotation", [
		[0.0, Vector3(-0.45, 0.0, 0.0)],
		[0.3, Vector3(0.45, 0.0, 0.0)],
		[0.6, Vector3(-0.45, 0.0, 0.0)],
	])
	_add_vec_track(walk_anim, "VisualRig/LanternPivot:rotation", [
		[0.0, Vector3(-0.14, 0.0, 0.08)],
		[0.3, Vector3(0.14, 0.0, -0.05)],
		[0.6, Vector3(-0.14, 0.0, 0.08)],
	])
	lib.add_animation(&"walk", walk_anim)

	# ATTACK (non-loop 0.4s): preparação e corte largo horizontal.
	var atk_anim: Animation = Animation.new()
	atk_anim.length = 0.4
	atk_anim.loop_mode = Animation.LOOP_NONE
	_add_vec_track(atk_anim, "VisualRig/SwordPivot:rotation", [
		[0.0, Vector3(0.3, -1.1, 0.2)],
		[0.1, Vector3(0.1, 0.9, -0.1)],
		[0.25, Vector3(-0.1, 1.3, 0.0)],
		[0.4, Vector3(-0.18, 0.0, 0.0)],
	])
	_add_vec_track(atk_anim, "VisualRig/BodyPivot:rotation", [
		[0.0, Vector3(0.0, -0.25, 0.0)],
		[0.12, Vector3(0.12, 0.35, 0.0)],
		[0.4, Vector3(0.0, 0.0, 0.0)],
	])
	lib.add_animation(&"attack", atk_anim)

	# DODGE (non-loop 0.3s): inclinação baixa para frente.
	var dodge_anim: Animation = Animation.new()
	dodge_anim.length = 0.3
	dodge_anim.loop_mode = Animation.LOOP_NONE
	_add_vec_track(dodge_anim, "VisualRig/BodyPivot:position", [
		[0.0, Vector3(0.0, 0.74, 0.0)],
		[0.1, Vector3(0.0, 0.56, 0.0)],
		[0.3, Vector3(0.0, 0.74, 0.0)],
	])
	_add_vec_track(dodge_anim, "VisualRig/BodyPivot:rotation", [
		[0.0, Vector3(0.0, 0.0, 0.0)],
		[0.1, Vector3(-0.55, 0.0, 0.0)],
		[0.3, Vector3(0.0, 0.0, 0.0)],
	])
	lib.add_animation(&"dodge", dodge_anim)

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
