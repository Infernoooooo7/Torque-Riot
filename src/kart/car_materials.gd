class_name CarMaterials
## Realism stage 3 (0.14.2): materials every road car shares, swapped in by surface name when a car
## body loads (KartVisual._load_body). One instance each for the whole match, so the renderer can
## sort and reuse them, and the detail maps (tools/models/build_car_textures.gd) load once.

const TEX := "res://assets/textures/cars/"
const RUBBER_ROUGHNESS := 0.9  ## the mean of tyre_orm.png and tread_orm.png
const RUBBER_SPECULAR := 0.25  ## as RedlineMaterials.LOOKS["tyre"]
const TREAD_DEPTH := 1.0  ## normal_scale of the moulded tread
const GLASS_TINT := Color(0.04, 0.06, 0.08, 0.6)  ## alpha: how much of the cockpit shows through
const GLASS_ROUGHNESS := 0.03
const GLASS_METALLIC := 0.25

static var _rubber: ORMMaterial3D
static var _disc: ORMMaterial3D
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

static func rubber() -> ORMMaterial3D:
	if _rubber == null:
		_rubber = _with_set("tyre")
		_rubber.resource_name = "rubber"
		_rubber.normal_scale = TREAD_DEPTH
		_rubber.metallic_specular = RUBBER_SPECULAR
	return _rubber

static func disc() -> ORMMaterial3D:
	if _disc == null:
		_disc = _with_set("disc")
		_disc.resource_name = "disc"
	return _disc

## Colour, bumps and the packed map of one part; over the model's own shade (tools/models/bake_shade.gd).
static func _with_set(part: String) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = load(TEX + part + "_albedo.png")
	m.normal_enabled = true
	m.normal_texture = load(TEX + part + "_normal.png")
	m.orm_texture = load(TEX + part + "_orm.png")
	m.ao_enabled = true
	m.vertex_color_use_as_albedo = true
	return m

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
