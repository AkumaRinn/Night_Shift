extends Control
## Slim sprint bar, bottom-center, in dark greys.
##  - the fill eases toward the real stamina value, so it drains and refills smoothly
##  - while recharging, the fill slowly "breathes" in brightness
##  - after a full exhaustion (sprint locked until full) the breathing is dimmer and cooler
##  - fades in when stamina starts to change and fades out once it is full again
## Stamina.gd feeds it through set_state().

const BAR_SIZE := Vector2(220.0, 6.0)
const BOTTOM_MARGIN := 18.0

const TROUGH := Color(0.035, 0.035, 0.045, 0.62)
const EDGE := Color(0.62, 0.63, 0.7, 0.16)
const BREATH_SPEED := 0.55 # breaths per second while recharging (slow on purpose)

var _target := 1.0 # real stamina, 0..1
var _shown := 1.0 # smoothed value that is drawn
var _charging := false
var _exhausted := false
var _want_visible := false
var _alpha := 0.0
var _charge_mix := 0.0 # 0 = steady (draining), 1 = breathing (recharging)
var _phase := 0.0

var _trough_box := StyleBoxFlat.new()
var _fill_box := StyleBoxFlat.new()
var _shine_box := StyleBoxFlat.new()


func _ready() -> void:
	name = "SprintBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -BAR_SIZE.x / 2.0
	offset_right = BAR_SIZE.x / 2.0
	offset_top = -(BOTTOM_MARGIN + BAR_SIZE.y)
	offset_bottom = -BOTTOM_MARGIN
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	for sb in [_trough_box, _fill_box, _shine_box]:
		sb.set_corner_radius_all(int(BAR_SIZE.y / 2.0))
		sb.anti_aliasing = true
	_trough_box.set_border_width_all(1)
	_trough_box.shadow_color = Color(0, 0, 0, 0.35)
	_trough_box.shadow_size = 4


## ratio: stamina 0..1, charging: recovering right now, exhausted: sprint locked until full.
func set_state(ratio: float, charging: bool, exhausted: bool, show_bar: bool) -> void:
	_target = clampf(ratio, 0.0, 1.0)
	_charging = charging
	_exhausted = exhausted
	_want_visible = show_bar


func _process(delta: float) -> void:
	_shown = lerpf(_shown, _target, 1.0 - exp(-10.0 * delta))
	if absf(_shown - _target) < 0.0005:
		_shown = _target
	var fade_rate := 12.0 if _want_visible else 3.5 # quick in, slow out
	_alpha = lerpf(_alpha, 1.0 if _want_visible else 0.0, 1.0 - exp(-fade_rate * delta))
	_charge_mix = lerpf(_charge_mix, 1.0 if _charging else 0.0, 1.0 - exp(-3.0 * delta))
	if _charging:
		_phase += delta * BREATH_SPEED * TAU
	if _alpha > 0.003 or _want_visible:
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.003:
		return
	var rect := Rect2(Vector2.ZERO, BAR_SIZE)

	_trough_box.bg_color = Color(TROUGH, TROUGH.a * _alpha)
	_trough_box.border_color = Color(EDGE, EDGE.a * _alpha)
	_trough_box.shadow_color = Color(0, 0, 0, 0.35 * _alpha)
	draw_style_box(_trough_box, rect)

	var w := BAR_SIZE.x * _shown
	if w < 1.0:
		return
	w = maxf(w, BAR_SIZE.y) # keep the rounded end from collapsing

	# steady grey while draining; slow breathing between dim and bright while recharging
	var steady := 0.42
	var low := 0.18 if _exhausted else 0.26
	var high := 0.50 if _exhausted else 0.68
	var breath := 0.5 - 0.5 * cos(_phase) # 0..1, starts at the dim end
	var level := lerpf(steady, lerpf(low, high, breath), _charge_mix)
	var cool := 0.05 if _exhausted else 0.02 # a touch of blue in the grey
	var col := Color(level, level + cool * 0.5, level + cool, _alpha)

	_fill_box.bg_color = col
	draw_style_box(_fill_box, Rect2(Vector2.ZERO, Vector2(w, BAR_SIZE.y)))

	# thin highlight along the top half of the fill, for a little depth
	if w > BAR_SIZE.y:
		_shine_box.bg_color = Color(1, 1, 1, 0.09 * _alpha)
		draw_style_box(_shine_box, Rect2(Vector2(1.0, 1.0), Vector2(w - 2.0, BAR_SIZE.y * 0.4)))
