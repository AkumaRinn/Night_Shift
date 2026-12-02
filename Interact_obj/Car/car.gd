extends Node3D

const CAR_SPEED := 10
const CarModels = preload("res://Interact_obj/Car/car_models.gd")

# --- Traffic: cars on crossing or merging paths give way instead of driving through each other.
# Every car looks a short way down its own path and compares where it - and every other car - will
# be over the next moment. The older car (spawned first) has right of way, a car parked at a pump
# is an obstacle for everybody, and a newer car that stands still on the road is not driven into.
static var traffic_control := true
static var _next_traffic_id := 0
const HORIZON := 0.7 # seconds looked ahead
const STEP := 0.1
const BRAKE := 45.0 # m/s^2
const ACCEL := 12.0
const PATIENCE := 6.0 # seconds before a car stops giving way to a stopped newer car (breaks 3-car standoffs)
var traffic_id := 0
var half_size := Vector2(0.9, 2.2) # half width, half length of this car's footprint
var yielding := false
var yield_target: Node = null
var _yield_time := 0.0
var _speed: float = CAR_SPEED
var _path: Path3D

## "" = pick a body at random. Otherwise: covered, sedan, hatchback, pickup or van.
@export var variant := ""

@onready var path_follow := get_parent() as PathFollow3D
@onready var stop_sensor: Area3D = $StopSensor

var is_moving := true
var is_waiting_for_player := false
var is_activated := false


func _ready():
	traffic_id = _next_traffic_id
	_next_traffic_id += 1
	add_to_group("traffic_car")
	if path_follow:
		_path = path_follow.get_parent() as Path3D
	_apply_model()


## Swaps the old covered-car mesh for one of the procedural bodies (the covered car stays one of
## the random choices) and fits the sensor, collider and headlights to the new size.
func _apply_model() -> void:
	var kind := variant
	if kind == "":
		var bag: Array[String] = ["covered", "sedan", "sedan", "hatchback", "hatchback", "pickup", "van"]
		kind = bag[randi() % bag.size()]
	if kind == "covered":
		return

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var built: Dictionary = CarModels.build(kind, rng)
	var size: Vector3 = built["size"]
	half_size = Vector2(size.x / 2.0, size.z / 2.0)
	var body: Node3D = $RigidBody3D

	var old := body.get_node_or_null("covered_car_4k") as Node3D
	if old:
		old.visible = false
	var model: Node3D = built["node"]
	model.name = "Model"
	body.add_child(model)

	# The scene's shapes are shared between every car, so each car gets its own boxes.
	var col: CollisionShape3D = $RigidBody3D/CollisionShape3D
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(size.x, 1.0, size.z)
	col.shape = body_shape
	col.position = Vector3(0, 0.5, 0)
	# The sensor is also what the player's crosshair hits, so it covers the whole height.
	var sensor_col: CollisionShape3D = $StopSensor/CollisionShape3D
	var sensor_shape := BoxShape3D.new()
	sensor_shape.size = size
	sensor_col.shape = sensor_shape
	sensor_col.position = Vector3(0, size.y / 2.0, 0)

	var lx: float = built["lamp_x"]
	var ly: float = built["lamp_y"]
	var lz: float = built["lamp_z"]
	$RigidBody3D/headlight.position = Vector3(-lx, ly, lz + 0.05)
	$RigidBody3D/headlight2.position = Vector3(lx, ly, lz + 0.05)
	# the old glowing balls belong to the covered car's mesh
	$HeadLightOrigin.visible = false
	$HeadLightOrigin2.visible = false

func interact(player):
	if not is_waiting_for_player:
		return
	#increment the fill bar on the player UI.
	if player.fill_progress.value >= 100:
		is_activated = true
		is_waiting_for_player = false
		is_moving = true
		player.fill_progress.value = 0
		if player.player_mission.mission_status == player.player_mission.MissionStatus.started:
			if player.player_mission.has_method("increment_count"):
				player.player_mission.increment_count()
		#make cars not spawn once the target was reached ? let the player focus on other missions?
	

