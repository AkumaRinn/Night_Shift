class_name PhoneUI
extends Control
## iPhone-style in-game phone. Builds its whole UI from code (no assets needed).
##
## Setup: add a CanvasLayer to your HUD, add a Control child, attach this script.
## Press Tab (or call toggle()) to slide the phone in and out. Esc closes it.
##
## Game hooks:
##   phone.receive_message("Dispatch", "Come to the front desk.")
##   phone.set_game_time(23, 40)
##   phone.add_contact("Janitor")
##   phone.is_open()   # use it to block player look/movement while the phone is up

signal opened
signal closed
signal call_started(contact: String)
signal call_ended(contact: String, seconds: int)
signal message_sent(contact: String, text: String)
signal message_received(contact: String, text: String)
signal notes_changed(notes: Array)

@export var toggle_key: Key = KEY_TAB
@export var pause_game_while_open := false
@export var accent := Color("0a84ff")
@export var widget_caption := "NIGHT SHIFT"
@export var widget_subtitle := "Stay alert. Write everything down."

const PHONE_SIZE := Vector2(390, 800)
const BEZEL := 10.0
const STATUS_H := 54.0
const HOME_H := 30.0
const ICON := 60.0
const NOTES_PATH := "user://phone_notes.json"
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

var C_BG := Color("f2f2f7")
var NOTE_YELLOW := Color("e5a400")

var contacts: Array[String] = ["Dispatch", "Night Manager", "Mom", "Jess", "Security Desk"]
var conversations := {
	"Dispatch": [
		{"me": false, "text": "Your shift starts at 11. Don't be late."},
		{"me": true, "text": "On my way."},
	],
	"Mom": [
		{"me": false, "text": "Text me when you get there."},
	],
}
var notes: Array = []

var _apps: Array[Dictionary] = [
	{"id": "phone", "name": "Phone", "color": Color("30c24b"), "fg": Color.WHITE, "glyph": "phone", "dock": true},
	{"id": "messages", "name": "Messages", "color": Color("34c759"), "fg": Color.WHITE, "glyph": "message", "dock": true},
	{"id": "notes", "name": "Notes", "color": Color("ffd60a"), "fg": Color.WHITE, "glyph": "notes", "dock": true},
	{"id": "camera", "name": "Camera", "color": Color("d1d1d6"), "fg": Color("1c1c1e"), "glyph": "camera", "dock": true},
	{"id": "clock", "name": "Clock", "color": Color("111114"), "fg": Color.WHITE, "glyph": "clock", "dock": false},
	{"id": "maps", "name": "Maps", "color": Color("4cd964"), "fg": Color("ff3b30"), "glyph": "pin", "dock": false},
	{"id": "settings", "name": "Settings", "color": Color("8e8e93"), "fg": Color("d1d1d6"), "glyph": "gear", "dock": false},
]
var _palette: Array[Color] = [
	Color("ff6b6b"), Color("ff9f0a"), Color("30b0c7"), Color("5e5ce6"), Color("bf5af2"), Color("34c759"),
]

# runtime state
var _open := false
var _tween: Tween
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _we_paused := false
var _bold: FontVariation
var _phone: Control
var _screen: Control
var _pages := {}
var _page_dark := {}
var _current := ""
var _status_bar: Control
var _status_tween: Tween
var _clock_label: Label
var _widget_time: Label
var _clock_big: Label
var _home_bar_style: StyleBoxFlat
var _game_time := ""
var _unread := {}
var _msg_badge: Panel
var _msg_badge_label: Label

# banner
var _banner: PanelContainer
var _banner_title: Label
var _banner_body: Label
var _banner_tween: Tween
var _banner_contact := ""

# phone app
var _contacts_box: VBoxContainer
var _call_name: Label
var _call_status: Label
var _call_avatar_holder: CenterContainer
var _call_timer: Timer
var _call_seconds := 0
var _calling := ""

# messages app
var _msg_list_view: VBoxContainer
var _msg_list_box: VBoxContainer
var _thread_view: VBoxContainer
var _thread_title: Label
var _thread_box: VBoxContainer
var _thread_scroll: ScrollContainer
var _thread_input: LineEdit
var _active_thread := ""

# notes app
var _notes_list_view: VBoxContainer
var _notes_list_box: VBoxContainer
var _note_editor_view: VBoxContainer
var _note_edit: TextEdit
var _current_note := {}


# ---------------------------------------------------------------- lifecycle

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_bold = FontVariation.new()
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.7

	_load_notes()
	_build_phone()
	_build_home()
	_build_phone_app()
	_build_call_page()
	_build_messages_app()
	_build_notes_app()
	_build_clock_app()
	for app in _apps:
		if not _pages.has(app.id):
			_build_placeholder(app)
	_build_overlays()

	_call_timer = Timer.new()
	_call_timer.wait_time = 1.0
	_call_timer.timeout.connect(_on_call_tick)
	add_child(_call_timer)

	var clock := Timer.new()
	clock.wait_time = 1.0
	clock.autostart = true
	clock.timeout.connect(_tick)
	add_child(clock)

	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_page("home", false)
	_rebuild_contacts()
	_rebuild_messages_list()
	_rebuild_notes_list()
	_tick()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE and _open:
		close()
		get_viewport().set_input_as_handled()
	elif k.keycode == toggle_key:
		var f := get_viewport().gui_get_focus_owner()
		if _open and (f is LineEdit or f is TextEdit):
			return # let Tab work inside text fields
		toggle()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- public API

