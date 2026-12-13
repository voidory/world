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
	ok = _faces_room(proto.room) and ok
	var j: Dictionary = proto.invite()
	ok = ok and j["satisfaction"] > 0.0
	proto.finish()
	ok = ok and proto.purse > 0.0
	await process_frame
	print("proto smoke: %s (sat %.2f, purse %d, %d pieces)" % ["ok" if ok else "FAILED", j["satisfaction"], proto.purse, proto.room.pieces.size()])
	proto.queue_free()
	await process_frame
	quit(0 if ok else 1)


## Floor pieces standing against a wall must face into the room: a piece
## turned the wrong way shows its plain back, which no rule catches.
func _faces_room(room: RoomState) -> bool:
	var spec: RoomSpec = room.spec
	var good := true
	for p in room.pieces:
		if room.item_of(p)["placement"] != "floor":
			continue
		var pos: Vector3 = p["pos"]
		var gaps := {"left": pos.x, "right": spec.width - pos.x, "street": pos.z, "back": spec.depth - pos.z}
		for wall in gaps:
			if gaps[wall] > 0.6:
				continue
			var n := RoomSpec.wall_normal(wall)
			var r: float = p["rot"]
			var front := Vector2(-sin(r), -cos(r))
			if front.dot(n) < 0.5:
				push_error("proto smoke: %s at %s faces away from the room" % [p["id"], pos])
				good = false
	return good
