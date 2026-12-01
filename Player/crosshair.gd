class_name Crosshair
extends Control
## A small white dot in the middle of the screen. While the player sprints, a ring
## opens up around the dot; when they stop sprinting it closes back to just the dot.
## Reads `is_sprinting` from the player (PlayerMovement.gd).

@export var dot_radius := 2.0
@export var ring_radius := 11.0
@export var ring_width := 2.0
@export var speed := 12.0 ## how fast the ring opens and closes

var _t := 0.0 # 0 = just the dot, 1 = fully expanded
var _player: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player = get_parent().get_parent() # PlayerCanvas -> player


func _process(delta: float) -> void:
	var sprinting: bool = _player != null and bool(_player.get("is_sprinting"))
	var target := 1.0 if sprinting else 0.0
	var prev := _t
	_t = lerpf(_t, target, 1.0 - exp(-speed * delta))
	if absf(_t - target) < 0.005:
		_t = target
	if _t != prev:
		queue_redraw()


func _draw() -> void:
	# soft dark outline so the dot stays visible on bright backgrounds
	draw_circle(Vector2.ZERO, dot_radius + 1.0, Color(0, 0, 0, 0.35))
	draw_circle(Vector2.ZERO, dot_radius, Color.WHITE)
	if _t > 0.01:
		var r := lerpf(dot_radius + 1.0, ring_radius, _t)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(1, 1, 1, _t * 0.9), ring_width, true)