func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_game_while_open and not get_tree().paused:
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
		_we_paused = true
	_slide(true)
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_end_call()
	get_viewport().gui_release_focus()
	Input.mouse_mode = _prev_mouse
	if _we_paused:
		get_tree().paused = false
		_we_paused = false
	_slide(false)
	closed.emit()


func add_contact(contact_name: String) -> void:
	if not contacts.has(contact_name):
		contacts.append(contact_name)
		_rebuild_contacts()


func set_game_time(hour: int, minute: int) -> void:
	_game_time = "%d:%02d" % [hour, minute]
	_tick()


func receive_message(from: String, text: String) -> void:
	add_contact(from)
	_add_message(from, false, text)
	var viewing := _open and _current == "messages" and _thread_view.visible and _active_thread == from
	if not viewing:
		_unread[from] = int(_unread.get(from, 0)) + 1
		_refresh_badge()
		_rebuild_messages_list()
		if _open:
			_show_banner(from, text)
	message_received.emit(from, text)


func add_note(text: String) -> void:
	notes.push_front(_make_note(text))
	_save_notes()
	_rebuild_notes_list()
	notes_changed.emit(notes)


func open_conversation(contact: String) -> void:
	if not _open:
		open()
	_show_page("messages")
	_open_thread(contact)


# ---------------------------------------------------------------- phone shell

func _slide(to_open: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_phone, "position", _open_pos() if to_open else _closed_pos(), 0.45)
	if not to_open:
		_tween.tween_callback(func() -> void: visible = false)


func _open_pos() -> Vector2:
	return get_viewport_rect().size / 2.0 - PHONE_SIZE / 2.0


func _closed_pos() -> Vector2:
	var p := _open_pos()
	return Vector2(p.x, get_viewport_rect().size.y + PHONE_SIZE.y)


func _layout() -> void:
	if _phone == null:
		return
	var vp := get_viewport_rect().size
	var s: float = minf(1.0, (vp.y - 24.0) / PHONE_SIZE.y)
	_phone.scale = Vector2(s, s)
	_phone.pivot_offset = PHONE_SIZE / 2.0
	if _tween == null or not _tween.is_running():
		_phone.position = _open_pos() if _open else _closed_pos()


func _build_phone() -> void:
	_phone = Control.new()
	_phone.size = PHONE_SIZE
	_phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_phone)

	var body := Panel.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _box(Color("0d0d10"), 56)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 32
	body.add_theme_stylebox_override("panel", sb)
	_phone.add_child(body)
	_fill(body)

	# The screen is a rounded panel that clips everything inside it to its
	# rounded shape (radius = bezel radius minus bezel width, so it matches the frame).
	var screen_panel := Panel.new()
	screen_panel.add_theme_stylebox_override("panel", _box(Color.BLACK, 46))
	screen_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	screen_panel.position = Vector2(BEZEL, BEZEL)
	screen_panel.size = PHONE_SIZE - Vector2(BEZEL, BEZEL) * 2.0
	screen_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen = screen_panel
	_phone.add_child(_screen)


