extends Node3D
## A TV with several channels. Channel 0 is the original video; the other channels are the
## security cameras. The player changes channel with E or the mouse wheel while looking at the TV
## (see PlayerController.gd). The picture is drawn into this TV's SubViewport, which the screen
## mesh displays.
##
## Cameras: any Node3D (e.g. a Camera3D) in the group "cctv_camera" becomes a channel, looking along
## its -Z axis. Optional metadata on it: cctv_name, cctv_place, cctv_sweep (degrees of slow pan).
## If there are none, the three cameras listed in DEFAULT_CAMERAS are used.

const CCTV_SHADER := preload("res://Level_n_props/TV/cctv.gdshader")
const TV_SIZE := Vector2i(960, 587) # same aspect as the 0.9 x 0.55 screen mesh
const FEED_SIZE := Vector2i(640, 390)
const CAMERA_GROUP := "cctv_camera"
const CAMERA_FOV := 80.0
const CAMERA_PITCH := 16.0 # degrees the default cameras look down
const RENDER_DISTANCE := 24.0 # camera feeds only render while the player is this close

# World-space positions of the three security cameras in the station.
const DEFAULT_CAMERAS := [
	{"name": "CAM 01", "place": "SALES FLOOR", "pos": Vector3(9.84, 3.4, -18.61), "dir": Vector3(-1, 0, 0), "sweep": 14.0},
	{"name": "CAM 02", "place": "COLD AISLE", "pos": Vector3(-0.33, 3.4, -23.95), "dir": Vector3(0, 0, 1), "sweep": 14.0},
	{"name": "CAM 03", "place": "STOCKROOM", "pos": Vector3(-0.57, 3.4, -27.29), "dir": Vector3(1, 0, 0), "sweep": 14.0},
]

const STATIC_CODE := """
shader_type canvas_item;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float t = floor(TIME * 30.0);
	float n = hash(floor(UV * vec2(240.0, 146.0)) + t);
	float bar = step(0.5, fract(UV.y * 6.0 - TIME * 3.0)) * 0.15;
	COLOR = vec4(vec3(n * 0.9 + bar), amount);
}
"""

@onready var _tv_view: SubViewport = $SubViewport
@onready var _video: VideoStreamPlayer = $SubViewport/VideoStreamPlayer
@onready var _screen: MeshInstance3D = $TVScreen

var _feeds: Array = [] # dictionaries: name, place, viewport, camera, source, base, sweep, phase
var _channel := 0 # 0 = video, 1.. = camera feeds
var _near_timer := 0.0
var _clock_start := 2 * 3600 + 47 * 60 + 13

var _feed_view: TextureRect
var _static_rect: ColorRect
var _static_mat: ShaderMaterial
var _osd: Control
var _lbl_name: Label
var _lbl_place: Label
var _lbl_time: Label
var _lbl_rec: Label
var _tag_tween: Tween
var _static_tween: Tween
var _glow: OmniLight3D
var _sfx: AudioStreamPlayer3D


func _ready() -> void:
	_tv_view.size = TV_SIZE
	_tv_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_make_screen_glow()
	_collect_feeds()
	_build_display()
	_build_sfx()
	set_channel(0, false)


# --- Controls ---
func interact(_player: Node = null) -> void:
	next_channel()


func next_channel() -> void:
	set_channel(_channel + 1)


func prev_channel() -> void:
	set_channel(_channel - 1)


func set_channel(index: int, burst: bool = true) -> void:
	_channel = posmod(index, 1 + _feeds.size())
	var on_camera := _channel > 0
	_video.visible = not on_camera
	_video.paused = on_camera
	_feed_view.visible = on_camera
	_lbl_place.visible = on_camera
	_lbl_time.visible = on_camera
	_lbl_rec.visible = on_camera
	if _tag_tween:
		_tag_tween.kill()
	_lbl_name.modulate.a = 1.0
	if on_camera:
		var f: Dictionary = _feeds[_channel - 1]
		_feed_view.texture = f["viewport"].get_texture()
		_lbl_name.text = f["name"]
		_lbl_place.text = f["place"]
	else:
		_lbl_name.text = "AV 1"
		if burst: # the channel tag fades away on the video channel
			_tag_tween = create_tween()
			_tag_tween.tween_interval(1.5)
			_tag_tween.tween_property(_lbl_name, "modulate:a", 0.0, 0.6)
		else:
			_lbl_name.modulate.a = 0.0
	_refresh_rendering()
	if burst:
		_burst()


# --- Per-frame ---
func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if _channel > 0:
		var f: Dictionary = _feeds[_channel - 1]
		f["camera"].global_transform = _feed_transform(f, t)
		_lbl_time.text = _clock_text(t)
		_lbl_rec.visible = fmod(t, 1.4) < 0.8
	_near_timer -= delta
	if _near_timer <= 0.0:
		_near_timer = 0.3
		_refresh_rendering()
	_glow.light_energy = 0.35 * (0.93 + 0.07 * sin(t * 37.0) * sin(t * 11.0))


func _feed_transform(f: Dictionary, t: float) -> Transform3D:
	var source = f["source"]
	var xf: Transform3D = source.global_transform if is_instance_valid(source) else f["base"]
	var sweep: float = f["sweep"]
	if sweep > 0.0:
		var yaw := sin(t * 0.4 + float(f["phase"])) * deg_to_rad(sweep)
		xf.basis = Basis(Vector3.UP, yaw) * xf.basis
	return xf


