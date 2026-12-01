extends "res://System/mission_class.gd"
## Last mission of every day: walk back to the bus station and wait for the bus.
## The trigger zone is created at runtime as a child of the departure station, so it
## follows that prop wherever it is moved in the level.

const STATION_PATH := "SalteNavRegion/Map_Props/bus_station_leave"
const ZONE_CENTER := Vector3(0.5, 1.2, 1.3) # local to the station
const ZONE_SIZE := Vector3(3.5, 3.0, 7.0)

var _zone: Area3D


func _ready() -> void:
	set_physics_process(false)


func start_mission() -> void:
	if mission_status != MissionStatus.available:
		return
	mission_status = MissionStatus.started
	_build_zone()
	set_physics_process(true)
	emit_signal("mission_started_signal", "Return to the bus station. The last bus is coming.")


func mission_finished() -> void:
	if mission_status != MissionStatus.started:
		return
	mission_status = MissionStatus.finished
	set_physics_process(false)
	if is_instance_valid(_zone):
		_zone.queue_free()
	_zone = null
	emit_signal("mission_finished_signal", "The bus arrives without a sound.")


# Polling covers the case where the player is already standing in the zone when the mission starts.
func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_zone):
		return
	for body in _zone.get_overlapping_bodies():
		if body.is_in_group("player"):
			mission_finished()
			return


func _build_zone() -> void:
	if is_instance_valid(_zone):
		return
	var station := get_tree().current_scene.get_node_or_null(STATION_PATH)
	if station == null:
		push_warning("BusMission: bus station not found at %s" % STATION_PATH)
		return
	_zone = Area3D.new()
	_zone.name = "BusStationZone"
	_zone.collision_layer = 0
	_zone.collision_mask = 0xFFFFF # the player sits on a high layer; only the "player" group counts
	_zone.position = ZONE_CENTER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = ZONE_SIZE
	shape.shape = box
	_zone.add_child(shape)
	station.add_child(_zone)