func _build_overlays() -> void:
	var w := _screen.size.x
	var h := _screen.size.y

	# status bar
	_status_bar = Control.new()
	_status_bar.size = Vector2(w, STATUS_H)
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_status_bar)
	_clock_label = _label("9:41", 16, Color.WHITE, true)
	_clock_label.position = Vector2(34, 16)
	_status_bar.add_child(_clock_label)
	for i in 4:
		var bar := ColorRect.new()
		bar.color = Color.WHITE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bh := 4.0 + i * 2.0
		bar.size = Vector2(3, bh)
		bar.position = Vector2(w - 74 + i * 5, 29 - bh)
		_status_bar.add_child(bar)
	var batt := Panel.new()
	batt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bs := _box(Color(0, 0, 0, 0), 4)
	bs.draw_center = false
	bs.set_border_width_all(1)
	bs.border_color = Color(1, 1, 1, 0.55)
	batt.add_theme_stylebox_override("panel", bs)
	batt.size = Vector2(25, 12)
	batt.position = Vector2(w - 46, 23)
	_status_bar.add_child(batt)
	var fill := ColorRect.new()
	fill.color = Color.WHITE
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.size = Vector2(19, 6)
	fill.position = Vector2(w - 43, 26)
	_status_bar.add_child(fill)
	var cap := ColorRect.new()
	cap.color = Color(1, 1, 1, 0.55)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size = Vector2(2, 4)
	cap.position = Vector2(w - 20, 27)
	_status_bar.add_child(cap)

	# notification banner
	_banner = PanelContainer.new()
	var bsb := _box(Color(1, 1, 1, 0.96), 22)
	bsb.set_content_margin_all(12)
	bsb.shadow_color = Color(0, 0, 0, 0.3)
	bsb.shadow_size = 12
	_banner.add_theme_stylebox_override("panel", bsb)
	_banner.custom_minimum_size = Vector2(w - 24, 62)
	_banner.size = Vector2(w - 24, 62)
	_banner.position = Vector2(12, -120)
	_banner.gui_input.connect(_on_banner_input)
	var bh_box := HBoxContainer.new()
	bh_box.add_theme_constant_override("separation", 10)
	bh_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bicon := Panel.new()
	bicon.custom_minimum_size = Vector2(36, 36)
	bicon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bicon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bicon.add_theme_stylebox_override("panel", _box(Color("34c759"), 9))
	var bg := Glyph.new("message", Color.WHITE, Color("34c759"))
	bicon.add_child(bg)
	_fill(bg)
	bh_box.add_child(bicon)
	var btxt := VBoxContainer.new()
	btxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btxt.add_theme_constant_override("separation", 0)
	btxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_title = _label("", 15, Color.BLACK, true)
	_banner_body = _label("", 14, Color("3c3c43"))
	_banner_body.clip_text = true
	_banner_body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btxt.add_child(_banner_title)
	btxt.add_child(_banner_body)
	bh_box.add_child(btxt)
	_banner.add_child(bh_box)
	_screen.add_child(_banner)

	# home indicator
	var hb := Panel.new()
	_home_bar_style = _box(Color.WHITE, 3)
	hb.add_theme_stylebox_override("panel", _home_bar_style)
	hb.size = Vector2(134, 5)
	hb.position = Vector2((w - 134) / 2.0, h - 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(hb)
	var hit := _press_button(Color(0, 0, 0, 0))
	hit.size = Vector2(220, 30)
	hit.position = Vector2((w - 220) / 2.0, h - 30)
	hit.pressed.connect(_go_home)
	_screen.add_child(hit)

	# dynamic island + bezel frame (drawn over the screen to round its corners)
	var island := Panel.new()
	island.add_theme_stylebox_override("panel", _box(Color.BLACK, 16))
	island.size = Vector2(108, 32)
	island.position = Vector2((PHONE_SIZE.x - 108) / 2.0, BEZEL + 10)
	island.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone.add_child(island)

	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := _box(Color(0, 0, 0, 0), 56)
	fs.draw_center = false
	fs.set_border_width_all(int(BEZEL))
	fs.border_color = Color("0d0d10")
	frame.add_theme_stylebox_override("panel", fs)
	_phone.add_child(frame)
	_fill(frame)


func _tick() -> void:
	var t := _game_time
	if t.is_empty():
		var d := Time.get_time_dict_from_system()
		t = "%d:%02d" % [d.hour, d.minute]
	if _clock_label:
		_clock_label.text = t
	if _widget_time:
		_widget_time.text = t
	if _clock_big:
		_clock_big.text = t


# ---------------------------------------------------------------- navigation

func _new_page(id: String, bg: Color, dark_status: bool) -> Control:
	var p := Control.new()
	p.name = id.capitalize()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.visible = false
	_screen.add_child(p)
	_fill(p)
	if bg.a > 0.0:
		var r := ColorRect.new()
		r.color = bg
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(r)
		_fill(r)
	_pages[id] = p
	_page_dark[id] = dark_status
	return p


func _content(page: Control) -> VBoxContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_top", int(STATUS_H))
	m.add_theme_constant_override("margin_bottom", int(HOME_H) + 4)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	page.add_child(m)
	_fill(m)
	return v


func _show_page(id: String, animate: bool = true) -> void:
	if not _pages.has(id) or id == _current:
		return
	for k in _pages:
		(_pages[k] as Control).visible = false
	var page: Control = _pages[id]
	page.visible = true
	_current = id
	_apply_status(bool(_page_dark[id]))
	if animate:
		page.pivot_offset = _screen.size / 2.0
		page.scale = Vector2(0.92, 0.92) if id != "home" else Vector2(1.06, 1.06)
		page.modulate.a = 0.0
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(page, "scale", Vector2.ONE, 0.28)
		tw.tween_property(page, "modulate:a", 1.0, 0.2)
	else:
		page.scale = Vector2.ONE
		page.modulate.a = 1.0


func _apply_status(dark: bool) -> void:
	if _status_bar == null:
		return
	if _status_tween:
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_property(_status_bar, "modulate", Color.BLACK if dark else Color.WHITE, 0.2)
	_home_bar_style.bg_color = Color(0, 0, 0, 0.85) if dark else Color(1, 1, 1, 0.9)


func _go_home() -> void:
	if not _calling.is_empty():
		_end_call()
	_show_page("home")


# ---------------------------------------------------------------- home screen

func _build_home() -> void:
	var wall := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color("14173a"))
	g.set_offset(0, 0.0)
	g.set_color(1, Color("e4584a"))
	g.set_offset(1, 1.0)
	g.add_point(0.55, Color("6a2c8c"))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.2, 0.0)
	tex.fill_to = Vector2(0.8, 1.0)
	tex.width = 128
	tex.height = 256
	wall.texture = tex
	wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wall.stretch_mode = TextureRect.STRETCH_SCALE
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(wall)
	_fill(wall)

	var page := _new_page("home", Color(0, 0, 0, 0), false)
	var w := _screen.size.x
	var h := _screen.size.y

	# widget
	var widget := PanelContainer.new()
	var wsb := _box(Color(1, 1, 1, 0.16), 26)
	wsb.set_content_margin_all(18)
	widget.add_theme_stylebox_override("panel", wsb)
	widget.custom_minimum_size = Vector2(w - 32, 132)
	widget.position = Vector2(16, 72)
	widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 0)
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(_label(widget_caption, 12, Color(1, 1, 1, 0.65), true))
	_widget_time = _label("9:41", 58, Color.WHITE, true)
	wv.add_child(_widget_time)
	wv.add_child(_label(widget_subtitle, 14, Color(1, 1, 1, 0.8)))
	widget.add_child(wv)
	page.add_child(widget)

	# app grid
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 20)
	grid.custom_minimum_size = Vector2(w - 28, 0)
	grid.position = Vector2(14, 236)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)

	# dock
	var dock := PanelContainer.new()
	var dsb := _box(Color(1, 1, 1, 0.22), 32)
	dsb.set_content_margin_all(12)
	dock.add_theme_stylebox_override("panel", dsb)
	dock.custom_minimum_size = Vector2(w - 24, 88)
	dock.position = Vector2(12, h - 88 - 24)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dh := HBoxContainer.new()
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	dh.add_theme_constant_override("separation", 22)
	dh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(dh)
	page.add_child(dock)

	for app in _apps:
		if app.dock:
			dh.add_child(_app_icon(app, false))
		else:
			grid.add_child(_app_icon(app, true))


