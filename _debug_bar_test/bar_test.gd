extends Node
# TEMPORARY: exercises the sprint bar and saves screenshots. Safe to delete.
const OUT := "res://_debug_bar_test/"
var stamina
var sprinting := true

func shot(label: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + label + ".png")
	print("BARTEST shot ", label, " stamina=", snappedf(stamina.stamina, 0.1))

func _physics_process(delta: float) -> void:
	if stamina:
		stamina.update(delta, sprinting, true)

func _ready() -> void:
	var lvl: Node = load("res://level_00.tscn").instantiate()
	get_tree().root.add_child.call_deferred(lvl)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = lvl
	await get_tree().create_timer(1.0).timeout
	var player = get_tree().get_first_node_in_group("player")
	player.set_physics_process(false)
	stamina = player.get_node("Stamina")
	stamina.drain_rate = 30.0
	stamina.recover_rate = 12.0
	await get_tree().create_timer(1.0).timeout
	await shot("1_draining_early")
	await get_tree().create_timer(1.0).timeout
	await shot("2_draining_late")
	sprinting = false
	await get_tree().create_timer(0.15).timeout
	await shot("3_charging_dim")
	await get_tree().create_timer(0.8).timeout
	await shot("4_charging_bright")
	await get_tree().create_timer(0.9).timeout
	await shot("5_charging_dim_again")
	print("BARTEST done")