func _physics_process(delta):
	
	if not path_follow:
		return

	yielding = false
	yield_target = null
	var target := 0.0
	if is_moving and !is_waiting_for_player:
		yielding = traffic_control and _must_yield()
		if not yielding:
			target = CAR_SPEED
	_yield_time = _yield_time + delta if yielding else 0.0
	_speed = move_toward(_speed, target, (BRAKE if target < _speed else ACCEL) * delta)
	path_follow.progress += _speed * delta

	if path_follow.progress_ratio >= 0.9:
		path_follow.queue_free()
		queue_free()


## True when this car would run into a car that has the right to be there within the next moment.
func _must_yield() -> bool:
	if _path == null or _path.curve == null:
		return false
	var inv := global_transform.affine_inverse()
	var hw := half_size.x + 0.3
	var hl := half_size.y + 0.2
	for other in get_tree().get_nodes_in_group("traffic_car"):
		if other == self or not is_instance_valid(other) or other._path == null:
			continue
		var rel: Vector3 = inv * other.global_position
		var same_way: bool = global_transform.basis.z.dot(other.global_transform.basis.z) > 0.7
		if same_way and rel.z < 0.0:
			continue # it is behind me in my lane: its problem, not mine
		var stopping: bool = other.is_waiting_for_player or other.yielding or other._speed < 0.1
		var priority: bool = other.is_waiting_for_player or other.traffic_id < traffic_id
		var queued: bool = stopping and other.yield_target != self and _yield_time < PATIENCE
		if not (priority or queued):
			continue
		var other_speed: float = 0.0 if stopping else float(CAR_SPEED)
		var ohw: float = other.half_size.x + 0.3
		var ohl: float = other.half_size.y + 0.2
		var t := 0.0
		while t <= HORIZON + 0.001:
			var mine := _footprint_at(path_follow.progress + CAR_SPEED * t, hw, hl)
			var theirs: PackedVector2Array = other._footprint_at(other.path_follow.progress + other_speed * t, ohw, ohl)
			if _polys_overlap(mine, theirs):
				yield_target = other
				return true
			t += STEP
	return false


## Footprint (XZ rectangle) this car will have when it has travelled `offset` metres along its path.
func _footprint_at(offset: float, hw: float, hl: float) -> PackedVector2Array:
	var curve := _path.curve
	var length := curve.get_baked_length()
	var o := clampf(offset, 0.0, length)
	var p0 := _path.to_global(curve.sample_baked(o, true))
	var p1 := _path.to_global(curve.sample_baked(minf(o + 0.5, length), true))
	var h := Vector2(p1.x - p0.x, p1.z - p0.z)
	if h.length() < 0.01:
		h = Vector2(global_transform.basis.z.x, global_transform.basis.z.z)
	h = h.normalized()
	var perp := Vector2(-h.y, h.x)
	var c := Vector2(p0.x, p0.z)
	return PackedVector2Array([c - h * hl - perp * hw, c + h * hl - perp * hw, c + h * hl + perp * hw, c - h * hl + perp * hw])


## Separating-axis overlap test for two convex quads.
static func _polys_overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly in [a, b]:
		for i in 4:
			var e: Vector2 = poly[(i + 1) % 4] - poly[i]
			var axis := Vector2(-e.y, e.x).normalized()
			var amin := INF
			var amax := -INF
			for p in a:
				var d := axis.dot(p)
				amin = minf(amin, d)
				amax = maxf(amax, d)
			var bmin := INF
			var bmax := -INF
			for p in b:
				var d := axis.dot(p)
				bmin = minf(bmin, d)
				bmax = maxf(bmax, d)
			if amax < bmin or bmax < amin:
				return false
	return true


func _on_stop_sensor_area_entered(area):
	if area.is_in_group("car_stop") and not self.is_activated:
		is_moving = false
		_speed = 0.0
		is_waiting_for_player = true
