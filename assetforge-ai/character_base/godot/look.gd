extends Node3D
# -- in.glb out.png w h cols  yaw,cx,cy,cz,scale[,anim,time] ...
func _ready():
	var a := OS.get_cmdline_user_args()
	var size := Vector2i(int(a[2]), int(a[3])); var cols := int(a[4])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("b9babd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.90,.93,1); env.ambient_light_energy = .30; env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = true; env.ssao_radius = .05; env.ssao_intensity = 1.5
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var pivot := Node3D.new(); add_child(pivot)
	for l in [[Vector3(-38,-32,0),Color(1,.97,.93),1.0,true],[Vector3(-12,62,0),Color(.85,.92,1),.16,false],[Vector3(-35,170,0),Color(1,1,1),.35,false]]:
		var s := DirectionalLight3D.new(); s.rotation_degrees=l[0]; s.light_color=l[1]; s.light_energy=l[2]*.35; s.shadow_enabled=l[3]
		s.directional_shadow_max_distance = 6.; s.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL; s.shadow_blur=2.; s.shadow_bias=.03; s.shadow_normal_bias=1.4; pivot.add_child(s)
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	print(doc.append_from_file(a[0], st)); var m := doc.generate_scene(st); add_child(m)
	for mi in m.find_children("*","MeshInstance3D",true,false):
		mi = mi as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat = mi.mesh.surface_get_material(i)
			var sh: ShaderMaterial = null
			if mat.resource_name == "hair": sh = ShaderMaterial.new(); sh.shader = load("res://shaders/hero_hair.gdshader")
			elif mat.resource_name in ["skin","face"] and OS.get_environment("OLD") == "": sh = ShaderMaterial.new(); sh.shader = load("res://shaders/hero_skin.gdshader")
			elif mat.resource_name == "face": sh = ShaderMaterial.new(); sh.shader = load("res://shaders/hero_face.gdshader"); sh.set_shader_parameter("paint",mat.albedo_texture); sh.set_shader_parameter("skin",Color("e9b380")); sh.set_shader_parameter("tint",Color.WHITE)
			if sh and OS.get_environment("OLD") == "" and mat.resource_name == "face": sh.set_shader_parameter("is_face", true); sh.set_shader_parameter("paint", mat.albedo_texture)
			if mat.resource_name == "cloth": sh = ShaderMaterial.new(); sh.shader = load("res://shaders/hero_cloth.gdshader"); sh.set_shader_parameter("paint",mat.albedo_texture); sh.set_shader_parameter("stuff",mat.roughness_texture); sh.set_shader_parameter("bumps",mat.normal_texture)
			if mat.resource_name == "flat": mat.vertex_color_use_as_albedo = true; mat.shading_mode = 0
			if sh: mi.set_surface_override_material(i, sh)
	var sk: Skeleton3D = null
	for x in m.find_children("*","Skeleton3D",true,false): sk = x
	var ap0 = m.find_children("*","AnimationPlayer",true,false)
	if sk and OS.get_environment("NORIG") == "":
		var hr = load("res://hero_rig.gd").new(); sk.add_child(hr)
		if OS.get_environment("GRIP") != "": hr.grip_right = float(OS.get_environment("GRIP")); hr.grip_left = hr.grip_right
	if sk and ap0:
		var root_node: Node = ap0[0].get_node(ap0[0].root_node)
		ap0[0].add_animation_library("battle", load("res://battle_moves.gd").library(sk, root_node.get_path_to(sk)))
	if OS.get_environment("HIDE") != "":
		for x in m.find_children("*","MeshInstance3D",true,false):
			if String(x.name) in OS.get_environment("HIDE").split(","): x.visible = false
	var off := OS.get_environment("HIDE").split(",")
	for x in m.find_children("*","MeshInstance3D",true,false):
		var by = {"body_torso":"top","body_arms":"top","body_legs":"legs","body_feet":"boots","legs_waist":"top"}.get(String(x.name),"") # hidden_by
		if by != "" and not by in off: x.visible = false
		if String(x.name) == "legs_waist" and "legs" in off: x.visible = false
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_PERSPECTIVE; add_child(cam); cam.current = true
	cam.near=.05
	get_window().size = size
	var n := a.size()-5; var sheet := Image.create(size.x*mini(cols,n), size.y*int(ceil(float(n)/cols)), false, Image.FORMAT_RGB8)
	var ap = m.find_children("*","AnimationPlayer",true,false)
	for k in n:
		var q = a[5+k].split(","); var c := Vector3(float(q[1]),float(q[2]),float(q[3])); var y := deg_to_rad(float(q[0]))
		var d := 3.0; cam.fov = rad_to_deg(2.*atan(float(q[4])*.5*size.y/size.x/d)); cam.position = c + Vector3(-sin(y),0,cos(y))*d
		if q.size()>7: cam.position.y += float(q[7])
		cam.look_at(c); pivot.rotation.y = -y
		if q.size()>5 and ap: ap[0].play(q[5]); ap[0].seek(float(q[6]),true); ap[0].pause()
		elif ap: ap[0].stop(); sk.reset_bone_poses()
		for f in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image(); im.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO,size), Vector2i((k%cols)*size.x, (k/cols)*size.y))
	sheet.save_png(a[1]); get_tree().quit()
