class_name FillCar extends Mission


func start_mission() -> void:
	if mission_status == MissionStatus.available:
		mission_status = MissionStatus.started
		emit_signal("mission_started_signal", "Feed five cars. They will not say thank you.")

func mission_finished() -> void:
	if mission_status == MissionStatus.started:
		mission_status = MissionStatus.finished
		emit_signal("mission_finished_signal", "They drive off without a sound.")

func increment_count() -> void:
	mission_manager.increment_fill_count()