func _app_icon(app: Dictionary, show_label: bool) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := Button.new()
	b.custom_minimum_size = Vector2(ICON, ICON)
	b.focus_mode = Control.FOCUS_NONE
	var base: Color = app.color
	b.add_theme_stylebox_override("normal", _box(base, 15))
	b.add_theme_stylebox_override("hover", _box(base, 15))
	b.add_theme_stylebox_override("pressed", _box(base.darkened(0.25), 15))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var gl := Glyph.new(app.glyph, app.fg, base)
	b.add_child(gl)
	_fill(gl)
	b.pressed.connect(_show_page.bind(app.id))
	holder.add_child(b)
	col.add_child(holder)
	if show_label:
		var l := _label(app.name, 11, Color.WHITE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(l)
	if app.id == "messages":
		_msg_badge = Panel.new()
		_msg_badge.add_theme_stylebox_override("panel", _box(Color("ff3b30"), 11))
		_msg_badge.size = Vector2(22, 22)
		_msg_badge.position = Vector2(ICON - 14, -8)
		_msg_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_msg_badge.visible = false
		_msg_badge_label = _label("1", 13, Color.WHITE, true)
		_msg_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_msg_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_msg_badge.add_child(_msg_badge_label)
		_fill(_msg_badge_label)
		b.add_child(_msg_badge)
	return col


# ---------------------------------------------------------------- phone app

func _build_phone_app() -> void:
	var page := _new_page("phone", C_BG, true)
	var v := _content(page)
	v.add_child(_large_title("Contacts"))
	var sc := _scroll()
	v.add_child(sc)
	var m := _margin(16, 4, 16, 16)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	var card := _card()
	m.add_child(card)
	_contacts_box = VBoxContainer.new()
	_contacts_box.add_theme_constant_override("separation", 0)
	_contacts_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_contacts_box)


func _rebuild_contacts() -> void:
	if _contacts_box == null:
		return
	_clear(_contacts_box)
	for i in contacts.size():
		var c: String = contacts[i]
		var inner := _margin(14, 0, 14, 0)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.add_child(_avatar(c, 40))
		var nm := _label(c, 17, Color.BLACK)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(nm)
		var ph := Glyph.new("phone", Color("30c24b"), Color.WHITE)
		ph.custom_minimum_size = Vector2(26, 26)
		ph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(ph)
		inner.add_child(hb)
		_contacts_box.add_child(_row(inner, 60, _start_call.bind(c), i == 0, i == contacts.size() - 1))
		if i < contacts.size() - 1:
			_contacts_box.add_child(_separator(66))


func _build_call_page() -> void:
	var page := _new_page("call", Color("1c1c1e"), false)
	var v := _content(page)
	v.add_child(_spacer(70))
	_call_name = _label("", 32, Color.WHITE, true)
	_call_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_call_name)
	_call_status = _label("calling...", 18, Color(1, 1, 1, 0.6))
	_call_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_call_status)
	v.add_child(_spacer(40))
	_call_avatar_holder = CenterContainer.new()
	_call_avatar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_call_avatar_holder)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grow)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var end := Button.new()
	end.custom_minimum_size = Vector2(72, 72)
	end.focus_mode = Control.FOCUS_NONE
	end.add_theme_stylebox_override("normal", _box(Color("ff3b30"), 36))
	end.add_theme_stylebox_override("hover", _box(Color("ff3b30"), 36))
	end.add_theme_stylebox_override("pressed", _box(Color("c92a20"), 36))
	end.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var eg := Glyph.new("phone", Color.WHITE, Color("ff3b30"), deg_to_rad(135.0))
	end.add_child(eg)
	_fill(eg)
	end.pressed.connect(_end_call)
	cc.add_child(end)
	v.add_child(cc)
	v.add_child(_spacer(36))


func _start_call(who: String) -> void:
	_calling = who
	_call_seconds = -2
	_call_name.text = who
	_call_status.text = "calling..."
	_clear(_call_avatar_holder)
	_call_avatar_holder.add_child(_avatar(who, 120))
	_show_page("call")
	_call_timer.start()
	call_started.emit(who)


func _on_call_tick() -> void:
	_call_seconds += 1
	if _call_seconds >= 0:
		_call_status.text = "%02d:%02d" % [floori(_call_seconds / 60.0), _call_seconds % 60]


