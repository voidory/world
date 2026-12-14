extends SceneTree
## Renders the region in one look (RegionLook.STYLES), from three fixed
## views, for comparing looks side by side (needs a display):
## LOOK=<style> godot --path . -s lookdev/outdoor.gd -- <out_prefix>
## Views: a long-house farm across its ditches; the polder from higher up;
## the street in Ameldorp. The HUD is hidden.
func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()


func _look(main: Node3D, cam: Vector2, at: Vector2, pitch: float, arm: float) -> void:
	var player: Player = main.player
	var terrain: TerrainWorld = main.terrain
	terrain.load_around(Vector3(cam.x, 0, cam.y))
	player.teleport(Vector3(cam.x, terrain.get_height(cam.x, cam.y) + 0.2, cam.y))
	var d := at - cam
	player.camera_pivot.rotation.y = atan2(-d.x, -d.y)
	player.spring_arm.rotation.x = deg_to_rad(pitch)
	player.spring_arm.spring_length = arm
	for i in 100:
		await process_frame


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://scenes/region.tscn").instantiate()
	main.autoload = false
	root.add_child(main)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var work: RegionWork = main.work
	var farm: Dictionary = work.jobs["erf_amel"]
	var inn: Dictionary = work.jobs["linden_herberg"]
	var fp: Vector2 = farm["pos"]
	var fd: Vector2 = farm["dir"]
	var terrain: TerrainWorld = main.terrain
	var near_cam := fp + fd * 30.0 + fd.orthogonal() * 22.0
	for k in 24:
		var a := fd.rotated(k * TAU / 24.0)
		var q := fp + a * 34.0
		terrain.load_around(Vector3(q.x, 0, q.y))
		if not terrain.is_underwater(q.x, q.y) and not terrain.is_underwater(q.x + 2.0, q.y) and not terrain.is_underwater(q.x, q.y + 2.0) and absf(a.angle_to(fd)) < PI * 0.6:
			near_cam = q
			break
	var views := [
		[near_cam, fp, -7.0, 6.0],
		[fp + fd * 70.0 - fd.orthogonal() * 60.0, fp, -24.0, 40.0],
		[(inn["pos"] as Vector2) + (inn["dir"] as Vector2) * 9.0 + (inn["dir"] as Vector2).orthogonal() * 30.0, (inn["pos"] as Vector2) + (inn["dir"] as Vector2) * 6.0 - (inn["dir"] as Vector2).orthogonal() * 20.0, -6.0, 5.0]]
	for i in views.size():
		var v: Array = views[i]
		await _look(main, v[0], v[1], v[2], v[3])
		root.get_texture().get_image().save_png("%s_%d.png" % [out, i])
		print("view ", i)
	quit()
