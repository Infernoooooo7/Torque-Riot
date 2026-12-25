class_name CarMaterials
## Realism stage 3 (0.14.2): materials every road car shares, swapped in by surface name when a car
## body loads (KartVisual._load_body). One instance each for the whole match, so the renderer can
## sort and reuse them, and the detail maps (tools/models/build_car_textures.gd) load once.

const TEX := "res://assets/textures/cars/"
const RUBBER_ROUGHNESS := 0.9
const RUBBER_SPECULAR := 0.25  ## as RedlineMaterials.LOOKS["tyre"]
const TREAD_DEPTH := 1.0  ## normal_scale of the moulded tread
const DISC_METALLIC := 0.85
const DISC_ROUGHNESS := 0.36
const GLASS_TINT := Color(0.04, 0.06, 0.08, 0.6)  ## alpha: how much of the cockpit shows through
const GLASS_ROUGHNESS := 0.03
const GLASS_METALLIC := 0.25
const FLAKE_TILE := 5.0  ## flake tiles per metre (projected triplanar: car bodies have no unwrapped UVs)

static var _rubber: StandardMaterial3D
static var _disc: StandardMaterial3D
static var _glass: StandardMaterial3D

## Surface name -> shared material, or null to keep the model's own.
static func for_surface(surface: String) -> Material:
	match surface:
		"rubber":
			return rubber()
		"disc":
			return disc()
		"glass":
			return glass()
	return null

static func rubber() -> StandardMaterial3D:
	if _rubber == null:
		_rubber = StandardMaterial3D.new()
		_rubber.resource_name = "rubber"
		_rubber.albedo_texture = load(TEX + "tyre_albedo.png")
		_rubber.normal_enabled = true
		_rubber.normal_texture = load(TEX + "tyre_normal.png")
		_rubber.normal_scale = TREAD_DEPTH
		_rubber.roughness = RUBBER_ROUGHNESS
		_rubber.metallic_specular = RUBBER_SPECULAR
		_rubber.vertex_color_use_as_albedo = true  # the model's own shade (tools/models/bake_shade.gd)
	return _rubber

static func disc() -> StandardMaterial3D:
	if _disc == null:
		_disc = StandardMaterial3D.new()
		_disc.resource_name = "disc"
		_disc.albedo_texture = load(TEX + "disc_albedo.png")
		_disc.normal_enabled = true
		_disc.normal_texture = load(TEX + "disc_normal.png")
		_disc.metallic = DISC_METALLIC
		_disc.roughness = DISC_ROUGHNESS
		_disc.vertex_color_use_as_albedo = true
	return _disc

static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.resource_name = "glass"
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = GLASS_TINT
		_glass.metallic = GLASS_METALLIC
		_glass.roughness = GLASS_ROUGHNESS
		_glass.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return _glass

## Metallic flake under the clear coat; `strength` 0 (matte, chrome) turns it off.
static func set_flake(m: StandardMaterial3D, strength: float) -> void:
	m.normal_enabled = strength > 0.0
	m.normal_texture = load(TEX + "flake_normal.png") if strength > 0.0 else null
	m.normal_scale = strength
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * FLAKE_TILE
