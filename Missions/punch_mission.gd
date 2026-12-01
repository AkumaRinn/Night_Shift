class_name  PunchMission  extends Mission
	
func start_mission() -> void:
	punch_mission_flag = 1
	if mission_status == MissionStatus.available:
		mission_status = MissionStatus.started
		emit_signal("mission_started_signal", "Clock in. The night is waiting.")

func mission_finished() -> void:
	if mission_status == MissionStatus.started:
		mission_status = MissionStatus.finished
		emit_signal("mission_finished_signal", "Stay awake. Whatever you hear, stay awake.")
		
