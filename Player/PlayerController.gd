# PlayerController.gd
extends Node

# --- Node references ---
const HudStyle = preload("res://UI/hud_style.gd")

@onready var rand_gen = RandomNumberGenerator.new()
@onready var camera = get_parent().get_node_or_null("Camera3D") 
@onready var reach = camera.get_node_or_null("RayCast3D")
@onready var hand = camera.get_node_or_null("hand")
@onready var light = camera.get_node_or_null("light")
@onready var gas_particles = hand.get_node_or_null("gas_particles")
@onready var canvas = get_parent().get_node_or_null("PlayerCanvas")
@onready var fill_progress = $"../PlayerCanvas/fill_progress_bar"
@onready var grain_eff = $"../PlayerCanvas/grain_effect"
@onready var interact_hint = $"../PlayerCanvas/interactable_label"
@onready var item_drop = canvas.get_node("drop_label")
@onready var item_use = canvas.get_node("use_label")
@onready var hotbar: Hotbar = canvas.get_node_or_null("Hotbar") as Hotbar

@onready var player_mission_manager =$"../MissionManagerScene"
@onready var player_mission
@onready var hintLabel = $"../PlayerCanvas/HintLabel"
@onready var hintTimer = $"../HintTimer"
@onready var genGasLevel = $"../PlayerCanvas/GeneratorGasLevel"

#Some abomination to be able to assign the player camera to the portals
@onready var levelNode = get_parent().get_parent()
@onready var portal1 = levelNode.get_node("Location1")
@onready var portal2 = levelNode.get_node("Location2")

#Phone logs access point for save_load
@onready var logsList = $"../PlayerCanvas/PhoneUI/LogsPage/ScrollContainer/LogsList"
@onready var gasStream: GasStream = hand.get_node_or_null("nozzle") as GasStream


# --- Inventory ---
var inventory: Array[Node3D] = []
var inv_index: int = -1
var equipped_item: Node3D = null

# --- Handle Items --- #
var object = null #For pump check
var obj = null
var equipped_pump: Node3D = null
var trashBag: RigidBody3D = null
var gasCanister = null



# --- Pickup settings ---
@export var interact_distance := 3.0

func _ready():
	# Assign the camera to the portals
	portal1.player_camera = camera
	portal2.player_camera = camera
	var player_node = get_parent()
	var player_controller = self
	# Keep the gas jet from splashing on the player's own collision bodies
	if gasStream:
		for body in player_node.get_children():
			if body is CollisionObject3D:
				gasStream.ignore_bodies.append(body)
		if player_node is CollisionObject3D:
			gasStream.ignore_bodies.append(player_node)
	_style_hud()
	SaveLoadAutoload.register_player(player_node, player_controller, logsList)
	await player_mission_manager.ready
	player_mission = player_mission_manager.current_mission
	if light:
		light.visible = false
	
