extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args = OS.get_cmdline_user_args()
    var doc = GLTFDocument.new()
    var state = GLTFState.new()
    if doc.append_from_file(args[0], state) != OK:
        quit(1)
        return
    var model = doc.generate_scene(state)
    if not model:
        quit(2)
        return
    var meshes = model.find_children("*", "Node3D", true, false).filter(func(n): return n.is_class("ImporterMeshInstance3D") or n is MeshInstance3D)
    var textured = 0
    var missing = 0
    for node in meshes:
        for i in node.mesh.get_surface_count():
            var material = node.mesh.get_surface_material(i) if node.is_class("ImporterMeshInstance3D") else node.get_active_material(i)
            if not material:
                missing += 1
            elif material is BaseMaterial3D and material.albedo_texture:
                textured += 1
    var reels = model.find_children("reel*", "Node3D", true, false)
    for reel in reels:
        var initial = reel.position
        reel.rotate_x(PI / 2)
        if not initial.is_equal_approx(reel.position):
            missing += 1
    var shoulders = model.find_children("Shoulder*", "Node3D", true, false).filter(func(n): return n.get_class() == "Node3D")
    for shoulder in shoulders:
        if shoulder.get_child_count() == 0:
            missing += 1
        shoulder.rotate_x(0.25)
    if args[1] == "mol" and (reels.size() != 3 or shoulders.size() != 2):
        missing += 1
    print("meshes=", meshes.size(), " textured=", textured, " missing=", missing, " reels=", reels.size(), " shoulders=", shoulders.size())
    model.free()
    quit(0 if textured > 0 and missing == 0 else 3)
