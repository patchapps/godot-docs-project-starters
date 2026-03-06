extends CharacterBody3D

signal hit

## How fast the player moves in meters per second.
@export var speed = 14
## Vertical impulse applied to the character upon jumping in meters per second.
@export var jump_impulse = 20
## Vertical impulse applied to the character upon bouncing over a mob in meters per second.
@export var bounce_impulse = 16
## The downward acceleration when in the air, in meters per second.
@export var fall_acceleration = 75
## Maximum range of the phaser in meters.
@export var phaser_range = 40.0
## Time in seconds the phaser must lock on before destroying the target.
@export var phaser_lock_time = 1.0

## Maximum number of phasers (unlocked by kills).
const MAX_PHASERS = 5
## Kills needed for phaser N = N * KILLS_PER_PHASER_BASE (3, 6, 9, 12, 15 then reset).
const KILLS_PER_PHASER_BASE = 3

var _active_phasers: int = 1
var _phaser_kill_count: int = 0
var _phaser_targets: Array = []
var _phaser_lock_timers: Array = []
var _phaser_beam_cores: Array = []
var _phaser_beam_glows: Array = []
var _phaser_core_materials: Array = []
var _phaser_glow_materials: Array = []

var _phaser_color = {
	"core_albedo": Color(1.0, 0.6, 0.3, 1.0),
	"core_emission": Color(1.0, 0.4, 0.15),
	"glow_albedo": Color(1.0, 0.2, 0.05, 0.25),
	"glow_emission": Color(1.0, 0.15, 0.05),
}


func _ready():
	for i in MAX_PHASERS:
		var colors = _phaser_color

		# Core beam — bright, thin, solid center.
		var core_mat = StandardMaterial3D.new()
		core_mat.albedo_color = colors["core_albedo"]
		core_mat.emission_enabled = true
		core_mat.emission = colors["core_emission"]
		core_mat.emission_energy_multiplier = 8.0
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.no_depth_test = true
		_phaser_core_materials.append(core_mat)

		var beam_core = MeshInstance3D.new()
		beam_core.visible = false
		var core_mesh = BoxMesh.new()
		core_mesh.size = Vector3(0.08, 0.08, 1.0)
		core_mesh.material = core_mat
		beam_core.mesh = core_mesh
		beam_core.top_level = true
		add_child(beam_core)
		_phaser_beam_cores.append(beam_core)

		# Outer glow — wider, soft, transparent halo.
		var glow_mat = StandardMaterial3D.new()
		glow_mat.albedo_color = colors["glow_albedo"]
		glow_mat.emission_enabled = true
		glow_mat.emission = colors["glow_emission"]
		glow_mat.emission_energy_multiplier = 4.0
		glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.no_depth_test = true
		_phaser_glow_materials.append(glow_mat)

		var beam_glow = MeshInstance3D.new()
		beam_glow.visible = false
		var glow_mesh = BoxMesh.new()
		glow_mesh.size = Vector3(0.35, 0.35, 1.0)
		glow_mesh.material = glow_mat
		beam_glow.mesh = glow_mesh
		beam_glow.top_level = true
		add_child(beam_glow)
		_phaser_beam_glows.append(beam_glow)

		_phaser_targets.append(null)
		_phaser_lock_timers.append(0.0)


func _physics_process(delta):
	var direction = Vector3.ZERO
	if Input.is_action_pressed(&"move_right"):
		direction.x += 1
	if Input.is_action_pressed(&"move_left"):
		direction.x -= 1
	if Input.is_action_pressed(&"move_back"):
		direction.z += 1
	if Input.is_action_pressed(&"move_forward"):
		direction.z -= 1

	if direction != Vector3.ZERO:
		# In the lines below, we turn the character when moving and make the animation play faster.
		direction = direction.normalized()
		# Setting the basis property will affect the rotation of the node.
		basis = Basis.looking_at(direction)
		$AnimationPlayer.speed_scale = 4
	else:
		$AnimationPlayer.speed_scale = 1

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	# Jumping.
	if is_on_floor() and Input.is_action_just_pressed(&"jump"):
		velocity.y += jump_impulse

	# We apply gravity every frame so the character always collides with the ground when moving.
	# This is necessary for the is_on_floor() function to work as a body can always detect
	# the floor, walls, etc. when a collision happens the same frame.
	velocity.y -= fall_acceleration * delta
	move_and_slide()

	# Here, we check if we landed on top of a mob and if so, we kill it and bounce.
	# With move_and_slide(), Godot makes the body move sometimes multiple times in a row to
	# smooth out the character's motion. So we have to loop over all collisions that may have
	# happened.
	# If there are no "slides" this frame, the loop below won't run.
	for index in range(get_slide_collision_count()):
		var collision = get_slide_collision(index)
		if collision.get_collider().is_in_group(&"mob"):
			var mob = collision.get_collider()
			if Vector3.UP.dot(collision.get_normal()) > 0.1:
				mob.squash()
				add_phaser_kill()
				velocity.y = bounce_impulse
				# Prevent this block from running more than once,
				# which would award the player more than 1 point for squashing a single mob.
				break

	# This makes the character follow a nice arc when jumping
	rotation.x = PI / 6 * velocity.y / jump_impulse

	# Phaser auto-targeting.
	_update_phaser(delta)


func die():
	hit.emit()
	queue_free()


func _on_MobDetector_body_entered(_body):
	die()


