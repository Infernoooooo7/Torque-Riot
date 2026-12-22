class_name RedlineVisualRules
extends Resource
## Numbers of a REDLINE car's looks (data/redline/car_visual.tres). Shape: tools/blender/.

@export_group("Level of detail")
@export var lod1_share: float = 0.5  ## of the preset's car_lod_distance: the coarser body from here
@export var lod2_share: float = 1.8  ## the far mesh (wheels baked in) from here
@export var lod_margin: float = 1.5  ## m of hysteresis
@export_group("Wheels")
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
@export_group("Lights")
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
@export_group("Upgrades you can see")
@export var rim_levels: Array[int] = [2, 4]  ## tyre levels that change the rims
@export var rim_colors: Array[Color] = [Color(0.03, 0.03, 0.033), Color(0.42, 0.27, 0.12)]
@export var caliper_stock: Color = Color(0.16, 0.16, 0.17)
@export var caliper_levels: Array[int] = [1, 3, 5]
@export var caliper_colors: Array[Color] = [Color(0.65, 0.03, 0.02), Color(0.85, 0.5, 0.02), Color(0.1, 0.55, 0.12)]
