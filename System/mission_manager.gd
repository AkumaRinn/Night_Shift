class_name MissionManager extends Node

const HudStyle = preload("res://UI/hud_style.gd")
const BusMissionScript = preload("res://Missions/bus_mission.gd")
const BusServiceScript = preload("res://System/bus_service.gd")
const MAIN_MENU := "res://UI/main_menu.tscn"
const ARRIVAL_STATION := "SalteNavRegion/Map_Props/bus_station_come"
const ARRIVAL_SPOT := Vector3(0.5, 0.0, 1.3) # where the bus drops you, local to that station

# --- Self missions init ---
@onready var punch_in_mission: PunchMission = $PunchMission
@onready var fill_car_mission: FillCar = $FillCar
@onready var punch_out_mission: PunchOutMission = $PunchOutMission
@onready var throw_trash_mission: ThrowTrash = $ThrowTrash
var bus_mission: Mission # created in _ready
var bus_service # shows the bus that picks the player up / drops them off

# --- Mission split on days ---
# Every day is an ordered list of missions and ALWAYS ends with bus_mission:
# once the player is back at the bus station, the day is over (see _end_day).
var mission_index: int = 0
var day_1_missions: Array
var day_2_missions: Array
var all_missions: Array
var today_missions: Array
var current_mission
var previous_mission
var wait_interval := 2.0
var filled_cars = 0
var what_is_today: int = 0
var day_ending := false

var _layer: CanvasLayer
var _veil: ColorRect
var _title: Label

enum MissionStatus {
	blocked,
	available,
	started,
	reached_goal,
	finished,
}


func _ready():
	SaveLoadAutoload.day_changed.connect(get_the_next_day)

	bus_mission = BusMissionScript.new()
	bus_mission.name = "BusMission"
	add_child(bus_mission)
	bus_service = BusServiceScript.new()
	bus_service.name = "BusService"
	add_child(bus_service)

	# Init all possible missions and split them by days
	day_1_missions = [punch_in_mission, fill_car_mission, throw_trash_mission, punch_out_mission, bus_mission]
	day_2_missions = [punch_in_mission, throw_trash_mission, punch_out_mission, bus_mission]
	all_missions = [day_1_missions, day_2_missions]

	# If the game was saved at least once, load the day and the mission from the save file
	if FileAccess.file_exists("user://gamesave.tres"):
		var saved_game := load("user://gamesave.tres") as SavedGame
		if saved_game:
			what_is_today = saved_game.current_day
			mission_index = saved_game.mission_index_saved
	what_is_today = clampi(what_is_today, 0, all_missions.size() - 1)
	today_missions = all_missions[what_is_today]
	mission_index = clampi(mission_index, 0, today_missions.size() - 1)
	current_mission = today_missions[mission_index]

	# Keep the save system in step with what this manager loaded
	SaveLoadAutoload.game_day = what_is_today
	SaveLoadAutoload.mission_index_save = mission_index

	# Missions are shared between days, so connect each of them exactly once
	var connected: Array = []
	for day in all_missions:
		for m in day:
			if connected.has(m):
				continue
			connected.append(m)
			m.mission_manager = self
			m.mission_started_signal.connect(_on_mission_started)
			m.mission_finished_signal.connect(_on_mission_finished)

	current_mission.start_mission()


func _on_mission_started(text):
	MissionControl.mission_label.visible = true
	MissionControl.current_mission.visible = true
	MissionControl.current_mission.text = text


func _on_mission_finished(text):
	MissionControl.current_mission.text = text
	if mission_index >= today_missions.size() - 1:
		# That was the last mission of the day (the bus): it is coming right now
		_end_day()
		return
	await get_tree().create_timer(wait_interval).timeout
	start_next_mission()


func start_next_mission():
	previous_mission = current_mission
	previous_mission.mission_status = MissionStatus.blocked
	mission_index += 1
	if mission_index >= today_missions.size():
		mission_index = today_missions.size() - 1
		return
	current_mission = today_missions[mission_index]
	if current_mission.mission_status == MissionStatus.available:
		current_mission.start_mission()


#Func made only for the fill cars mission
func increment_fill_count():
	filled_cars += 1
	MissionControl.cars_filled.visible = true
	MissionControl.cars_filled.text = str(filled_cars) + "/5"
	if filled_cars == 5:
		await get_tree().create_timer(wait_interval).timeout
		MissionControl.cars_filled.visible = false
		current_mission.mission_finished()


# Called through SaveLoadAutoload.day_pass() -> day_changed
func get_the_next_day():
	what_is_today += 1
	mission_index = 0
	filled_cars = 0
	MissionControl.cars_filled.text = "0/5"
	MissionControl.cars_filled.visible = false
	if what_is_today >= all_missions.size():
		return
	today_missions = all_missions[what_is_today]
	for m in today_missions:
		m.mission_status = MissionStatus.available
	current_mission = today_missions[mission_index]
	current_mission.start_mission()


func on_save_game_no_arg():
	SaveLoadAutoload.mission_index_save = mission_index


# --- End of the day: the bus takes the player away, the next night begins ---
func _end_day() -> void:
	if day_ending:
		return
	day_ending = true
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var last_day := what_is_today + 1 >= all_missions.size()
	if player:
		player.set("can_move", false)
		player.velocity = Vector3.ZERO
	# The bus drives up to the stop and opens its door; the player steps on and the night ends
	await bus_service.arrive_for_pickup()
	await get_tree().create_timer(1.2).timeout
	bus_service.leave_with_player()
	_build_overlay()
	await _fade(1.0, 1.5)

	if last_day:
		_set_title("The nights are over.\nThe bus does not come back.")
		await _show_title(1.2)
		await get_tree().create_timer(5.0).timeout
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file(MAIN_MENU)
		return

	# The next night starts where the bus drops you off. day_pass() also saves the game.
	_teleport_to_arrival(player)
	bus_service.park_at_arrival()
	SaveLoadAutoload.day_pass()
	_set_title("Night %d" % (what_is_today + 1))
	await _show_title(1.0)
	await get_tree().create_timer(2.0).timeout
	await _hide_title(0.8)
	await _fade(0.0, 1.5)
	if player:
		player.set("can_move", true)
	# The bus that dropped the player off shuts its door and leaves
	await get_tree().create_timer(1.0).timeout
	bus_service.leave_arrival()
	_layer.queue_free()
	day_ending = false


func _teleport_to_arrival(player: Node3D) -> void:
	if player == null:
		return
	var station := get_tree().current_scene.get_node_or_null(ARRIVAL_STATION) as Node3D
	if station == null:
		return
	var spot := station.to_global(ARRIVAL_SPOT)
	player.global_position = Vector3(spot.x, player.global_position.y, spot.z)
	# Face the road, where the bus is waiting
	var toward_road := station.global_transform.basis.x
	player.rotation.y = atan2(-toward_road.x, -toward_road.z)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_veil = ColorRect.new()
	_veil.color = Color(0.01, 0.0, 0.03)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.modulate.a = 0.0
	_layer.add_child(_veil)
	_title = Label.new()
	HudStyle.style(_title, 34, false, false)
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.modulate.a = 0.0
	_layer.add_child(_title)


func _set_title(text: String) -> void:
	_title.text = text


func _fade(target: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_veil, "modulate:a", target, duration)
	await tw.finished


func _show_title(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, duration)
	await tw.finished


func _hide_title(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 0.0, duration)
	await tw.finished
