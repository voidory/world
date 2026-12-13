extends SceneTree
## Headless smoke run of the build-mode prototype: build the scene, place a
## piece through the placer, invite the client, hand the house over.
## godot --headless --path . -s tests/proto_smoke.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("proto smoke: timed out")
		quit(1))
	var proto: Node3D = load("res://scenes/prototype.tscn").instantiate()
	root.add_child(proto)
	for i in 3:
		await process_frame
	var ok := true
	proto.placer.pick("tafel_bolpoten")
	proto.placer.target = proto.placer.target_for("tafel_bolpoten", Vector3(2.2, 10, 1.6), Vector3.DOWN)
	proto.placer.show_target()
	ok = ok and proto.placer.valid
	ok = ok and proto.placer.commit() > 0
	proto.furnish_demo()
	await process_frame
	var j: Dictionary = proto.invite()
	ok = ok and j["satisfaction"] > 0.0
	proto.finish()
	ok = ok and proto.purse > 0.0
	await process_frame
	print("proto smoke: %s (sat %.2f, purse %d, %d pieces)" % ["ok" if ok else "FAILED", j["satisfaction"], proto.purse, proto.room.pieces.size()])
	proto.queue_free()
	await process_frame
	quit(0 if ok else 1)
