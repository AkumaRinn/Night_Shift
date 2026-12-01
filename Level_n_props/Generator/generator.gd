extends Node3D

## How long a full tank of diesel lasts, in seconds.
const FUEL_DURATION := 300.0 # 5 minutes

var playerController
var fuelLevel = 0.0
var generatorFuelBar

## Lights start flickering the first time the generator is fueled.
var _flicker_started := false
var _lights: Array[Light3D] = []
var _base_energy := {}


func fill_generator(player, canister):
	playerController = player
	generatorFuelBar = player.genGasLevel
	_style_bar(generatorFuelBar)
	#Set the value of the generator gas level to max
	fuelLevel = 100.0
	#Show the player how much fuel is in the generator
	generatorFuelBar.value = 100.0
	generatorFuelBar.material.set_shader_parameter("value", 1.0)
	#Set the canister fill to false
	canister.canisterFilled = false
	#Turn on the lights
	if not _flicker_started:
		_flicker_started = true
		_flicker_loop()


## Dark trough with a thin ash frame and a flat square fill (the shader colors the fill).
func _style_bar(bar: ProgressBar) -> void:
	bar.step = 0.0 # smooth drain, no stepping
	var trough := StyleBoxFlat.new()
	trough.bg_color = Color(0.035, 0.032, 0.028, 0.72)
	trough.border_color = Color(0.52, 0.48, 0.40, 0.30)
	trough.set_border_width_all(1)
	trough.set_corner_radius_all(0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color.WHITE
	fill.set_corner_radius_all(0)
	fill.set_expand_margin_all(0.0)
	bar.add_theme_stylebox_override("background", trough)
	bar.add_theme_stylebox_override("fill", fill)


func _process(delta):
	#Drain the gas from the generator: a full tank lasts FUEL_DURATION seconds
	if fuelLevel > 0.0:
		fuelLevel = maxf(fuelLevel - 100.0 / FUEL_DURATION * delta, 0.0)
		generatorFuelBar.value = fuelLevel
		generatorFuelBar.material.set_shader_parameter("value", fuelLevel / 100.0)


## Endless loop: wait a random while, then make a random handful of lights stutter a random
## number of times, each with its own rhythm.
func _flicker_loop() -> void:
	var root := get_tree().current_scene
	var holder := root.find_child("Level_Light", true, false)
	if holder:
		for l in holder.find_children("*", "Light3D", true, false):
			_lights.append(l)
	if _lights.is_empty():
		return
	for l in _lights:
		_base_energy[l] = l.light_energy

	while is_inside_tree():
		await get_tree().create_timer(randf_range(4.0, 16.0)).timeout
		var pool := _lights.duplicate()
		pool.shuffle()
		var chosen: Array = pool.slice(0, randi_range(1, mini(5, pool.size())))
		for l in chosen:
			_flicker_light(l) # runs on its own, no await
		# let this burst finish before scheduling the next one
		await get_tree().create_timer(3.0).timeout


func _flicker_light(l: Light3D) -> void:
	var base: float = _base_energy.get(l, 3.0)
	# lights in a burst do not start in sync
	await get_tree().create_timer(randf_range(0.0, 0.4)).timeout
	for i in randi_range(2, 8):
		if not is_instance_valid(l):
			return
		l.light_energy = base * randf_range(0.0, 0.3)
		await get_tree().create_timer(randf_range(0.03, 0.14)).timeout
		if not is_instance_valid(l):
			return
		l.light_energy = base * randf_range(0.7, 1.0)
		await get_tree().create_timer(randf_range(0.04, 0.3)).timeout
	if is_instance_valid(l):
		l.light_energy = base
