class_name GasStream
extends Node3D
## Gasoline stream for a pump nozzle (Godot 4, 3D). Builds its own particles.
##
## Setup: put this node at the nozzle tip, with its -Z axis pointing out of the
## nozzle (the blue arrow of the gizmo in "Local" mode). Then from your pump code:
##   $GasStream.start()      # trigger pressed
##   $GasStream.stop()       # trigger released (leaves a few drips)
##   $GasStream.flow = 0.5   # optional: half squeeze = thinner stream
##
## What you get:
##  - a continuous liquid jet that arcs under gravity and breaks into streaks
##  - a few loose droplets flicking off the jet
##  - a splash where the jet actually lands (found by tracing the arc)
##  - drips from the nozzle after you let go

@export var gas_color := Color(1.0, 0.82, 0.32)
@export var muzzle_speed := 2.6 ## metres per second leaving the nozzle
@export var stream_radius := 0.011
@export var collision_mask := 1 ## what the jet can splash against
@export var ignore_bodies: Array[CollisionObject3D] = [] ## e.g. the pump and nozzle bodies
@export_range(0.0, 1.0) var flow := 1.0:
	set = set_flow
@export var auto_start := false ## handy for testing the effect on its own

const GRAVITY := Vector3(0.0, -9.8, 0.0)

var _stream: GPUParticles3D
var _spray: GPUParticles3D
var _splash: GPUParticles3D
var _drip: GPUParticles3D
var _flowing := false
var _hitting := false


func _ready() -> void:
	_stream = _make_emitter(170, 0.75)
	_stream.process_material = _stream_material()
	_stream.draw_pass_1 = _capsule(stream_radius, stream_radius * 11.0)
	_stream.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY

	_spray = _make_emitter(26, 0.9)
	_spray.process_material = _spray_material()
	_spray.draw_pass_1 = _drop(0.007)

	_splash = _make_emitter(52, 0.5)
	_splash.process_material = _splash_material()
	_splash.draw_pass_1 = _drop(0.008)

	_drip = _make_emitter(4, 1.3)
	_drip.one_shot = true
	_drip.process_material = _drip_material()
	_drip.draw_pass_1 = _drop(0.01)

	set_flow(flow)
	if auto_start:
		start()


func start() -> void:
	_flowing = true
	_stream.emitting = true
	_spray.emitting = true


func stop() -> void:
	if not _flowing:
		return
	_flowing = false
	_stream.emitting = false
	_spray.emitting = false
	_set_hit(false)
	_drip.restart()


func is_flowing() -> bool:
	return _flowing


func set_flow(value: float) -> void:
	flow = clampf(value, 0.0, 1.0)
	if _stream == null:
		return
	_stream.amount_ratio = flow
	_spray.amount_ratio = flow
	_splash.amount_ratio = flow


func _physics_process(_delta: float) -> void:
	if _flowing:
		_find_impact()


# ---------------------------------------------------------------- impact

## Walks along the jet's arc and stops at the first thing it hits, so the
## splash appears where the gas really lands.
func _find_impact() -> void:
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for b in ignore_bodies:
		if is_instance_valid(b):
			exclude.append(b.get_rid())
	var p := global_position
	var v := -global_basis.z * muzzle_speed
	var dt := 0.03
	for i in 40:
		var nxt := p + v * dt + 0.5 * GRAVITY * dt * dt
		var query := PhysicsRayQueryParameters3D.create(p, nxt, collision_mask, exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var n: Vector3 = hit.normal
			_splash.global_transform = Transform3D(_basis_up(n), hit.position + n * 0.01)
			_set_hit(true)
			return
		v += GRAVITY * dt
		p = nxt
	_set_hit(false)


func _set_hit(hit: bool) -> void:
	if hit != _hitting:
		_hitting = hit
		_splash.emitting = hit


func _basis_up(n: Vector3) -> Basis:
	var ref := Vector3.RIGHT if absf(n.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var x := ref.cross(n).normalized()
	var z := x.cross(n).normalized()
	return Basis(x, n, z)


# ---------------------------------------------------------------- emitters

func _make_emitter(amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.local_coords = false # world space: the jet keeps its arc when the nozzle moves
	p.fixed_fps = 60
	p.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	add_child(p)
	return p


func _stream_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0, -1)
	m.spread = 1.8
	m.initial_velocity_min = muzzle_speed * 0.96
	m.initial_velocity_max = muzzle_speed * 1.04
	m.gravity = GRAVITY
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.004
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.3
	m.turbulence_noise_scale = 5.0
	m.turbulence_influence_min = 0.0
	m.turbulence_influence_max = 0.04
	m.color_ramp = _fade_ramp()
	m.scale_curve = _taper()
	return m


func _spray_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0, -1)
	m.spread = 9.0
	m.initial_velocity_min = muzzle_speed * 0.6
	m.initial_velocity_max = muzzle_speed * 1.0
	m.gravity = GRAVITY
	m.scale_min = 0.5
	m.scale_max = 1.5
	m.color_ramp = _fade_ramp()
	return m


func _splash_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 65.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 1.6
	m.gravity = GRAVITY
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.02
	m.scale_min = 0.4
	m.scale_max = 1.3
	m.color_ramp = _fade_ramp()
	return m


func _drip_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.DOWN
	m.spread = 15.0
	m.initial_velocity_min = 0.0
	m.initial_velocity_max = 0.15
	m.gravity = GRAVITY
	m.scale_min = 0.8
	m.scale_max = 1.3
	m.color_ramp = _fade_ramp()
	return m


# ---------------------------------------------------------------- looks

func _gas_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(gas_color, 0.6)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.05
	mat.metallic_specular = 0.9
	mat.emission_enabled = true
	mat.emission = gas_color
	mat.emission_energy_multiplier = 0.15
	return mat


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 8
	m.rings = 2
	m.material = _gas_material()
	return m


func _drop(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 8
	m.rings = 4
	m.material = _gas_material()
	return m


func _fade_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_offset(0, 0.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.set_offset(1, 1.0)
	g.add_point(0.06, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 1))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _taper() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(0.12, 1.0))
	c.add_point(Vector2(0.8, 1.0))
	c.add_point(Vector2(1.0, 0.5))
	var t := CurveTexture.new()
	t.curve = c
	return t
