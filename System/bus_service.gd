extends Node
## Runs the bus that picks the player up at the end of a night and drops them off at the
## start of the next one. Buses drive along the level's two car lanes:
##   RoadPathLeft  -> passes the departure stop (bus_station_leave)
##   RoadPathRight -> passes the arrival stop   (bus_station_come)
## Everything here is visual; if a node is missing the calls simply return.

const BusScene = preload("res://Interact_obj/BUS/bus_vehicle.tscn")

const PICKUP_LANE := "Car_paths/RoadPathLeft"
const PICKUP_STATION := "SalteNavRegion/Map_Props/bus_station_leave"
const ARRIVAL_LANE := "Car_paths/RoadPathRight"
const ARRIVAL_STATION := "SalteNavRegion/Map_Props/bus_station_come"

const APPROACH_DISTANCE := 80.0 # where the pickup bus first shows up, before the stop
const APPROACH_TIME := 8.0
const LEAVE_TIME := 7.0

var _pickup_bus # bus.gd instances (kept untyped so their methods resolve)
var _arrival_bus


## The bus drives up to the departure stop and opens its door. Awaitable.
func arrive_for_pickup() -> void:
	var path := _lane(PICKUP_LANE)
	var station := _station(PICKUP_STATION)
	if path == null or station == null:
		return
	var stop := _stop_offset(path, station)
	var start := maxf(stop - APPROACH_DISTANCE, 0.0)
	_pickup_bus = _spawn_bus()
	await _pickup_bus.drive(path, start, stop, APPROACH_TIME, Tween.EASE_OUT)
	await _pickup_bus.open_door()


## The player has boarded: door closes and the bus pulls away. Not awaited by the caller.
func leave_with_player() -> void:
	var bus = _pickup_bus
	_pickup_bus = null
	var path := _lane(PICKUP_LANE)
	var station := _station(PICKUP_STATION)
	if bus == null or path == null or station == null:
		return
	await bus.close_door()
	var stop := _stop_offset(path, station)
	await bus.drive(path, stop, path.curve.get_baked_length(), LEAVE_TIME, Tween.EASE_IN)
	bus.queue_free()


## A bus is already waiting at the arrival stop with its door open (the player has just stepped off).
func park_at_arrival() -> void:
	var path := _lane(ARRIVAL_LANE)
	var station := _station(ARRIVAL_STATION)
	if path == null or station == null:
		return
	if is_instance_valid(_arrival_bus):
		_arrival_bus.queue_free()
	_arrival_bus = _spawn_bus()
	_arrival_bus.place_on_path(path, _stop_offset(path, station), false)
	_arrival_bus.set_door_open(true)


## After the drop-off the bus shuts its door and drives away down the road. Not awaited by the caller.
func leave_arrival() -> void:
	var bus = _arrival_bus
	_arrival_bus = null
	var path := _lane(ARRIVAL_LANE)
	var station := _station(ARRIVAL_STATION)
	if bus == null or path == null or station == null:
		return
	await bus.close_door()
	var stop := _stop_offset(path, station)
	await bus.drive(path, stop, path.curve.get_baked_length(), LEAVE_TIME, Tween.EASE_IN)
	bus.queue_free()


# --- helpers ---
func _spawn_bus():
	var bus = BusScene.instantiate()
	get_tree().current_scene.add_child(bus)
	return bus


func _lane(p: String) -> Path3D:
	return get_tree().current_scene.get_node_or_null(p) as Path3D


func _station(p: String) -> Node3D:
	return get_tree().current_scene.get_node_or_null(p) as Node3D


# Offset along the lane where the bus' CENTER must be so its door lines up with the shelter.
func _stop_offset(path: Path3D, station: Node3D) -> float:
	var spot := station.to_global(Vector3(2.0, 0.0, 1.3))
	var door_offset := path.curve.get_closest_offset(path.to_local(spot))
	return door_offset - 3.6 # the door is 3.6 m in front of the bus' center
