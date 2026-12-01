extends Node3D
## A city bus. Front is -Z, the passenger door is on the right-hand side (+X).
## The bus follows a Path3D (the level's car lanes), spins its wheels as it goes
## and can slide its door open and shut.

const WHEEL_RADIUS := 0.5
const DOOR_TRAVEL := 1.25 # how far the door panel slides back
const DOOR_AHEAD := 3.6 # the door sits this far in front of the bus' center

@onready var door: Node3D = $Door
@onready var wheels: Array = [$WheelFL, $WheelFR, $WheelRL, $WheelRR]

var _placed := false


## Puts the bus on the path at `offset` (meters along it), facing the direction of travel.
func place_on_path(path: Path3D, offset: float, spin_wheels: bool = true) -> void:
	var curve := path.curve
	var length := curve.get_baked_length()
	offset = clampf(offset, 0.0, length)
	var here := path.to_global(curve.sample_baked(offset))
	var heading: Vector3
	if offset + 1.0 <= length:
		heading = path.to_global(curve.sample_baked(offset + 1.0)) - here
	else:
		heading = here - path.to_global(curve.sample_baked(offset - 1.0))
	heading.y = 0.0
	if heading.length() < 0.001:
		heading = -global_transform.basis.z
	if spin_wheels and _placed:
		var moved := global_position.distance_to(here)
		for w in wheels:
			w.rotation.x -= moved / WHEEL_RADIUS
	look_at_from_position(here, here + heading, Vector3.UP)
	_placed = true


## Drives along `path` from one offset to another. Awaitable.
func drive(path: Path3D, from_offset: float, to_offset: float, duration: float, easing: Tween.EaseType) -> void:
	place_on_path(path, from_offset, false)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(easing)
	tw.tween_method(func(o: float) -> void: place_on_path(path, o), from_offset, to_offset, duration)
	await tw.finished


func open_door(duration: float = 0.9) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(door, "position:z", DOOR_TRAVEL, duration)
	await tw.finished


func close_door(duration: float = 0.9) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(door, "position:z", 0.0, duration)
	await tw.finished


## Snaps the door open without animating (for a bus that is already waiting).
func set_door_open(open: bool) -> void:
	door.position.z = DOOR_TRAVEL if open else 0.0
