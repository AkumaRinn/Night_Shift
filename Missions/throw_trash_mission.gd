class_name ThrowTrash extends Mission


func start_mission() -> void:
	trash_mission_flag = 1
	if mission_status == MissionStatus.available:
		mission_status = MissionStatus.started
		emit_signal("mission_started_signal", "Carry the black bag out. Do not look inside.")

func mission_finished() -> void:
	if mission_status == MissionStatus.started:
		mission_status = MissionStatus.finished
		emit_signal("mission_finished_signal", "Gone. For now.")
