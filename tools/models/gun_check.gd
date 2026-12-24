extends Node3D
## Review scene (not shipped): the roof turret carrying each gun (GunLook), firing, three-quarter view.
## scripts/screenshot.sh with SCENE=res://tools/models/gun_check.tscn
const GUNS := [&"scrap_pistol", &"gun_pistol", &"gun_rifle", &"gun_shotgun", &"gun_sniper", &"gun_rocket"]
var _turrets: Array[Turret] = []

func _ready() -> void:
	var env := Environment.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/hdri/industrial_sunset_puresky_2k.hdr")
	var sky := Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	add_child(sun)
	for i in GUNS.size():
		var t := Turret.new()
		add_child(t)
		t.position = Vector3((i % 3 - 1) * 1.6, 0, (i / 3) * 1.6)
		t.set_gun(GUNS[i])
		_turrets.append(t)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0.3, 1.1, 4.0), Vector3(0, 0.3, 0.8))
	cam.current = true

func _process(_d: float) -> void:
	for t in _turrets:
		if t.flash_visible() == false:
			t.fire(t.global_position + Vector3(-3, 0.2, 0))  # keep the flash on for the shot