# Only the watched feed renders, and only while the player is near enough to see the TV.
func _refresh_rendering() -> void:
	var cam := get_viewport().get_camera_3d()
	var near := cam == null or cam.global_position.distance_to(global_position) <= RENDER_DISTANCE
	for k in _feeds.size():
		var on := near and _channel == k + 1
		var vp: SubViewport = _feeds[k]["viewport"]
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _clock_text(t: float) -> String:
	var total := (_clock_start + int(t)) % 86400
	return "%02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


# --- Building ---
func _make_screen_glow() -> void:
	# The screen glows (so it is visible in a dark room) and lights its surroundings a little.
	var mat := _screen.material_override as StandardMaterial3D
	if mat:
		mat.emission_enabled = true
		mat.emission_texture = mat.albedo_texture
		mat.emission_energy_multiplier = 1.0
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.72, 0.8, 0.86)
	_glow.light_energy = 0.35
	_glow.omni_range = 4.0
	_glow.position = Vector3(0, 0, -0.35) # the screen faces local -Z
	add_child(_glow)


func _collect_feeds() -> void:
	var sources := get_tree().get_nodes_in_group(CAMERA_GROUP)
	sources.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var added := 0
	for s in sources:
		if s is Node3D:
			_add_feed(String(s.get_meta("cctv_name", String(s.name))), String(s.get_meta("cctv_place", "")),
				s.global_transform, float(s.get_meta("cctv_sweep", 0.0)), s)
			added += 1
	if added > 0:
		return
	for def in DEFAULT_CAMERAS:
		var look: Vector3 = def["dir"]
		var basis := Basis.looking_at(look.normalized(), Vector3.UP)
		basis = basis * Basis(Vector3.RIGHT, deg_to_rad(-CAMERA_PITCH))
		_add_feed(def["name"], def["place"], Transform3D(basis, def["pos"]), def["sweep"], null)


func _add_feed(feed_name: String, place: String, xform: Transform3D, sweep: float, source: Node3D) -> void:
	var vp := SubViewport.new()
	vp.size = FEED_SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.audio_listener_enable_3d = false
	var cam := Camera3D.new()
	cam.fov = CAMERA_FOV
	cam.far = 90.0
	vp.add_child(cam)
	add_child(vp) # shares the level's 3D world
	cam.global_transform = xform
	_feeds.append({
		"name": feed_name, "place": place, "viewport": vp, "camera": cam,
		"source": source, "base": xform, "sweep": sweep, "phase": randf() * TAU,
	})


func _build_display() -> void:
	_feed_view = TextureRect.new()
	_feed_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feed_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_feed_view.stretch_mode = TextureRect.STRETCH_SCALE
	var mat := ShaderMaterial.new()
	mat.shader = CCTV_SHADER
	_feed_view.material = mat
	_feed_view.visible = false
	_tv_view.add_child(_feed_view)

	_osd = Control.new()
	_osd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_osd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tv_view.add_child(_osd)
	var bone := Color(0.86, 0.86, 0.80)
	_lbl_name = _make_label(40, bone)
	_lbl_name.position = Vector2(36, 24)
	_lbl_place = _make_label(24, Color(0.7, 0.7, 0.65))
	_lbl_place.position = Vector2(38, 72)
	_lbl_time = _make_label(30, bone)
	_lbl_time.position = Vector2(36, TV_SIZE.y - 66)
	_lbl_rec = _make_label(30, Color(0.72, 0.16, 0.12))
	_lbl_rec.text = "● REC"
	_lbl_rec.custom_minimum_size = Vector2(200, 0)
	_lbl_rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_rec.position = Vector2(TV_SIZE.x - 236, 28)

	var sh := Shader.new()
	sh.code = STATIC_CODE
	_static_mat = ShaderMaterial.new()
	_static_mat.shader = sh
	_static_rect = ColorRect.new()
	_static_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_static_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_rect.material = _static_mat
	_static_rect.visible = false
	_tv_view.add_child(_static_rect)


func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "Lucida Console", "monospace"])
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	_osd.add_child(l)
	return l


# --- Channel change effect: a burst of static and a short hiss ---
func _burst() -> void:
	_static_rect.visible = true
	if _static_tween:
		_static_tween.kill()
	_static_tween = create_tween()
	_static_tween.tween_method(func(a: float) -> void: _static_mat.set_shader_parameter("amount", a), 1.0, 0.0, 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_static_tween.tween_callback(func() -> void: _static_rect.visible = false)
	_play_hiss()


func _build_sfx() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.35
	_sfx = AudioStreamPlayer3D.new()
	_sfx.stream = gen
	_sfx.volume_db = -16.0
	_sfx.unit_size = 4.0
	_sfx.max_distance = 14.0
	add_child(_sfx)


func _play_hiss() -> void:
	_sfx.play()
	var pb := _sfx.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames := mini(int(0.3 * 22050.0), pb.get_frames_available())
	for i in frames:
		var env := pow(1.0 - float(i) / float(frames), 2.0)
		var s := (randf() * 2.0 - 1.0) * env * 0.6
		pb.push_frame(Vector2(s, s))
