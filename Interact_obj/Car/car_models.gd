extends RefCounted
## Procedural low-poly cars for the street and the pumps. Every model faces +Z (front) and sits on
## the ground at y = 0, the same convention as the old covered car. Four body types, each in a
## dusty, tired paint so nothing looks showroom-new.

const KINDS: Array[String] = ["sedan", "hatchback", "pickup", "van"]

const PAINTS: Array[Color] = [
	Color(0.24, 0.30, 0.26), # murky green
	Color(0.38, 0.16, 0.13), # faded red
	Color(0.52, 0.49, 0.42), # dirty beige
	Color(0.12, 0.13, 0.16), # near-black blue
	Color(0.29, 0.35, 0.42), # grey blue
	Color(0.45, 0.39, 0.22), # old mustard
	Color(0.50, 0.50, 0.49), # primer grey
]


## Returns { "node": Node3D, "size": Vector3 (W, H, L), "lamp_x": float, "lamp_y": float, "lamp_z": float }
static func build(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var paint_col: Color = PAINTS[rng.randi() % PAINTS.size()]
	paint_col = paint_col.lightened(rng.randf_range(-0.04, 0.05))
	var paint := _mat(paint_col, 0.62, 0.25)
	var trim := _mat(Color(0.04, 0.04, 0.045), 0.9)
	var glass := _glass()
	var root := Node3D.new()
	root.name = "Model_" + kind

	var w := 1.78
	var l := 4.5
	var h := 1.4
	var wheel_r := 0.33
	match kind:
		"sedan":
			_sedan(root, paint, trim, glass)
		"hatchback":
			w = 1.7
			l = 3.9
			h = 1.38
			wheel_r = 0.31
			_hatchback(root, paint, trim, glass)
		"pickup":
			w = 1.9
			l = 5.0
			h = 1.5
			wheel_r = 0.38
			_pickup(root, paint, trim, glass)
		"van":
			w = 1.95
			l = 4.9
			h = 1.95
			wheel_r = 0.36
			_van(root, paint, trim, glass, rng)
		_:
			_sedan(root, paint, trim, glass)

	_common(root, w, l, wheel_r, trim)
	return {"node": root, "size": Vector3(w, h, l), "lamp_x": w / 2.0 - 0.3, "lamp_y": 0.66, "lamp_z": l / 2.0}


# --- body types ---------------------------------------------------------------------------

static func _sedan(root: Node3D, paint: Material, trim: Material, glass: Material) -> void:
	var w := 1.78
	var l := 4.5
	_box(root, Vector3(w, 0.5, l), Vector3(0, 0.58, 0), paint)
	_cabin(root, paint, glass, w - 0.2, 2.2, 0.5, 0.83, -0.3)


static func _hatchback(root: Node3D, paint: Material, trim: Material, glass: Material) -> void:
	var w := 1.7
	var l := 3.9
	_box(root, Vector3(w, 0.5, l), Vector3(0, 0.58, 0), paint)
	_cabin(root, paint, glass, w - 0.18, 2.3, 0.52, 0.83, -0.4)
	# little rear spoiler
	_box(root, Vector3(w - 0.3, 0.05, 0.22), Vector3(0, 1.39, -1.5), trim)


static func _pickup(root: Node3D, paint: Material, trim: Material, glass: Material) -> void:
	var w := 1.9
	var l := 5.0
	_box(root, Vector3(w, 0.55, l), Vector3(0, 0.6, 0), paint)
	# cab sits forward, the bed takes the rear
	_cabin(root, paint, glass, w - 0.2, 1.5, 0.55, 0.875, 0.6)
	# open bed: dark floor, side walls, front wall behind the cab, tailgate
	_box(root, Vector3(w - 0.2, 0.02, 2.1), Vector3(0, 0.885, -1.4), trim)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.08, 0.34, 2.3), Vector3(sx * (w / 2.0 - 0.04), 1.04, -1.4), paint)
	_box(root, Vector3(w, 0.44, 0.08), Vector3(0, 1.09, -0.27), paint)
	_box(root, Vector3(w, 0.34, 0.08), Vector3(0, 1.04, -l / 2.0 + 0.04), paint)