func _end_call() -> void:
	if _calling.is_empty():
		return
	_call_timer.stop()
	var who := _calling
	_calling = ""
	call_ended.emit(who, maxi(_call_seconds, 0))
	_show_page("phone")


# ---------------------------------------------------------------- messages app

func _build_messages_app() -> void:
	var page := _new_page("messages", Color.WHITE, true)
	var v := _content(page)

	# conversation list
	_msg_list_view = VBoxContainer.new()
	_msg_list_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_msg_list_view.add_theme_constant_override("separation", 0)
	_msg_list_view.add_child(_large_title("Messages"))
	var sc := _scroll()
	_msg_list_view.add_child(sc)
	_msg_list_box = VBoxContainer.new()
	_msg_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_list_box.add_theme_constant_override("separation", 0)
	sc.add_child(_msg_list_box)
	v.add_child(_msg_list_view)

	# thread
	_thread_view = VBoxContainer.new()
	_thread_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thread_view.add_theme_constant_override("separation", 0)
	_thread_view.visible = false
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = 46
	var back := _back_button("Messages", accent, _close_thread)
	back.custom_minimum_size.x = 100
	_thread_title = _label("", 17, Color.BLACK, true)
	_thread_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thread_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pad := Control.new()
	pad.custom_minimum_size.x = 100
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(back)
	head.add_child(_thread_title)
	head.add_child(pad)
	_thread_view.add_child(head)
	_thread_view.add_child(_separator(0))

	_thread_scroll = _scroll()
	_thread_view.add_child(_thread_scroll)
	var tm := _margin(12, 10, 12, 10)
	tm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread_scroll.add_child(tm)
	_thread_box = VBoxContainer.new()
	_thread_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread_box.add_theme_constant_override("separation", 6)
	tm.add_child(_thread_box)

	var input_m := _margin(10, 6, 10, 6)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 8)
	_thread_input = LineEdit.new()
	_thread_input.placeholder_text = "Message"
	_thread_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread_input.custom_minimum_size.y = 38
	var lsb := _box(C_BG, 19)
	lsb.content_margin_left = 14
	lsb.content_margin_right = 14
	_thread_input.add_theme_stylebox_override("normal", lsb)
	_thread_input.add_theme_stylebox_override("focus", lsb)
	_thread_input.add_theme_color_override("font_color", Color.BLACK)
	_thread_input.add_theme_color_override("font_placeholder_color", Color("8e8e93"))
	_thread_input.add_theme_color_override("caret_color", accent)
	_thread_input.add_theme_font_size_override("font_size", 15)
	_thread_input.text_submitted.connect(func(_t: String) -> void: _send_message())
	var send := _icon_button("up", accent, Color.WHITE, 36)
	send.pressed.connect(_send_message)
	ih.add_child(_thread_input)
	ih.add_child(send)
	input_m.add_child(ih)
	_thread_view.add_child(input_m)
	v.add_child(_thread_view)


func _rebuild_messages_list() -> void:
	if _msg_list_box == null:
		return
	_clear(_msg_list_box)
	var names: Array = conversations.keys()
	names.reverse() # most recent first
	for n in names:
		var contact: String = n
		var msgs: Array = conversations[contact]
		var preview := ""
		if not msgs.is_empty():
			preview = msgs[msgs.size() - 1].text
		var inner := _margin(16, 0, 16, 0)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.add_child(_avatar(contact, 48))
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tv.add_theme_constant_override("separation", 1)
		tv.add_child(_label(contact, 16, Color.BLACK, true))
		var pv := _label(preview, 14, Color("8e8e93"))
		pv.clip_text = true
		pv.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(pv)
		hb.add_child(tv)
		if int(_unread.get(contact, 0)) > 0:
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(12, 12)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.add_theme_stylebox_override("panel", _box(accent, 6))
			hb.add_child(dot)
		inner.add_child(hb)
		_msg_list_box.add_child(_row(inner, 68, _open_thread.bind(contact)))
		_msg_list_box.add_child(_separator(76))


func _open_thread(contact: String) -> void:
	_active_thread = contact
	_unread[contact] = 0
	_refresh_badge()
	_thread_title.text = contact
	_rebuild_thread()
	_msg_list_view.visible = false
	_thread_view.visible = true
	_rebuild_messages_list()


func _close_thread() -> void:
	_active_thread = ""
	get_viewport().gui_release_focus()
	_thread_view.visible = false
	_msg_list_view.visible = true


func _rebuild_thread() -> void:
	_clear(_thread_box)
	var msgs: Array = conversations.get(_active_thread, [])
	for m in msgs:
		_thread_box.add_child(_bubble_row(m.text, m.me))
	_scroll_bottom()


func _scroll_bottom() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_thread_scroll.scroll_vertical = int(_thread_scroll.get_v_scroll_bar().max_value)