func add_phaser_kill():
	_phaser_kill_count += 1
	# Thresholds: 3 kills → 2 phasers, 6 → 3, 9 → 4, 12 → 5, then reset.
	# Total cycle length = 3 * MAX_PHASERS (15 kills), then back to 1.
	var cycle_length = KILLS_PER_PHASER_BASE * MAX_PHASERS
	var kills_in_cycle = _phaser_kill_count % cycle_length
	_active_phasers = kills_in_cycle / KILLS_PER_PHASER_BASE + 1


func _find_nearest_mobs() -> Array:
	var mobs = get_tree().get_nodes_in_group(&"mob")
	var candidates: Array = []
	for mob in mobs:
		var dist = global_position.distance_to(mob.global_position)
		if dist < phaser_range:
			candidates.append({"dist": dist, "mob": mob})
	candidates.sort_custom(func(a, b): return a["dist"] < b["dist"])
	var result: Array = []
	for i in mini(_active_phasers, candidates.size()):
		result.append(candidates[i]["mob"])
	return result


func _update_phaser(delta: float):
	var nearest_mobs = _find_nearest_mobs()

	for i in MAX_PHASERS:
		# Only phasers below _active_phasers can fire; hide the rest.
		if i >= _active_phasers:
			if _phaser_beam_cores[i].visible:
				_phaser_targets[i] = null
				_phaser_lock_timers[i] = 0.0
				_phaser_beam_cores[i].visible = false
				_phaser_beam_glows[i].visible = false
			continue

		var target = nearest_mobs[i] if i < nearest_mobs.size() else null

		if target == null or not is_instance_valid(target):
			_phaser_targets[i] = null
			_phaser_lock_timers[i] = 0.0
			_phaser_beam_cores[i].visible = false
			_phaser_beam_glows[i].visible = false
			continue

		# If we switched targets, reset the lock timer.
		if target != _phaser_targets[i]:
			_phaser_targets[i] = target
			_phaser_lock_timers[i] = 0.0

		_phaser_lock_timers[i] += delta

		# Draw the beam from player to target.
		var from = global_position + Vector3(0, 0.8, 0)
		var to = target.global_position + Vector3(0, 0.5, 0)
		var midpoint = (from + to) / 2.0
		var dist = from.distance_to(to)
		var direction = (to - from).normalized()

		var beam_basis = Basis.IDENTITY
		if direction.length() > 0.001:
			beam_basis = Basis.looking_at(direction)

		_phaser_beam_cores[i].visible = true
		_phaser_beam_cores[i].global_position = midpoint
		_phaser_beam_cores[i].scale = Vector3(1, 1, dist)
		_phaser_beam_cores[i].global_basis = beam_basis

		_phaser_beam_glows[i].visible = true
		_phaser_beam_glows[i].global_position = midpoint
		_phaser_beam_glows[i].scale = Vector3(1, 1, dist)
		_phaser_beam_glows[i].global_basis = beam_basis

		# Intensify beam as lock progress builds.
		var lock_progress = clampf(_phaser_lock_timers[i] / phaser_lock_time, 0.0, 1.0)
		var colors = _phaser_color

		# Pulse effect — faster pulse as lock progresses.
		var pulse_speed = lerpf(6.0, 20.0, lock_progress)
		var pulse = 0.5 + 0.5 * sin(_phaser_lock_timers[i] * pulse_speed)

		# Core gets brighter/whiter as lock builds, modulated by pulse.
		var core_mat = _phaser_core_materials[i]
		var core_energy = lerpf(4.0, 14.0, lock_progress)
		core_mat.emission_energy_multiplier = lerpf(core_energy * 0.4, core_energy, pulse)
		var ca: Color = colors["core_albedo"]
		core_mat.albedo_color = Color(
			ca.r, lerpf(ca.g, minf(ca.g + 0.3, 1.0), lock_progress),
			lerpf(ca.b, minf(ca.b + 0.5, 1.0), lock_progress), 1.0)
		var ce: Color = colors["core_emission"]
		core_mat.emission = Color(
			ce.r, lerpf(ce.g, minf(ce.g + 0.5, 1.0), lock_progress),
			lerpf(ce.b, minf(ce.b + 0.4, 1.0), lock_progress))

		# Core width pulses.
		var core_width = lerpf(0.6, 1.0, pulse)
		_phaser_beam_cores[i].scale = Vector3(core_width, core_width, dist)

		# Glow gets wider and more intense, pulsing in and out.
		var glow_base = lerpf(0.3, 0.6, lock_progress)
		var glow_scale = lerpf(glow_base * 0.7, glow_base * 1.3, pulse)
		_phaser_beam_glows[i].scale = Vector3(glow_scale / 0.35, glow_scale / 0.35, dist)
		var glow_mat = _phaser_glow_materials[i]
		var glow_energy = lerpf(2.0, 8.0, lock_progress)
		glow_mat.emission_energy_multiplier = lerpf(glow_energy * 0.5, glow_energy, pulse)
		var ga: Color = colors["glow_albedo"]
		glow_mat.albedo_color = Color(ga.r, ga.g, ga.b, lerpf(0.1, 0.45, pulse * lock_progress))

		# Destroy the mob once lock-on completes.
		if _phaser_lock_timers[i] >= phaser_lock_time:
			target.squash()
			add_phaser_kill()
			_phaser_targets[i] = null
			_phaser_lock_timers[i] = 0.0
			_phaser_beam_cores[i].visible = false
			_phaser_beam_glows[i].visible = false
