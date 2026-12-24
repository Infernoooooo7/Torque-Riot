class_name RedlineWorldLook
extends MapTheme
## The look of a REDLINE world: MapTheme's sky, sun, fog and grade plus what the road needs.

@export_group("REDLINE")
@export var sky_turn: float = 0.0  ## 0..1 turn of the panorama so its sun meets the sun light
@export var base_wetness: float = 0.0  ## how wet the road is in clear weather
@export var asphalt: Color = Color(0.37, 0.37, 0.37)  ## the circuit's own road: worn tarmac is mid grey, new or wet is dark
@export var day_asphalt: Color = Color(0.35, 0.35, 0.36)  ## a night circuit's road when it is raced by day
@export var town: float = 0.2  ## 0..1: how much lamp light hangs in its night sky
@export var road_lamps: float = 0.32  ## how strongly the road takes the lamp light (1 on a night circuit's dark road)
@export var road_tint: Color = Color.WHITE  ## of the road texture on RIOT's circuits and yards in this city
@export var road_gain: float = 1.0
@export var mortar: Color = Color(0.42, 0.38, 0.33)  ## between cut stones
@export var road_bounce: Color = Color.BLACK  ## what sunlit ground throws back onto road in the shade
@export var kerb_a: Color = Color(0.75, 0.05, 0.04)
@export var kerb_b: Color = Color(0.9, 0.9, 0.9)
@export var lamp_gain: float = 1.0  ## strength of the baked lamp light
@export var glow_gain: float = 1.0  ## strength of glowing strips
@export var road_dirt: Color = Color(0.3, 0.26, 0.21, 0.6)  ## what gathers on the cars; alpha: how much
@export var road_snow: float = 0.0
@export var sky_low: Color = Color(0, 0, 0)  ## the low sky a wet road mirrors
@export var sky_colors: Array[Color] = []  ## the night sky's zenith, middle, horizon and second glow (empty: Neon Bay's)
@export var sky_tint: Color = Color.WHITE
@export var sun_bloom: Color = Color(0, 0, 0)  ## glow in the sky round the sun
@export var haze: float = 0.5  ## how much the fog colour takes over the horizon
@export_subgroup("In the cars' lacquer")
@export var mirror_over: Color = Color.BLACK  ## light of a lamp over the road
@export var mirror_over_every: float = 0.0  ## m between two (0 = none)
@export var mirror_side: Color = Color.BLACK  ## light of the windows and signs beside the road
@export var mirror_side_height: float = 0.0  ## m, on average (0 = nothing stands there)
@export var mirror_dark: Color = Color(0, 0, 0, 0)  ## colour of what stands there unlit; alpha: how solid it is
