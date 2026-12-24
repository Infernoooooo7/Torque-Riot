extends Node3D
## Line-up of the 0.8 car roster (plus the scrap kart) under night lighting, for screenshot review.

const CARS := ["scrap_kart", "cars/nordvind", "cars/monarque", "cars/fulmine", "cars/apex_f",
	"cars/vento_arte", "cars/albion", "cars/lets_go", "cars/bulldog"]

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.6)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.light_energy = 1.6
	add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor_mesh.mesh = pm
	add_child(floor_mesh)
	for i in CARS.size():
		var inst: Node3D = load("res://assets/models/%s.glb" % CARS[i]).instantiate()
		inst.position = Vector3((i % 4) * 2.8 - 4.2, 0, (i / 4) * 3.2 - 1.6)
		inst.rotation_degrees.y = -35.0
		add_child(inst)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4.2, 7.5)
	cam.fov = 50.0
	add_child(cam)
	cam.look_at(Vector3(0, 0.3, 0))
