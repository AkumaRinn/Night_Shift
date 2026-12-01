class_name Hotbar
extends Control
## Single-slot hotbar: shows only the item the player is holding.
## PlayerController calls show_item("pump" | "canister" | "trash" | "flashlight"),
## or show_item("") when the hands are empty. Icons are drawn in code, no assets needed.

const NAMES := {
	"pump": "Cold Nozzle",
	"canister": "Canister",
	"trash": "Black Bag",
	"flashlight": "Lantern",
}

const FONT_SIZE := 13
const HudStyle = preload("res://UI/hud_style.gd")

var _item := ""
var _tween: Tween
var _panel: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	pivot_offset = size / 2.0
	resized.connect(func() -> void: pivot_offset = size / 2.0)

	_panel = StyleBoxFlat.new()
	_panel.bg_color = Color(0.035, 0.032, 0.028, 0.80)
	_panel.set_corner_radius_all(0)
	_panel.set_border_width_all(1)
	_panel.border_color = Color(0.52, 0.48, 0.40, 0.38)


func show_item(id: String) -> void:
	if id == _item:
		return
	_item = id
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if id.is_empty():
		_tween.tween_property(self, "modulate:a", 0.0, 0.15)
		_tween.tween_callback(func() -> void: visible = false)
		return
	visible = true
	queue_redraw()
	scale = Vector2(0.85, 0.85)
	_tween.set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.2)
	_tween.tween_property(self, "modulate:a", 1.0, 0.12)


func _draw() -> void:
	if _item.is_empty():
		return
	draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	# faint inner frame, like an old inventory plate
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color(0.52, 0.48, 0.40, 0.12), false, 1.0)

	var o := Vector2(size.x / 2.0, 30.0) # icon origin; icons are drawn within about +-34 px of it
	match _item:
		"pump":
			_draw_pump(o)
		"canister":
			_draw_canister(o)
		"trash":
			_draw_trash(o)
		"flashlight":
			_draw_flashlight(o)

	var font := HudStyle.font()
	var label: String = NAMES.get(_item, "")
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var pos := Vector2((size.x - w) / 2.0, size.y - 9.0)
	draw_string(font, pos + Vector2(0, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(0, 0, 0, 0.7))
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, HudStyle.TEXT)


func _p(o: Vector2, pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in pts:
		out.append(o + (v as Vector2))
	return out


func _draw_pump(o: Vector2) -> void:
	var rubber := Color(0.09, 0.085, 0.08)
	var body := Color(0.30, 0.29, 0.27)
	var green := Color(0.20, 0.23, 0.19)
	var steel := Color(0.58, 0.57, 0.53)
	var red := Color(0.40, 0.16, 0.10)
	draw_line(o + Vector2(-24, -2), o + Vector2(-34, 12), rubber, 4.0, true)
	draw_colored_polygon(_p(o, [Vector2(-16, 2), Vector2(-8, 2), Vector2(-12, 22), Vector2(-20, 22)]), rubber)
	draw_rect(Rect2(o + Vector2(-22, -8), Vector2(32, 12)), body)
	draw_rect(Rect2(o + Vector2(-6, -8), Vector2(6, 12)), green)
	draw_rect(Rect2(o + Vector2(10, -6), Vector2(6, 8)), rubber)
	draw_line(o + Vector2(16, -2), o + Vector2(34, -2), steel, 3.0, true)
	draw_line(o + Vector2(-14, 6), o + Vector2(-2, 8), red, 2.5, true)
	draw_polyline(_p(o, [Vector2(-4, 8), Vector2(-4, 14), Vector2(-12, 14)]), body, 1.5, true)


func _draw_canister(o: Vector2) -> void:
	var yellow := Color(0.43, 0.36, 0.19)
	var dark := Color(0.15, 0.12, 0.07)
	draw_rect(Rect2(o + Vector2(-16, -18), Vector2(32, 40)), yellow)
	draw_rect(Rect2(o + Vector2(-16, -18), Vector2(32, 40)), dark, false, 2.0)
	draw_rect(Rect2(o + Vector2(-8, -25), Vector2(14, 8)), yellow)
	draw_rect(Rect2(o + Vector2(-8, -25), Vector2(14, 8)), dark, false, 2.0)
	draw_rect(Rect2(o + Vector2(8, -26), Vector2(8, 8)), dark)
	draw_line(o + Vector2(-12, -8), o + Vector2(12, 16), dark, 2.0, true)
	draw_line(o + Vector2(12, -8), o + Vector2(-12, 16), dark, 2.0, true)


func _draw_trash(o: Vector2) -> void:
	var bag := Color(0.16, 0.16, 0.155)
	draw_circle(o + Vector2(0, 8), 16.0, bag)
	draw_circle(o + Vector2(-9, 10), 12.0, bag)
	draw_circle(o + Vector2(9, 10), 12.0, bag)
	draw_colored_polygon(_p(o, [Vector2(-6, -8), Vector2(6, -8), Vector2(10, -17), Vector2(-10, -17)]), bag)
	draw_line(o + Vector2(-8, -19), o + Vector2(8, -19), bag.lightened(0.2), 3.0, true)
	draw_circle(o + Vector2(-6, 4), 4.0, Color(1, 1, 1, 0.08))


func _draw_flashlight(o: Vector2) -> void:
	var metal := Color(0.26, 0.25, 0.23)
	var head := Color(0.38, 0.36, 0.32)
	draw_rect(Rect2(o + Vector2(-28, -5), Vector2(34, 10)), metal)
	draw_colored_polygon(_p(o, [Vector2(6, -6), Vector2(22, -12), Vector2(22, 12), Vector2(6, 6)]), head)
	draw_rect(Rect2(o + Vector2(-14, -8), Vector2(6, 3)), Color(0.40, 0.16, 0.10))
	draw_line(o + Vector2(22, -10), o + Vector2(22, 10), Color(0.78, 0.72, 0.52), 3.0, true)
	draw_colored_polygon(_p(o, [Vector2(24, -8), Vector2(36, -18), Vector2(36, 18), Vector2(24, 8)]),
		Color(0.80, 0.74, 0.55, 0.20))
