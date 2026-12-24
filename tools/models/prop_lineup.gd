extends Node3D
## Review scene for baked scanned props (tools/models/bake_props.gd): every *_prop.res in a row, lit by a
## sun and the harbor HDRI. scripts/screenshot.sh with SCENE=res://tools/models/prop_lineup.tscn.

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/hdri/industrial_sunset_puresky_2k.hdr")
	sky.sky_material = pano
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.5
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.3, 0.32)
	ground.material_override = gm
	add_child(ground)
	var x := -16.0
	var row := 0
	var files := Array(DirAccess.get_directories_at("res://assets/models"))
	files.sort()
	for slug: String in files:
		var path := "res://assets/models/%s/%s_prop.res" % [slug, slug]
		if not ResourceLoader.exists(path):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = load(path)
		var size := mi.mesh.get_aabb().size
		var k := 1.0 if maxf(size.x, size.z) < 6.0 else 4.0 / maxf(size.x, size.z)
		mi.scale = Vector3.ONE * k
		mi.position = Vector3(x, 0, row * 6.0)
		add_child(mi)
		x += maxf(2.5, maxf(size.x, size.z) * k + 1.0)
		if x > 16.0:
			x = -16.0
			row += 1
	var cam := Camera3D.new()
	cam.position = Vector3(0, 5, -9)
	cam.look_at_from_position(cam.position, Vector3(0, 0.5, 3))
	cam.current = true
	add_child(cam)
