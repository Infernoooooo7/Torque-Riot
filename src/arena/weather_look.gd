class_name WeatherLook
extends Resource
## How storms and fog look on every map and circuit (2.2). Sight distances are metres at which 95 % of
## a thing is gone into the air. Values in data/weather.tres; used by GreyboxArena and WeatherAir.

@export_group("Fog")
@export var yard_fog_sight: float  ## a fog bank rolling over a RIOT yard
@export var road_fog_sight: float  ## a whole RIOT race in fog
@export var fast_fog_sight: float  ## REDLINE: at 300 km/h this is about two seconds
@export var fog_sun: float  ## share of the sun left
@export var fog_ambient: float  ## x the ambient light: fog glows
@export var fog_sky: float  ## how much of the sky it hides
@export var fog_grey: float  ## 0 = the map's own haze colour .. 1 = grey
@export var fog_night: float  ## x the haze colour at night
@export var fog_day: float
@export var veil_puffs: int  ## drifting banks round the camera
@export var veil_size: Vector2
@export var veil_alpha: float
@export var veil_life: float
@export var veil_wind: float  ## m/s
@export_group("Storm")
@export var storm_sight: float  ## rain
@export var blizzard_sight: float  ## snow, sand, ash
@export var storm_sun: float  ## share of a day's sun left under the clouds
@export var cloud_glint: float  ## how much of its disc still mirrors in a wet road under clouds or in fog
@export var storm_ambient: float
@export var storm_sky: float  ## share of a photographed sky's light left
@export var storm_fog: Color
@export var storm_grey: float  ## how far the haze turns to it by day
@export var rain_box: Vector3  ## m round the camera
@export var rain_up: float
@export var rain_ahead: float
@export_group("Lightning")
@export var strike_min: float  ## s between strikes
@export var strike_max: float
@export var strike_sky: float  ## x the sky's light at the peak
@export var strike_ambient: float  ## x the ambient light at the peak
@export var strike_fade: float  ## 1/s
@export var thunder_min: float  ## s after the flash
@export var thunder_max: float
@export var thunder_db: float
@export_group("Drops on the lens")
@export var lens_drops: int
@export var lens_life: float
@export var lens_size: float  ## px of a 648-high screen
@export var lens_alpha: float
