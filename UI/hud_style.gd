extends RefCounted
## One shared look for all HUD text, tuned for a Silent Hill 2 feel:
## desaturated bone-white type with a hard shadow, grimy near-black plates with a thin
## ash frame, square corners, no color except a little rust. Nothing glows or rounds off.

const TEXT := Color(0.80, 0.77, 0.69) # aged bone
const TEXT_DIM := Color(0.55, 0.52, 0.46) # ash
const RUST := Color(0.45, 0.20, 0.13)
const SHADOW := Color(0.0, 0.0, 0.0, 0.9)
const PANEL_BG := Color(0.035, 0.032, 0.028, 0.72) # warm near-black
const PANEL_EDGE := Color(0.52, 0.48, 0.40, 0.30) # thin dirty frame

static var _font: Font


static func font() -> Font:
	if _font == null:
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray(["Garamond", "Palatino Linotype", "Georgia", "Cambria", "Times New Roman", "serif"])
		sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		var fv := FontVariation.new()
		fv.base_font = sys
		fv.spacing_glyph = 1
		_font = fv
	return _font


## A flat, square plate with a hairline frame.
static func panel(h: float = 16.0, v: float = 7.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


## Applies the look to a Label or RichTextLabel.
static func style(c: Control, size: int = 18, dim: bool = false, boxed: bool = true) -> void:
	var col := TEXT_DIM if dim else TEXT
	var box: StyleBox = StyleBoxEmpty.new()
	if boxed:
		box = panel()
	if c is RichTextLabel:
		var r := c as RichTextLabel
		r.add_theme_font_override("normal_font", font())
		r.add_theme_font_size_override("normal_font_size", size)
		r.add_theme_color_override("default_color", col)
		r.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
		r.add_theme_constant_override("outline_size", 2)
		r.add_theme_color_override("font_shadow_color", SHADOW)
		r.add_theme_constant_override("shadow_offset_x", 1)
		r.add_theme_constant_override("shadow_offset_y", 2)
		r.add_theme_stylebox_override("normal", box)
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_OFF
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif c is Label:
		var l := c as Label
		l.add_theme_font_override("font", font())
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", col)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override("outline_size", 2)
		l.add_theme_color_override("font_shadow_color", SHADOW)
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_stylebox_override("normal", box)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Pins a control to a screen anchor and lets it grow around that point to fit its text.
## ax/ay are 0..1 anchors; ox/oy are pixel offsets from that anchor.
static func place(c: Control, ax: float, ay: float, ox: float, oy: float, grow_h: int = Control.GROW_DIRECTION_BOTH, grow_v: int = Control.GROW_DIRECTION_END) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = ox
	c.offset_right = ox
	c.offset_top = oy
	c.offset_bottom = oy
	c.grow_horizontal = grow_h as Control.GrowDirection
	c.grow_vertical = grow_v as Control.GrowDirection
	c.size = Vector2.ZERO


## Slow, heavy fade-in whenever the control becomes visible.
static func fade_on_show(c: Control) -> void:
	c.visibility_changed.connect(func() -> void:
		if c.visible and c.is_inside_tree():
			c.modulate.a = 0.0
			c.create_tween().tween_property(c, "modulate:a", 1.0, 0.7))
