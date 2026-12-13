class_name GreyboxArena
extends Node3D
## Greybox harbor yard for M1 driving: tiled asphalt floor (separate tiles), perimeter walls,
## container stacks, two ramps, a boost strip, moonlight + sodium floodlight placeholders.
## Replaced by the full harbor arena in M5. Layout values are exported scene data.

@export var tiles: int = 10
@export var tile_size: float = 8.0
@export var wall_height: float = 2.5
## Lap that crosses the west ramp (heading -Z at x=-20) and the boost strip (heading +X at z=-20).
@export var bot_waypoints: PackedVector3Array = PackedVector3Array([
	Vector3(-20, 0, 16), Vector3(-20, 0, 2), Vector3(-20, 0, -24), Vector3(-6, 0, -20), Vector3(8, 0, -20),
	Vector3(28, 0, -26), Vector3(30, 0, 14), Vector3(16, 0, 28), Vector3(-6, 0, 30), Vector3(-26, 0, 26)])
@export var spawn_points: PackedVector3Array = PackedVector3Array([
	Vector3(0, 0, 18), Vector3(-6, 0, 18), Vector3(6, 0, 18), Vector3(-12, 0, 18),
	Vector3(12, 0, 18), Vector3(0, 0, 24), Vector3(-6, 0, 24), Vector3(6, 0, 24)])

const ASPHALT := "res://assets/textures/asphalt_track/asphalt_track_1k_"
const METAL := "res://assets/textures/rusty_metal_02/rusty_metal_02_1k_"
const HDRI := "res://assets/hdri/moonlit_golf_1k.hdr"

func _ready() -> void:
	var asphalt := _pbr(ASPHALT, 0.25)
	var metal := _pbr(METAL, 0.5)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.32, 0.32, 0.34)
	concrete.roughness = 0.85
	var size := tiles * tile_size
	ArenaBuilder.floor_grid(self, tiles, tiles, tile_size, Vector3.ZERO, asphalt)
	ArenaBuilder.walls(self, size, wall_height, Vector3.ZERO, concrete)
	# Container stacks (6.1 x 2.6 x 2.44 m, standard 20 ft box) as cover in the middle ring.
	for spec: Array in [[Vector3(-10, 1.3, -6), 0.0], [Vector3(10, 1.3, 6), 0.0], [Vector3(-10, 1.3, 8), 90.0],
			[Vector3(12, 1.3, -10), 90.0], [Vector3(0, 1.3, 0), 45.0], [Vector3(0, 3.9, 0), 45.0]]:
		ArenaBuilder.box(self, Vector3(6.1, 2.6, 2.44),
			Transform3D(Basis(Vector3.UP, deg_to_rad(spec[1])), spec[0]), metal, "Container")
	ArenaBuilder.ramp(self, Vector3(-20, 0, -8), 8.0, 8.0, 14.0, concrete)
	ArenaBuilder.ramp(self, Vector3(20, 0, 8), 8.0, 8.0, 14.0, concrete).rotate_y(PI)
	var pad := BoostPad.new()
	pad.tier = 2
	pad.position = Vector3(0, 0, -20)
	pad.rotation.y = PI * 0.5
	add_child(pad)
	_add_lighting()

## Scrap Crate spots: inner ring between the container stacks and on the lap.
@export var crate_points: PackedVector3Array = PackedVector3Array([
	Vector3(0, 0, -12), Vector3(0, 0, 12), Vector3(-16, 0, 0), Vector3(16, 0, 0),
	Vector3(-20, 0, -24), Vector3(28, 0, -20), Vector3(28, 0, 20), Vector3(-24, 0, 26)])

func get_crate_points() -> PackedVector3Array:
	return crate_points

func get_waypoints() -> PackedVector3Array:
	return bot_waypoints

func get_spawn_points() -> PackedVector3Array:
	return spawn_points

func _pbr(prefix: String, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(prefix + "albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load(prefix + "normal.jpg")
	m.roughness_texture = load(prefix + "roughness.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = load(prefix + "ao.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	return m

func _add_lighting() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load(HDRI)
	pano.energy_multiplier = 1.0
	sky.sky_material = pano
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.27, 0.35)
	env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.78, 1.0)
	moon.light_energy = 0.9
	moon.rotation_degrees = Vector3(-50, -35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)
	for p: Vector3 in [Vector3(-34, 9, -34), Vector3(34, 9, -34), Vector3(34, 9, 34), Vector3(-34, 9, 34)]:
		var flood := OmniLight3D.new()
		flood.position = p
		flood.light_color = Color(1.0, 0.62, 0.25)  # sodium orange
		flood.light_energy = 14.0
		flood.omni_range = 55.0
		flood.omni_attenuation = 0.8
		add_child(flood)
		var pole := ArenaBuilder.box(self, Vector3(0.4, 9.0, 0.4),
			Transform3D(Basis(), p - Vector3(0, 4.5, 0)), null, "FloodPole")
		pole.collision_layer = ArenaBuilder.WORLD_LAYER