func _bubble_row(text: String, me: bool) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bubble := PanelContainer.new()
	var sb := _box(accent if me else Color("e9e9eb"), 18)
	sb.content_margin_left = 13
	sb.content_margin_right = 13
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	bubble.add_theme_stylebox_override("panel", sb)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(text, 15, Color.WHITE if me else Color.BLACK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tw := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	l.custom_minimum_size.x = minf(tw + 4.0, 230.0)
	bubble.add_child(l)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if me:
		row.add_child(spacer)
		row.add_child(bubble)
	else:
		row.add_child(bubble)
		row.add_child(spacer)
	return row


func _add_message(contact: String, me: bool, text: String) -> void:
	var arr: Array = conversations.get(contact, [])
	conversations.erase(contact)
	arr.append({"me": me, "text": text})
	conversations[contact] = arr # re-insert so it sorts as most recent
	if _active_thread == contact and _thread_view.visible:
		_thread_box.add_child(_bubble_row(text, me))
		_scroll_bottom()
	_rebuild_messages_list()


func _send_message() -> void:
	var text := _thread_input.text.strip_edges()
	if text.is_empty() or _active_thread.is_empty():
		return
	_thread_input.clear()
	_add_message(_active_thread, true, text)
	message_sent.emit(_active_thread, text)
	_thread_input.grab_focus()


func _refresh_badge() -> void:
	var total := 0
	for k in _unread:
		total += int(_unread[k])
	if _msg_badge:
		_msg_badge.visible = total > 0
		_msg_badge_label.text = str(total)


func _show_banner(title: String, body: String) -> void:
	_banner_contact = title
	_banner_title.text = title
	_banner_body.text = body
	if _banner_tween:
		_banner_tween.kill()
	_banner.position.y = -120.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "position:y", 46.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(3.2)
	_banner_tween.tween_property(_banner, "position:y", -120.0, 0.3).set_ease(Tween.EASE_IN)


func _on_banner_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _banner_contact.is_empty():
		if _banner_tween:
			_banner_tween.kill()
		_banner.position.y = -120.0
		_show_page("messages")
		_open_thread(_banner_contact)


# ---------------------------------------------------------------- notes app

func _build_notes_app() -> void:
	var page := _new_page("notes", C_BG, true)
	var v := _content(page)

	# list
	_notes_list_view = VBoxContainer.new()
	_notes_list_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notes_list_view.add_theme_constant_override("separation", 0)
	var head := HBoxContainer.new()
	var title := _large_title("Notes")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var add := _icon_button("plus", NOTE_YELLOW, Color.WHITE, 36)
	add.pressed.connect(_new_note)
	var am := _margin(0, 8, 18, 0)
	am.add_child(add)
	head.add_child(am)
	_notes_list_view.add_child(head)
	var sc := _scroll()
	_notes_list_view.add_child(sc)
	var m := _margin(16, 4, 16, 16)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	var card := _card()
	m.add_child(card)
	_notes_list_box = VBoxContainer.new()
	_notes_list_box.add_theme_constant_override("separation", 0)
	_notes_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_notes_list_box)
	v.add_child(_notes_list_view)

	# editor
	_note_editor_view = VBoxContainer.new()
	_note_editor_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_note_editor_view.add_theme_constant_override("separation", 0)
	_note_editor_view.visible = false
	var eh := HBoxContainer.new()
	eh.custom_minimum_size.y = 46
	var back := _back_button("Notes", NOTE_YELLOW, _close_note)
	back.custom_minimum_size.x = 100
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var trash := _icon_button("trash", Color(0, 0, 0, 0), NOTE_YELLOW, 40)
	trash.pressed.connect(_delete_note)
	var tm := _margin(0, 3, 10, 3)
	tm.add_child(trash)
	eh.add_child(back)
	eh.add_child(grow)
	eh.add_child(tm)
	_note_editor_view.add_child(eh)

	_note_edit = TextEdit.new()
	_note_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_note_edit.placeholder_text = "Start typing"
	_note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note_edit.caret_blink = true
	var esb := StyleBoxFlat.new()
	esb.bg_color = Color(0, 0, 0, 0)
	esb.set_content_margin_all(20)
	_note_edit.add_theme_stylebox_override("normal", esb)
	_note_edit.add_theme_stylebox_override("focus", esb)
	_note_edit.add_theme_stylebox_override("read_only", esb)
	_note_edit.add_theme_color_override("font_color", Color.BLACK)
	_note_edit.add_theme_color_override("font_placeholder_color", Color("b0b0b5"))
	_note_edit.add_theme_color_override("caret_color", NOTE_YELLOW)
	_note_edit.add_theme_color_override("selection_color", Color(NOTE_YELLOW, 0.35))
	_note_edit.add_theme_font_size_override("font_size", 18)
	_note_edit.text_changed.connect(_on_note_changed)
	_note_editor_view.add_child(_note_edit)
	v.add_child(_note_editor_view)


func _make_note(text: String) -> Dictionary:
	return {
		"id": int(Time.get_unix_time_from_system() * 1000.0) + randi() % 1000,
		"text": text,
		"modified": int(Time.get_unix_time_from_system()),
	}


func _rebuild_notes_list() -> void:
	if _notes_list_box == null:
		return
	_clear(_notes_list_box)
	if notes.is_empty():
		var empty := _margin(20, 24, 20, 24)
		var el := _label("No notes yet. Tap + to write one.", 15, Color("8e8e93"))
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_child(el)
		_notes_list_box.add_child(empty)
		return
	for i in notes.size():
		var n: Dictionary = notes[i]
		var lines: PackedStringArray = String(n.text).strip_edges().split("\n", false)
		var ttl := "New Note" if lines.is_empty() else lines[0]
		var sub := "No additional text" if lines.size() < 2 else lines[1]
		var d := Time.get_date_dict_from_unix_time(int(n.modified))
		var when := "%s %d" % [MONTHS[int(d.month) - 1], int(d.day)]
		var inner := _margin(16, 0, 16, 0)
		var tv := VBoxContainer.new()
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tv.add_theme_constant_override("separation", 1)
		var tl := _label(ttl, 16, Color.BLACK, true)
		tl.clip_text = true
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(tl)
		var sl := _label("%s   %s" % [when, sub], 13, Color("8e8e93"))
		sl.clip_text = true
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(sl)
		inner.add_child(tv)
		_notes_list_box.add_child(_row(inner, 62, _open_note.bind(int(n.id)), i == 0, i == notes.size() - 1))
		if i < notes.size() - 1:
			_notes_list_box.add_child(_separator(16))


