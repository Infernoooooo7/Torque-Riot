class_name RedlineVisualRules
extends Resource
## Numbers of a REDLINE car's looks (data/redline/car_visual.tres). Shape: tools/blender/.

@export_group("Level of detail")
@export var lod1_share: float = 0.4  ## of the preset's car_lod_distance: the coarser body from here (14 m on MEDIUM)
@export var lod2_share: float = 1.3  ## the far mesh (wheels baked in) from here (45 m on MEDIUM)
@export var wheel_share: float = 0.5  ## of the way to lod1_share: rivals' wheels get simple from here
@export var lod_margin: float = 1.5  ## m of hysteresis
@export var far_part_height: float = 0.2  ## m: upgrade parts at least this tall show at LOD1 too
@export_group("Wheels")
@export var wheel_cull_margin: float = 0.15  ## m a steered wheel reaches past the resting mesh
@export var steer_deg: float = 27.0  ## front wheels at full lock
@export var steer_rate: float = 9.0  ## 1/s they follow the stick
@export var burnout_speed: float = 24.0  ## m/s of extra tread speed at full wheelspin
@export_group("Body movement")
@export var roll_per_g: float = 0.030  ## rad at 1 g sideways
@export var pitch_per_g: float = 0.018  ## rad at 1 g of speeding up or braking
@export var roll_max: float = 0.055  ## rad
@export var pitch_max: float = 0.032
@export var heave_per_g: float = 0.012  ## m the body settles in a hard corner
@export var lean_rate: float = 7.0  ## 1/s
@export_group("Wear")
@export var dent_from: float = 4.0  ## m/s into something before the body gives
@export var dent_per_speed: float = 0.007  ## m deeper per m/s
@export var dent_max: float = 0.12  ## m
@export var dent_join: float = 0.45  ## m: a hit this near an old dent makes that one deeper
@export var dent_again: float = 0.5  ## share of its depth such a hit adds
@export var dent_height: float = 0.5  ## m over the road
@export var scrape_hit: float = 0.02  ## paint gone per m/s into a wall
@export var scrape_metre: float = 0.004  ## and per metre along it
@export var wreck_speed: float = 22.0  ## m/s a wreck counts as, on three corners
@export var dirt_metres: float = 9000.0  ## m until a clean car is as dirty as it gets
@export var dirt_wet: float = 0.15  ## what heavy rain leaves on
@export var wash_metres: float = 1200.0  ## m of heavy rain to get there
@export var dirt_step: float = 0.02  ## the shaders hear of it in steps
@export_group("Reflections")
@export var travel_wrap: float = 7200.0  ## m until the pattern in the lacquer starts again (whole blocks and lamps)
@export var roof_rate: float = 3.5  ## 1/s: how quickly the sky leaves the lacquer when a car drives under a roof
@export_group("Lights")
@export var head_color: Color = Color(0.86, 0.94, 1.0)
@export var tail_color: Color = Color(1.0, 0.01, 0.03)
@export var brake_color: Color = Color(1.0, 0.05, 0.05)
@export var head_energy: float = 3.0  ## emission of the lamps
@export var drl_energy: float = 4.0
@export var tail_energy: float = 0.9
@export var brake_energy: float = 5.0
@export var beam_energy: float = 6.0
@export var beam_range: float = 60.0  ## m
@export var beam_angle: float = 28.0  ## deg
@export var beam_drop: float = 0.07  ## rad the beam looks down
@export var shadow_alpha: float = 0.85  ## darkness under the car
@export var shadow_grow: float = 0.35  ## m the soft shadow reaches past the body
@export var shadow_fade_air: float = 0.6  ## s in the air until the contact shadow is gone
@export var flip_settle: float = 14.0  ## 1/s the last of a trick eases out after an early touchdown
@export_group("Upgrades you can see")
## Stock rim colour per car id (the rest: rim_plain).
@export var rim_stock: Dictionary = {
	"falcata_v10": Color(0.19, 0.19, 0.2), "roadhammer_440": Color(0.32, 0.32, 0.33), "brisk_rs": Color(0.35, 0.35, 0.36),
	"tanuki_s": Color(0.68, 0.53, 0.33), "halden_gt": Color(0.58, 0.58, 0.59), "kitsura_r": Color(0.26, 0.26, 0.27),
	"solenne_w16": Color(0.53, 0.53, 0.54), "nocturne_x": Color(0.25, 0.25, 0.26),
	"halcyon_40": Color(0.66, 0.66, 0.67), "fulmine_90": Color(0.6, 0.6, 0.6), "stampede_zr": Color(0.16, 0.16, 0.17),
	"bellona_v12": Color(0.42, 0.42, 0.44), "kestrel_7lt": Color(0.2, 0.2, 0.21), "raijin_nx": Color(0.14, 0.14, 0.15),
	"cuchilla_v12": Color(0.1, 0.1, 0.105), "ionis_e": Color(0.4, 0.41, 0.43), "aurelio_12": Color(0.6, 0.46, 0.28),
	"sirocco_lmh": Color(0.12, 0.12, 0.125), "tyrfing_r": Color(0.13, 0.13, 0.14), "tyrfing_vmax": Color(0.36, 0.36, 0.38)}
@export var rim_plain: Color = Color(0.3, 0.3, 0.31)
@export var rim_levels: Array[int] = [2, 4]  ## tyre levels that change the rims
@export var rim_colors: Array[Color] = [Color(0.03, 0.03, 0.033), Color(0.42, 0.27, 0.12)]
@export var caliper_stock: Color = Color(0.16, 0.16, 0.17)
@export var caliper_levels: Array[int] = [1, 3, 5]
@export var caliper_colors: Array[Color] = [Color(0.65, 0.03, 0.02), Color(0.85, 0.5, 0.02), Color(0.1, 0.55, 0.12)]
