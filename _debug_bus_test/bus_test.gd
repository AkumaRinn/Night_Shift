extends Node
# TEMPORARY: runs the bus sequence in the real level and saves screenshots. Safe to delete.
const OUT := "res://_debug_bus_test/"
var cam: Camera3D

func shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + label + ".png")
	print("BUSTEST shot ", label)

func look_cam(pos: Vector3, target: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	cam.make_current()

func _ready() -> void:
	var lvl: Node = load("res://level_00.tscn").instantiate()
	get_tree().root.add_child.call_deferred(lvl)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = lvl
	await get_tree().create_timer(1.0).timeout
	cam = Camera3D.new()
	cam.far = 400.0
	lvl.add_child(cam)
	var svc = load("res://System/bus_service.gd").new()
	lvl.add_child(svc)
	var st: Node3D = lvl.get_node("SalteNavRegion/Map_Props/bus_station_leave")
	var player = get_tree().get_first_node_in_group("player")
	player.global_position = st.to_global(Vector3(0.5, 0.96, 1.3))
	var d: Vector3 = st.global_transform.basis.x
	player.rotation.y = atan2(-d.x, -d.z)
	svc.arrive_for_pickup()
	await get_tree().create_timer(3.0).timeout
	await shot("1_player_view_approach")
	await get_tree().create_timer(6.5).timeout
	var bus = svc._pickup_bus
	var b: Basis = bus.global_transform.basis
	var c: Vector3 = bus.global_position
	print("BUSTEST bus at ", c, " station ", st.global_position)
	look_cam(c + b.x * 8.0 + b.z * -10.0 + Vector3(0, 2.2, 0), c + Vector3(0, 1.5, 0))
	await shot("2_stopped_threequarter")
	look_cam(c + b.x * 10.0 + Vector3(0, 1.8, 0), c + Vector3(0, 1.6, -2.0))
	await shot("3_stopped_side")
	cam.clear_current()
	player.get_node("Camera3D").make_current()
	await shot("4_player_view_stopped")
	svc.leave_with_player()
	await get_tree().create_timer(5.0).timeout
	svc.park_at_arrival()
	var bus2 = svc._arrival_bus
	var b2: Basis = bus2.global_transform.basis
	var c2: Vector3 = bus2.global_position
	look_cam(c2 + b2.x * 8.0 + b2.z * -10.0 + Vector3(0, 2.2, 0), c2 + Vector3(0, 1.5, 0))
	await shot("5_arrival_parked")
	print("BUSTEST done")
