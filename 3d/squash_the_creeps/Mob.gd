extends CharacterBody3D

# Emitted when the player jumped on the mob.
signal squashed

## Minimum speed of the mob in meters per second.
@export var min_speed = 10
## Maximum speed of the mob in meters per second.
@export var max_speed = 18


func _physics_process(_delta):
	move_and_slide()


func initialize(start_position, player_position):
	# Ignore the player's height, so that the mob's orientation is not slightly
	# shifted if the mob spawns while the player is jumping.
	var target = Vector3(player_position.x, start_position.y, player_position.z)
	look_at_from_position(start_position, target, Vector3.UP)

	# Rotate this mob randomly within range of -45 and +45 degrees,
	# so that it doesn't move directly towards the player.
	rotate_y(randf_range(-PI / 4, PI / 4))

	var random_speed = randf_range(min_speed, max_speed)
	# We calculate a forward velocity first, which represents the speed.
	velocity = Vector3.FORWARD * random_speed
	# We then rotate the vector based on the mob's Y rotation to move in the direction it's looking.
	velocity = velocity.rotated(Vector3.UP, rotation.y)

	$AnimationPlayer.speed_scale = random_speed / min_speed


func squash():
	squashed.emit()
	_spawn_explosion()
	queue_free()


func _spawn_explosion():
	var root = Node3D.new()
	root.global_position = global_position + Vector3(0, 0.5, 0)
	get_tree().current_scene.add_child(root)

	# --- Expanding particle shockwave ring ---
	# Emit particles from a ring shape so they spread outward in a disc.
	var ring = GPUParticles3D.new()
	ring.emitting = true
	ring.one_shot = true
	ring.explosiveness = 1.0
	ring.amount = 64
	ring.lifetime = 1.0

	var ring_mat = ParticleProcessMaterial.new()
	ring_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ring_mat.emission_ring_axis = Vector3(0, 1, 0)
	ring_mat.emission_ring_radius = 0.3
	ring_mat.emission_ring_inner_radius = 0.0
	ring_mat.emission_ring_height = 0.1
	ring_mat.direction = Vector3(0, 0, 0)
	ring_mat.spread = 180.0
	ring_mat.flatness = 1.0
	ring_mat.initial_velocity_min = 8.0
	ring_mat.initial_velocity_max = 14.0
	ring_mat.gravity = Vector3(0, 0, 0)
	ring_mat.scale_min = 0.3
	ring_mat.scale_max = 0.6
	ring_mat.damping_min = 1.0
	ring_mat.damping_max = 3.0

	# Each particle starts a random colour.
	var ring_init_grad = Gradient.new()
	ring_init_grad.set_color(0, Color(0.2, 0.6, 1.0, 1.0))
	ring_init_grad.add_point(0.2, Color(0.0, 1.0, 0.5, 1.0))
	ring_init_grad.add_point(0.4, Color(0.1, 1.0, 1.0, 1.0))
	ring_init_grad.add_point(0.6, Color(1.0, 0.6, 0.0, 1.0))
	ring_init_grad.add_point(0.8, Color(1.0, 0.2, 0.1, 1.0))
	ring_init_grad.set_color(1, Color(0.8, 0.0, 1.0, 1.0))
	var ring_init_ramp = GradientTexture1D.new()
	ring_init_ramp.gradient = ring_init_grad
	ring_mat.color_initial_ramp = ring_init_ramp

	# Fade out over lifetime.
	var ring_gradient = Gradient.new()
	ring_gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ring_gradient.add_point(0.5, Color(1.0, 1.0, 1.0, 0.8))
	ring_gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var ring_ramp = GradientTexture1D.new()
	ring_ramp.gradient = ring_gradient
	ring_mat.color_ramp = ring_ramp
	ring.process_material = ring_mat

	var ring_mesh = SphereMesh.new()
	ring_mesh.radius = 0.15
	ring_mesh.height = 0.3
	var ring_mesh_mat = StandardMaterial3D.new()
	ring_mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mesh_mat.vertex_color_use_as_albedo = true
	ring_mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mesh_mat.emission_enabled = true
	ring_mesh_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
	ring_mesh_mat.emission_energy_multiplier = 4.0
	ring_mesh.material = ring_mesh_mat
	ring.draw_pass_1 = ring_mesh
	root.add_child(ring)

	# --- Hot core flash (white → green → blue → fades) ---
	var core = MeshInstance3D.new()
	var core_sphere = SphereMesh.new()
	core_sphere.radius = 0.5
	core_sphere.height = 1.0
	var core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.albedo_color = Color(0.7, 1.0, 0.9, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.4, 1.0, 0.8, 1.0)
	core_mat.emission_energy_multiplier = 14.0
	core_mat.no_depth_test = true
	core_sphere.material = core_mat
	core.mesh = core_sphere
	core.scale = Vector3(0.3, 0.3, 0.3)
	root.add_child(core)

	var core_tween = root.create_tween().set_parallel(true)
	core_tween.tween_property(core, "scale", Vector3(2.5, 2.5, 2.5), 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	core_tween.tween_property(core_mat, "albedo_color", Color(0.1, 0.3, 1.0, 0.0), 0.5).set_ease(Tween.EASE_IN).set_delay(0.1)
	core_tween.tween_property(core_mat, "emission", Color(0.0, 0.2, 0.8, 1.0), 0.3).set_delay(0.1)
	core_tween.tween_property(core_mat, "emission_energy_multiplier", 0.0, 0.4).set_delay(0.15)

	# --- Colourful fireball debris (blue, green, orange, red) ---
	var fire = GPUParticles3D.new()
	fire.emitting = true
	fire.one_shot = true
	fire.explosiveness = 1.0
	fire.amount = 48
	fire.lifetime = 0.9

	var fire_mat = ParticleProcessMaterial.new()
	fire_mat.direction = Vector3(0, 1, 0)
	fire_mat.spread = 180.0
	fire_mat.initial_velocity_min = 5.0
	fire_mat.initial_velocity_max = 14.0
	fire_mat.gravity = Vector3(0, -4, 0)
	fire_mat.scale_min = 0.2
	fire_mat.scale_max = 0.5
	fire_mat.damping_min = 3.0
	fire_mat.damping_max = 6.0
	# Give each particle a random starting hue.
	var init_gradient = Gradient.new()
	init_gradient.set_color(0, Color(0.2, 0.8, 1.0, 1.0))
	init_gradient.add_point(0.25, Color(0.1, 1.0, 0.4, 1.0))
	init_gradient.add_point(0.5, Color(1.0, 0.6, 0.1, 1.0))
	init_gradient.add_point(0.75, Color(0.9, 0.2, 0.1, 1.0))
	init_gradient.set_color(1, Color(0.4, 0.3, 1.0, 1.0))
	var init_ramp = GradientTexture1D.new()
	init_ramp.gradient = init_gradient
	fire_mat.color_initial_ramp = init_ramp

	var fire_gradient = Gradient.new()
	fire_gradient.set_color(0, Color(0.6, 1.0, 0.8, 1.0))
	fire_gradient.add_point(0.2, Color(0.2, 0.8, 1.0, 1.0))
	fire_gradient.add_point(0.45, Color(1.0, 0.5, 0.1, 0.9))
	fire_gradient.add_point(0.7, Color(0.9, 0.15, 0.0, 0.6))
	fire_gradient.set_color(1, Color(0.2, 0.0, 0.1, 0.0))
	var fire_ramp = GradientTexture1D.new()
	fire_ramp.gradient = fire_gradient
	fire_mat.color_ramp = fire_ramp
	fire.process_material = fire_mat

	var fire_mesh = SphereMesh.new()
	fire_mesh.radius = 0.12
	fire_mesh.height = 0.24
	var fire_mesh_mat = StandardMaterial3D.new()
	fire_mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mesh_mat.vertex_color_use_as_albedo = true
	fire_mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mesh_mat.emission_enabled = true
	fire_mesh_mat.emission = Color(0.3, 0.7, 0.5, 1.0)
	fire_mesh_mat.emission_energy_multiplier = 5.0
	fire_mesh.material = fire_mesh_mat
	fire.draw_pass_1 = fire_mesh
	root.add_child(fire)

	# --- Fast green/blue spark particles ---
	var sparks = GPUParticles3D.new()
	sparks.emitting = true
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 24
	sparks.lifetime = 0.5

	var spark_mat = ParticleProcessMaterial.new()
	spark_mat.direction = Vector3(0, 1, 0)
	spark_mat.spread = 180.0
	spark_mat.initial_velocity_min = 10.0
	spark_mat.initial_velocity_max = 22.0
	spark_mat.gravity = Vector3(0, -2, 0)
	spark_mat.scale_min = 0.05
	spark_mat.scale_max = 0.12
	spark_mat.damping_min = 5.0
	spark_mat.damping_max = 8.0

	var spark_gradient = Gradient.new()
	spark_gradient.set_color(0, Color(0.3, 1.0, 0.5, 1.0))
	spark_gradient.add_point(0.3, Color(0.1, 0.6, 1.0, 1.0))
	spark_gradient.add_point(0.6, Color(1.0, 0.4, 0.1, 0.7))
	spark_gradient.set_color(1, Color(0.8, 0.1, 0.0, 0.0))
	var spark_ramp = GradientTexture1D.new()
	spark_ramp.gradient = spark_gradient
	spark_mat.color_ramp = spark_ramp
	sparks.process_material = spark_mat

	var spark_mesh = SphereMesh.new()
	spark_mesh.radius = 0.06
	spark_mesh.height = 0.12
	var spark_mesh_mat = StandardMaterial3D.new()
	spark_mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mesh_mat.vertex_color_use_as_albedo = true
	spark_mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mesh_mat.emission_enabled = true
	spark_mesh_mat.emission = Color(0.2, 1.0, 0.6, 1.0)
	spark_mesh_mat.emission_energy_multiplier = 6.0
	spark_mesh.material = spark_mesh_mat
	sparks.draw_pass_1 = spark_mesh
	root.add_child(sparks)

	# --- Bright flash light (blue-green tint) ---
	var light = OmniLight3D.new()
	light.light_color = Color(0.4, 0.9, 0.7)
	light.light_energy = 10.0
	light.omni_range = 12.0
	light.omni_attenuation = 2.0
	root.add_child(light)

	var light_tween = root.create_tween()
	light_tween.tween_property(light, "light_energy", 0.0, 0.5).set_ease(Tween.EASE_IN)

	# Clean up everything after effects finish.
	var cleanup = root.create_tween()
	cleanup.tween_callback(root.queue_free).set_delay(1.2)


func _on_visible_on_screen_notifier_screen_exited():
	queue_free()
