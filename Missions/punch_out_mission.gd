class_name PunchOutMission extends Mission

func start_mission() -> void:
	punch_mission_flag = 1
	if mission_status == MissionStatus.available:
		mission_status = MissionStatus.started
		emit_signal("mission_started_signal", "Clock out. You made it through the night.")

func mission_finished() -> void:
	if mission_status == MissionStatus.started:
		mission_status = MissionStatus.finished
		emit_signal("mission_finished_signal", "The last bus will not wait.")
		SaveLoadAutoload.day_pass()