func _find_note(id: int) -> Dictionary:
	for n in notes:
		if int(n.id) == id:
			return n
	return {}


func _new_note() -> void:
	var n := _make_note("")
	notes.push_front(n)
	_open_note(int(n.id))


func _open_note(id: int) -> void:
	_current_note = _find_note(id)
	if _current_note.is_empty():
		return
	_note_edit.text = _current_note.text
	_notes_list_view.visible = false
	_note_editor_view.visible = true
	if String(_current_note.text).is_empty():
		_note_edit.grab_focus()


func _on_note_changed() -> void:
	if _current_note.is_empty():
		return
	_current_note.text = _note_edit.text
	_current_note.modified = int(Time.get_unix_time_from_system())
	_save_notes()
	notes_changed.emit(notes)


func _close_note() -> void:
	get_viewport().gui_release_focus()
	if not _current_note.is_empty() and String(_current_note.text).strip_edges().is_empty():
		notes.erase(_current_note)
	_current_note = {}
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.modified) > int(b.modified))
	_save_notes()
	_rebuild_notes_list()
	_note_editor_view.visible = false
	_notes_list_view.visible = true


func _delete_note() -> void:
	if not _current_note.is_empty():
		notes.erase(_current_note)
		_current_note = {}
		_note_edit.text = ""
	_close_note()
	notes_changed.emit(notes)


func _save_notes() -> void:
	var f := FileAccess.open(NOTES_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(notes))


func _load_notes() -> void:
	if FileAccess.file_exists(NOTES_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTES_PATH))
		if parsed is Array:
			for n in parsed:
				if n is Dictionary and n.has("text"):
					notes.append({
						"id": int(n.get("id", 0)),
						"text": String(n.text),
						"modified": int(n.get("modified", 0)),
					})
			return
	notes = [_make_note("Shift checklist\n- Check the cameras\n- Lock the back door\n- Don't go in room 4")]


# ---------------------------------------------------------------- clock + placeholder apps

func _build_clock_app() -> void:
	var page := _new_page("clock", Color.BLACK, false)
	var v := _content(page)
	v.add_child(_spacer(120))
	_clock_big = _label("9:41", 84, Color.WHITE, true)
	_clock_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_clock_big)
	var sub := _label("Night shift", 18, Color(1, 1, 1, 0.5))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)


func _build_placeholder(app: Dictionary) -> void:
	var page := _new_page(app.id, C_BG, true)
	var v := _content(page)
	v.add_child(_spacer(260))
	var t := _label(app.name, 28, Color.BLACK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := _label("Nothing here yet.", 16, Color("8e8e93"))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)


# ---------------------------------------------------------------- UI helpers

func _fill(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _box(color: Color, radius: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	return sb


func _label(text: String, font_size: int = 16, color: Color = Color.BLACK, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", _bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _margin(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _separator(inset: int) -> Control:
	var m := _margin(inset, 0, 0, 0)
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 0.09)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(r)
	return m


func _large_title(text: String) -> MarginContainer:
	var m := _margin(20, 6, 20, 8)
	m.add_child(_label(text, 34, Color.BLACK, true))
	return m


func _card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color.WHITE, 14))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


func _scroll() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	return sc


func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


func _press_button(pressed_color: Color = Color(0, 0, 0, 0.08), top_radius: int = 0, bottom_radius: int = 0) -> Button:
	var b := Button.new()
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("focus", empty)
	var ps := _box(pressed_color)
	ps.corner_radius_top_left = top_radius
	ps.corner_radius_top_right = top_radius
	ps.corner_radius_bottom_left = bottom_radius
	ps.corner_radius_bottom_right = bottom_radius
	b.add_theme_stylebox_override("pressed", ps)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b


func _row(content: Control, height: float, on_press: Callable, first: bool = false, last: bool = false) -> Button:
	var b := _press_button(Color(0, 0, 0, 0.08), 14 if first else 0, 14 if last else 0)
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_child(content)
	_fill(content)
	_ignore_mouse(content)
	b.pressed.connect(on_press)
	return b


