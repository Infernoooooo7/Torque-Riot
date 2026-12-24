class_name RedlineShowTuning
extends Resource
## Every number of REDLINE's show (HUD callouts, speed effects, sound, start and finish), in
## data/redline/show.tres. Presentation only: nothing here changes how a car drives.

@export_group("Speed feel")
@export var fast_from_kmh: float = 140.0  ## streaks and wind lines start here...
@export var fast_full_kmh: float = 330.0  ## ...and are at full strength here
@export var nitro_push: float = 0.35  ## added to the speed feel while nitro burns
@export var streak_max: float = 0.55  ## opacity of the edge streaks at full strength
@export var streak_medium: float = 0.75  ## share of it without the blur (MEDIUM)
@export var blur_max: float = 0.055  ## radial blur reach at the screen edge, share of the screen (HIGH and up)
@export var feel_rise: float = 3.0  ## /s
@export var feel_fall: float = 2.2
@export var hit_shake: float = 0.11  ## m the lens jolts in the hardest hit (speed and nitro shake: RedlineCamera)
@export var hit_shake_decay: float = 7.0  ## /s

@export_group("Particles (at particle scale 1)")
@export var puffs: int = 420  ## smoke, spray, dust (one draw call)
@export var sparks: int = 260
@export var confetti: int = 220
@export var skid_marks: int = 900
@export var wind_lines: int = 46
@export var emit_range: float = 90.0  ## m from the camera: cars further away make no smoke or spray
@export var smoke_slip: float = 0.14  ## rad of slide where the tyres start to smoke
@export var smoke_slip_full: float = 0.6
@export var smoke_min_speed: float = 8.0  ## m/s
@export var smoke_rate: float = 46.0  ## puffs/s per wheel at a full slide
@export var smoke_life: float = 1.5
@export var smoke_color: Color = Color(0.82, 0.83, 0.86, 0.42)
@export var spray_rate: float = 55.0  ## /s per rear wheel at full speed on a wet road
@export var spray_wetness: float = 0.5
@export var spray_life: float = 0.75
@export var spray_color: Color = Color(0.8, 0.85, 0.9, 0.3)
@export var snow_color: Color = Color(0.95, 0.97, 1.0, 0.3)
@export var dust_rate: float = 26.0
@export var dust_life: float = 1.1
@export var dust_color: Color = Color(0.55, 0.46, 0.35, 0.4)
@export var land_puffs: int = 14
@export var land_min_speed: float = 3.0  ## m/s of fall
@export var skid_step: float = 0.7  ## m between marks
@export var skid_width: float = 0.27
@export var skid_color: Color = Color(0.02, 0.02, 0.022, 0.5)
@export var scrape_every: float = 0.035  ## s between spark bursts along a barrier
@export var scrape_sparks: int = 5
@export var hit_sparks: int = 26
@export var hit_full_speed: float = 25.0  ## m/s into the wall: the hardest hit
@export var disc_heat_up: float = 1.1  ## /s at full brake and speed
@export var disc_cool: float = 0.35  ## /s
@export var trail_from_kmh: float = 160.0  ## tail-light trails
@export var trail_full_kmh: float = 300.0
@export var trail_length: float = 13.0  ## m at full speed

@export var headlight_pool: float = 0.4  ## brightness of your headlights on the road at night
@export var car_wash: float = 0.45  ## how much of the street's light falls on your car at night (MEDIUM and up)

@export_group("Callouts")
@export var callout_hold: float = 1.8  ## s a finished callout stays
@export var callout_merge: float = 3.0  ## s in which another of the same kind counts up instead
@export var callout_rows: int = 3
@export var drift_min_m: float = 12.0  ## shorter slides say nothing
@export var air_min_s: float = 0.45
@export var draft_min_s: float = 0.9
@export var pass_quiet_after_go: float = 5.0  ## s: the start is a scrum
@export var pass_clean_s: float = 2.5  ## s without touching that car: a clean pass

@export_group("Sound (dB unless said)")
@export var engine_db: float = 2.0
@export var rival_engine_db: float = -2.0
@export var turbo_db: float = -13.0
@export var intake_db: float = -9.0
@export var wind_db: float = -5.0
@export var wind_full_kmh: float = 340.0
@export var squeal_db: float = -7.0
@export var spray_db: float = -9.0
@export var gravel_db: float = -5.0
@export var siren_db: float = -9.0
@export var scrape_db: float = -3.0
@export var nitro_db: float = 0.0
@export var pass_whoosh_db: float = 0.0
@export var wall_whoosh_db: float = -8.0
@export var wall_near: float = 3.0  ## m to the barrier: the air beats off it
@export var impact_db: float = 1.0
@export var tunnel_wet: float = 0.42  ## reverb share in a tunnel
@export var tunnel_fade: float = 5.0  ## /s
@export var chase_gap_s: float = 1.2  ## another car this close turns the chase layer up

@export_group("Haptics (ms)")
@export var haptic_nitro: int = 45
@export var haptic_hit_min: int = 15
@export var haptic_hit_max: int = 80
@export var haptic_land: int = 30
@export var wreck_hit: float  ## m/s a wreck sounds and sparks like
@export var haptic_near_miss: int = 14
@export var haptic_scrape: int = 8
@export var haptic_scrape_every: float = 0.12  ## s
@export var haptic_shift: int = 6

@export_group("Start and finish")
@export var intro_s: float = 5.0  ## fly-by, added in front of the countdown where someone watches
@export var lights_s: float = 3.0  ## the countdown proper: the fly-by is over by then
@export var plate_range: float = 70.0  ## m: name plates over rivals nearer than this
@export var stunt_slow: float = 0.55  ## time scale in the middle of a stunt
@export var stunt_slow_from: float = 0.12  ## share of the flight before it
@export var stunt_slow_s: float = 0.75  ## real seconds
@export var whirl_slow: float = 0.7
@export var whirl_slow_s: float = 0.35
@export var wreck_slow: float = 0.42
@export var wreck_slow_s: float = 0.6
@export var slowmo_scale: float = 0.28
@export var slowmo_s: float = 1.1  ## real seconds
@export var orbit_s: float = 4.5
@export var orbit_radius: float = 6.4
@export var orbit_height: float = 1.7
@export var orbit_speed: float = 0.42  ## rad/s
@export var card_after_s: float = 2.6  ## real seconds after the line
@export var stunt_whoosh_db: float = -4.0  ## the air as the car turns over
