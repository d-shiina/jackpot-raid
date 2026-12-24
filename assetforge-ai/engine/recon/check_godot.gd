extends SceneTree
## できた GLB を Godot で読み、部品・材質・親子・回る動きを確かめる。
## godot --headless --script engine/recon/check_godot.gd -- <asset.glb>


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(OS.get_cmdline_user_args()[0], state) != OK:
		quit(1)
		return
	var model: Node = doc.generate_scene(state)
	root.add_child(model)
	var bad: Array[String] = []
	var count := 0
	var tris := 0
	for n in model.find_children("*", "ImporterMeshInstance3D", true, false) + model.find_children("*", "MeshInstance3D", true, false):
		count += 1
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.get_surface_material(i) if n is ImporterMeshInstance3D else n.mesh.surface_get_material(i)
			if not (m is BaseMaterial3D and m.albedo_texture):
				bad.append("%s: 画像のない材質" % n.name)
			var a: Array = n.mesh.get_surface_arrays(i) if n is ImporterMeshInstance3D else n.mesh.surface_get_arrays(i)
			tris += a[Mesh.ARRAY_INDEX].size() / 3
	# 動きを流し、位置を変えずに向きだけが変わる部品を数える
	var turning := 0
	for p: AnimationPlayer in model.find_children("*", "AnimationPlayer", true, false):
		for name in p.get_animation_list():
			var anim := p.get_animation(name)
			for t in anim.get_track_count():
				if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
					continue
				var node: Node3D = p.get_node(p.root_node).get_node(anim.track_get_path(t))
				var at := node.position
				p.play(name)
				p.seek(anim.length * .1, true)
				var q := node.quaternion
				p.seek(anim.length * .2, true)
				if node.quaternion.angle_to(q) > .1 and node.position.is_equal_approx(at):
					turning += 1
				else:
					bad.append("%s: 回っていない" % node.name)
	print("部品 ", count, " / 三角形 ", tris, " / 回る部品 ", turning, " / 問題 ", bad)
	quit(0 if count and bad.is_empty() else 3)