func _icon_button(kind: String, bg: Color, fg: Color, d: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(d, d)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(bg, d / 2.0))
	b.add_theme_stylebox_override("hover", _box(bg, d / 2.0))
	b.add_theme_stylebox_override("pressed", _box(bg.darkened(0.2) if bg.a > 0.0 else Color(0, 0, 0, 0.08), d / 2.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var g := Glyph.new(kind, fg, bg)
	b.add_child(g)
	_fill(g)
	return b


func _back_button(text: String, color: Color, on_press: Callable) -> Button:
	var b := _press_button(Color(0, 0, 0, 0))
	b.custom_minimum_size = Vector2(90, 44)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	var m := _margin(10, 0, 0, 0)
	var g := Glyph.new("chevron", color, Color.WHITE)
	g.custom_minimum_size = Vector2(22, 44)
	hb.add_child(g)
	var l := _label(text, 17, color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	m.add_child(hb)
	b.add_child(m)
	_fill(m)
	_ignore_mouse(m)
	b.pressed.connect(on_press)
	return b


func _avatar(contact_name: String, d: float = 44.0) -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(d, d)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var idx: int = absi(contact_name.hash()) % _palette.size()
	p.add_theme_stylebox_override("panel", _box(_palette[idx], d / 2.0))
	var l := _label(contact_name.substr(0, 1).to_upper(), int(d * 0.45), Color.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	_fill(l)
	return p


# ---------------------------------------------------------------- vector icons

class Glyph extends Control:
	var kind := ""
	var fg := Color.WHITE
	var bg := Color.BLACK
	var rot := 0.0

	func _init(k: String = "", f: Color = Color.WHITE, b: Color = Color.BLACK, r: float = 0.0) -> void:
		kind = k
		fg = f
		bg = b
		rot = r
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _rbox(color: Color, radius: float) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		sb.set_corner_radius_all(int(radius))
		return sb

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		draw_set_transform(size / 2.0, rot, Vector2.ONE)
		match kind:
			"phone":
				var o := Vector2(0.1, -0.1) * s
				var r := s * 0.27
				var a0 := deg_to_rad(65.0)
				var a1 := deg_to_rad(205.0)
				draw_arc(o, r, a0, a1, 24, fg, s * 0.15, true)
				draw_circle(o + Vector2(cos(a0), sin(a0)) * r, s * 0.095, fg)
				draw_circle(o + Vector2(cos(a1), sin(a1)) * r, s * 0.095, fg)
			"message":
				draw_style_box(_rbox(fg, s * 0.22), Rect2(Vector2(-0.32, -0.27) * s, Vector2(0.64, 0.46) * s))
				draw_colored_polygon(PackedVector2Array([
					Vector2(-0.2, 0.1) * s, Vector2(-0.3, 0.34) * s, Vector2(0.0, 0.16) * s]), fg)
			"notes":
				draw_style_box(_rbox(fg, s * 0.09), Rect2(Vector2(-0.3, -0.34) * s, Vector2(0.6, 0.68) * s))
				for i in 3:
					var y := (-0.16 + i * 0.17) * s
					draw_line(Vector2(-0.18 * s, y), Vector2(0.18 * s, y), bg, s * 0.045, true)
			"camera":
				draw_style_box(_rbox(fg, s * 0.1), Rect2(Vector2(-0.34, -0.18) * s, Vector2(0.68, 0.46) * s))
				draw_style_box(_rbox(fg, s * 0.04), Rect2(Vector2(-0.12, -0.28) * s, Vector2(0.24, 0.12) * s))
				draw_circle(Vector2(0, 0.05) * s, s * 0.15, bg)
				draw_circle(Vector2(0, 0.05) * s, s * 0.09, fg)
			"gear":
				draw_circle(Vector2.ZERO, s * 0.2, fg)
				for i in 8:
					var a := i * TAU / 8.0
					draw_circle(Vector2(cos(a), sin(a)) * s * 0.25, s * 0.07, fg)
				draw_circle(Vector2.ZERO, s * 0.09, bg)
			"clock":
				draw_circle(Vector2.ZERO, s * 0.34, fg)
				draw_line(Vector2.ZERO, Vector2(0, -0.22) * s, bg, s * 0.05, true)
				draw_line(Vector2.ZERO, Vector2(0.15, 0.0) * s, bg, s * 0.05, true)
			"pin":
				draw_circle(Vector2(0, -0.08) * s, s * 0.2, fg)
				draw_colored_polygon(PackedVector2Array([
					Vector2(-0.17, 0.0) * s, Vector2(0.17, 0.0) * s, Vector2(0, 0.32) * s]), fg)
				draw_circle(Vector2(0, -0.08) * s, s * 0.08, bg)
			"chevron":
				draw_polyline(PackedVector2Array([
					Vector2(0.08, -0.26) * s, Vector2(-0.12, 0.0) * s, Vector2(0.08, 0.26) * s]), fg, s * 0.09, true)
			"up":
				draw_line(Vector2(0, 0.24) * s, Vector2(0, -0.22) * s, fg, s * 0.1, true)
				draw_polyline(PackedVector2Array([
					Vector2(-0.18, -0.04) * s, Vector2(0, -0.24) * s, Vector2(0.18, -0.04) * s]), fg, s * 0.1, true)
			"plus":
				draw_line(Vector2(-0.2, 0) * s, Vector2(0.2, 0) * s, fg, s * 0.09, true)
				draw_line(Vector2(0, -0.2) * s, Vector2(0, 0.2) * s, fg, s * 0.09, true)
			"trash":
				draw_style_box(_rbox(fg, s * 0.04), Rect2(Vector2(-0.16, -0.08) * s, Vector2(0.32, 0.36) * s))
				draw_line(Vector2(-0.24, -0.15) * s, Vector2(0.24, -0.15) * s, fg, s * 0.06, true)
				draw_line(Vector2(-0.07, -0.24) * s, Vector2(0.07, -0.24) * s, fg, s * 0.06, true)
