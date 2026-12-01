extends Node

const SprintBar = preload("res://Player/sprint_bar.gd")

@export var max_stamina := 100.0
@export var drain_rate := 7.0
@export var recover_rate := 10.0
@export var sprint_multiplier := 1.8

var stamina := max_stamina
var can_sprint := true

# The old stock ProgressBar is no longer shown; SprintBar (drawn in code) replaces it.
@onready var progressbar = $"../PlayerCanvas/ProgressBar"
@onready var canvas = $"../PlayerCanvas"
var _bar


func _ready():
	progressbar.visible = false
	_bar = SprintBar.new()
	canvas.add_child.call_deferred(_bar)


func update(delta: float, wants_sprint: bool, is_moving: bool) -> float:
	var multiplier := 1.0
	var charging := false

	if wants_sprint and is_moving and can_sprint:
		multiplier = sprint_multiplier
		stamina -= drain_rate * delta
		if stamina <= 0:
			stamina = 0
			can_sprint = false
	else:
		if stamina < max_stamina:
			charging = true
			stamina += recover_rate * delta
			if stamina >= max_stamina:
				stamina = max_stamina
				can_sprint = true
				charging = false

	_bar.set_state(stamina / max_stamina, charging, not can_sprint, stamina < max_stamina)
	return multiplier