static func _van(root: Node3D, paint: Material, trim: Material, glass: Material, rng: RandomNumberGenerator) -> void:
	var w := 1.95
	var l := 4.9
	_box(root, Vector3(w, 0.6, l), Vector3(0, 0.63, 0), paint)
	# tall cargo box over the rear, shorter cab over the front
	_box(root, Vector3(w, 1.05, 3.3), Vector3(0, 1.45, -0.8), paint)
	_cabin(root, paint, glass, w - 0.16, 1.3, 0.7, 0.93, 0.95)
	# faded stripe along the cargo box
	var stripe := _mat(Color(0.5, 0.46, 0.38) if rng.randf() < 0.5 else Color(0.35, 0.12, 0.1), 0.85)
	_box(root, Vector3(w + 0.02, 0.14, 3.2), Vector3(0, 1.3, -0.8), stripe)
	# rear doors seam
	_box(root, Vector3(0.03, 1.0, 0.03), Vector3(0, 1.45, -l / 2.0 - 0.0), trim)


# --- shared pieces ------------------------------------------------------------------------

## Glass greenhouse with a roof slab and four pillars. y0 = top of the lower body.
static func _cabin(root: Node3D, paint: Material, glass: Material, cw: float, cl: float, ch: float, y0: float, cz: float) -> void:
	_box(root, Vector3(cw, ch, cl), Vector3(0, y0 + ch / 2.0, cz), glass)
	_box(root, Vector3(cw + 0.04, 0.06, cl + 0.1), Vector3(0, y0 + ch + 0.03, cz), paint)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.08, ch, 0.08), Vector3(sx * cw / 2.0, y0 + ch / 2.0, cz + sz * cl / 2.0), paint)
	# door seam in the middle of the cabin
	_box(root, Vector3(cw + 0.04, ch, 0.03), Vector3(0, y0 + ch / 2.0, cz), paint)


## Wheels, bumpers, grille, lamps, plate, mirrors.
static func _common(root: Node3D, w: float, l: float, wheel_r: float, trim: Material) -> void:
	var tire := _mat(Color(0.03, 0.03, 0.03), 0.95)
	var hub := _mat(Color(0.42, 0.42, 0.43), 0.45, 0.7)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_wheel(root, Vector3(sx * (w / 2.0 - 0.1), wheel_r, sz * (l / 2.0 - 0.85)), wheel_r, 0.24, tire, hub)
	# bumpers and underbody
	_box(root, Vector3(w + 0.04, 0.16, 0.14), Vector3(0, 0.42, l / 2.0), trim)
	_box(root, Vector3(w + 0.04, 0.16, 0.14), Vector3(0, 0.42, -l / 2.0), trim)
	_box(root, Vector3(w - 0.12, 0.22, l - 0.5), Vector3(0, 0.3, 0), trim)
	# grille
	_box(root, Vector3(w * 0.5, 0.14, 0.04), Vector3(0, 0.66, l / 2.0 + 0.01), trim)
	# headlamps (stay lit - they are what you see coming down the road) and tail lamps
	var lamp := _glow(Color(1.0, 0.93, 0.65), 2.5)
	var tail := _glow(Color(0.8, 0.05, 0.03), 1.2)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.28, 0.14, 0.06), Vector3(sx * (w / 2.0 - 0.3), 0.66, l / 2.0 - 0.01), lamp)
		_box(root, Vector3(0.3, 0.12, 0.05), Vector3(sx * (w / 2.0 - 0.25), 0.7, -l / 2.0), tail)
	# rear plate
	_box(root, Vector3(0.5, 0.12, 0.02), Vector3(0, 0.55, -l / 2.0 - 0.02), _mat(Color(0.7, 0.68, 0.6), 0.8))
	# wing mirrors
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 0.1, 0.06), Vector3(sx * (w / 2.0 + 0.07), 1.0, l * 0.12), trim)


# --- helpers ------------------------------------------------------------------------------

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _wheel(parent: Node3D, pos: Vector3, radius: float, width: float, tire: Material, hub: Material) -> void:
	var tm := CylinderMesh.new()
	tm.top_radius = radius
	tm.bottom_radius = radius
	tm.height = width
	tm.radial_segments = 16
	var t := MeshInstance3D.new()
	t.mesh = tm
	t.material_override = tire
	t.position = pos
	t.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(t)
	var hm := CylinderMesh.new()
	hm.top_radius = radius * 0.55
	hm.bottom_radius = radius * 0.55
	hm.height = width + 0.03
	hm.radial_segments = 12
	var hb := MeshInstance3D.new()
	hb.mesh = hm
	hb.material_override = hub
	hb.position = pos
	hb.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(hb)


static func _mat(c: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.07, 0.09, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	m.metallic = 0.3
	return m