# Look and placement of the on-screen text (see UI/hud_style.gd)
func _style_hud() -> void:
	# Interaction prompt: centered just under the crosshair
	HudStyle.style(interact_hint, 17, false, false)
	HudStyle.place(interact_hint, 0.5, 0.5, 0, 34)
	interact_hint.visible = false
	HudStyle.fade_on_show(interact_hint)
	# Drop / use prompts: flank the hotbar, vertically centered on it
	HudStyle.style(item_drop, 15, true, false)
	HudStyle.place(item_drop, 0.5, 1.0, -56, -89, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	HudStyle.style(item_use, 15, true, false)
	HudStyle.place(item_use, 0.5, 1.0, 56, -89, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	# Messages ("It is hungry...") float above the crosshair
	HudStyle.style(hintLabel, 19)
	HudStyle.place(hintLabel, 0.5, 0.5, 0, -96, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	if hintLabel.text.is_empty():
		hintLabel.visible = false
	HudStyle.fade_on_show(hintLabel)


func item_dropped():
	item_drop.visible = false
	item_use.visible = false
# --- Input handling ---
func _unhandled_input(event):
	# Looking at the TV: the mouse wheel changes the channel instead of cycling the inventory
	if _looking_at_tv():
		if event.is_action_pressed("inventory_next"):
			obj.get_parent().next_channel()
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("inventory_prev"):
			obj.get_parent().prev_channel()
			get_viewport().set_input_as_handled()
			return
	# Inventory cycling
	if event.is_action_pressed("inventory_next"):
		if inv_index == -1:
			equip_item(0)
		else:
			equip_item(-1)
	elif event.is_action_pressed("inventory_prev"):
		if inv_index == -1:
			equip_item(0)
		else:
			equip_item(-1)

	# Flashlight toggle
	if event.is_action_pressed("flashlight"):
		toggle_light()

# --- Pickup interaction ---
func _process(_delta):
	player_mission = player_mission_manager.current_mission
	_update_hotbar()
	#Apply grain effect
	grain_eff.texture.noise.seed = rand_gen.randi()
	
	if not reach or not reach.is_enabled():
		return

	reach.force_raycast_update()
	if reach.is_colliding():
		obj = reach.get_collider()
	else:
		obj = null
		interact_hint.text = ""
	# Each branch below turns the prompt back on only when it applies
	interact_hint.visible = false
	
	drop_item()
	
	# Handle Interaction
	if obj and obj.is_in_group("lantern"):
		var distance = camera.global_position.distance_to(obj.global_position)
		var lantern_body = obj.get_parent()
		if distance <= interact_distance:
			interact_hint.text = "Take the lantern [E]"
			interact_hint.visible = true
			if Input.is_action_just_pressed("interact"):
				add_to_inventory(lantern_body)
	elif obj and obj.is_in_group("door"):
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "Push the door [E]"
			interact_hint.visible = true
			if Input.is_action_just_pressed("interact"):
				obj.interact(self)
	elif obj and obj.is_in_group("gas_pump"):
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "Take the nozzle [E]"
			interact_hint.visible = true
			if Input.is_action_just_pressed("interact"):
				item_drop.visible = true
				item_use.visible = true
				obj.interact(self)
	elif obj and obj.get_parent().is_in_group("punch_machine"):
		var punch_machine = obj.get_parent()
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "Mark the hour [E]"
			interact_hint.visible = true
			if Input.is_action_just_pressed("interact"):
				punch_machine.interact(self)
	elif obj and obj.is_in_group("trash_bag"):
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "Lift the black bag [E]"
			interact_hint.visible = true
			if Input.is_action_just_pressed("interact"):
				item_drop.visible = true
				item_use.text = "Taste [Click]"
				item_use.visible = true
				obj.pick_up(self)
	elif obj and obj.is_in_group("generator"):
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "The generator hums [E]"
			interact_hint.visible = true
			var generatorBody = obj.get_parent()
			if Input.is_action_just_pressed("use_item") and gasCanister:
				if gasCanister.canisterFilled:
					generatorBody.fill_generator(self, gasCanister)
				else:
					hintLabel.visible = true
					hintLabel.text = "Nothing stirs inside."
					hintTimer.start()
			if Input.is_action_just_pressed("interact")  and not gasCanister:
				hintLabel.visible = true
				hintLabel.text = "It is hungry. Bring it fuel."
				hintTimer.start()
	elif obj and obj.is_in_group("canister"):
		var distance = camera.global_position.distance_to(obj.global_position)
		if distance <= interact_distance:
			interact_hint.text = "Take the canister [E]"
			interact_hint.visible = true
			#var canisterBody = obj.get_parent() 
			if Input.is_action_just_pressed("interact"):
				obj.equip_canister(self)
				item_drop.visible = true
				item_use.visible = true
			if equipped_pump and Input.is_action_pressed("use_item"):
				obj.fill_canister(self)
	elif _looking_at_tv():
		interact_hint.text = "Change the channel [E]"
		interact_hint.visible = true
		if Input.is_action_just_pressed("interact"):
			obj.get_parent().interact(self)
	
	
	# Use the pump
	if Input.is_action_pressed("use_item"):
		if equipped_pump:
			#gas_particles.emitting = true
			#gas_particles.rotation = camera.rotation
			if gasStream:
				gasStream.start()
			if obj and obj.is_in_group("car"):
				var car_node = obj.get_parent()
				if not car_node.is_activated:
					fill_progress.visible = true
					fill_progress.value += fill_progress.step
					car_node.interact(self)

		if trashBag:
			item_use.text = "Something is wrong with you."
			
	# Stop the pump
	if Input.is_action_just_released("use_item"):
		fill_progress.visible = false
		gas_particles.emitting = false
		if gasStream:
			gasStream.stop()
		
# END OF _process FUNCTION


# True while the crosshair is on the TV screen and the player is close enough to use it
func _looking_at_tv() -> bool:
	if not is_instance_valid(obj) or not obj.is_in_group("tv_screen"):
		return false
	return camera.global_position.distance_to(obj.global_position) <= interact_distance + 1.5


# --- Hotbar: shows only what the player is holding ---
func _current_item_id() -> String:
	if equipped_pump:
		return "pump"
	if gasCanister:
		return "canister"
	if trashBag:
		return "trash"
	if equipped_item and equipped_item.is_in_group("lantern"):
		return "flashlight"
	return ""


func _update_hotbar() -> void:
	if hotbar:
		hotbar.show_item(_current_item_id())


# --- Inventory / flashlight functions ---
func add_to_inventory(item: Node3D): 
	#Object needs to have a var for its collision body named 'object_body'
	if not hand or not item:
		return
	var item_body = item.object_body
	item_body.freeze = true
	item_body.set_collision_layer(0)
	item_body.set_collision_mask(0)
	item.is_picked_up = true
	item.reparent(hand)
	item.transform = Transform3D.IDENTITY
	item.visible = false

	inventory.append(item)
	if inv_index == -1:
		equip_item(0)


func drop_item():
	if Input.is_action_just_pressed("drop_item") and equipped_pump: # pump drop
		item_dropped()
		equipped_pump.drop_pump(self)
	if Input.is_action_just_pressed("drop_item") and trashBag: # trash throw
		trashBag.throw_trash(camera)
		item_use.text = "Use [Click]"
		item_dropped()
		trashBag = null
	if Input.is_action_just_pressed("drop_item") and gasCanister: # release canister
		gasCanister.release_canister(camera)
		item_dropped()
		gasCanister = null

func equip_item(index: int):
	if index == -1:
		# Unequip
		if inv_index != -1 and inv_index < inventory.size():
			inventory[inv_index].visible = false
			if inventory[inv_index].is_in_group("lantern"):
				var lantern_light = inventory[inv_index].get_node_or_null("light")
				if lantern_light:
					lantern_light.visible = false
		inv_index = -1
		equipped_item = null
		if light:
			light.visible = false
		return

	if inventory.is_empty():
		return

	index = (index + inventory.size()) % inventory.size()

	if inv_index != -1 and inv_index < inventory.size():
		inventory[inv_index].visible = false
		if inventory[inv_index].is_in_group("lantern"):
			var lantern_light = inventory[inv_index].get_node_or_null("light")
			if lantern_light:
				lantern_light.visible = false

	inv_index = index
	inventory[inv_index].visible = true
	equipped_item = inventory[inv_index]

func toggle_light():
	if equipped_item and equipped_item.is_in_group("lantern") and light:
		AudioManager.lantern_sound.play()
		light.visible = not light.visible


func _on_hint_timer_timeout():
	# Reset hint text and visibility
	hintLabel.visible = false
	hintLabel.text = ""
