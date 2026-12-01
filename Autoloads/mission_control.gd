extends Node

const HudStyle = preload("res://UI/hud_style.gd")

@onready var mission_label: RichTextLabel = $Mission_Canvas/mission_label
@onready var current_mission: RichTextLabel = $Mission_Canvas/current_mission
@onready var cars_filled: RichTextLabel = $Mission_Canvas/cars_filled


# Mission text sits top-center: a small dim caption, with the objective in a pill below it.
# The car counter is a matching pill in the top-right corner.
func _ready() -> void:
	mission_label.text = "· tonight ·"
	HudStyle.style(mission_label, 13, true, false)
	HudStyle.place(mission_label, 0.5, 0.0, 0, 22)

	HudStyle.style(current_mission, 20)
	HudStyle.place(current_mission, 0.5, 0.0, 0, 44)

	HudStyle.style(cars_filled, 20)
	HudStyle.place(cars_filled, 1.0, 0.0, -36, 44, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)

	HudStyle.fade_on_show(mission_label)
	HudStyle.fade_on_show(current_mission)
	HudStyle.fade_on_show(cars_filled)
