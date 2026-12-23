class_name RedlineHandling
extends Resource
## Every REDLINE driving, nitro and camera value. Values live in data/redline/handling.tres only; what
## makes one car differ from another is its RedlineStats.

@export_group("Engine (RedlineEngine: launch force is solved so 0-100 matches the car's stats)")
@export var pull_fade_speed: float  ## m/s: below this the full launch force
@export var pull_fade: float  ## force falls as (speed / pull_fade_speed)^-this
@export var drag_power: float  ## drag grows as (speed / top speed)^this: strong pull until close to the top
@export var rolling_drag: float  ## m/s²
@export var coast_brake: float  ## m/s² engine braking with the gas off
@export var first_gear_top: float  ## first gear's top as a share of top speed
@export var first_gear_min: float  ## m/s: first gear is never shorter than this
@export var top_gear_reach: float  ## the last gear runs out this far past top speed
@export var gear_spread: float  ## < 1 = long low gears, short high ones
@export var torque_low: float  ## torque at idle as a share of the peak
@export var torque_peak_rpm: float  ## rpm (0..1) of the torque peak
@export var torque_redline: float  ## torque at the redline
@export var shift_up_rpm: float
@export var shift_down_rpm: float  ## rpm the lower gear would turn at before shifting down
@export var shift_time: float  ## s of torque dip per upshift
@export var shift_dip: float  ## share of the force left during a shift
@export var idle_rpm: float
@export var rpm_follow: float  ## 1/s shown rpm chasing the real one
@export var overspeed_fade: float  ## 1/s: speed above the top (after nitro) fades at this rate...
@export var overspeed_min: float  ## m/s² ...and at least this
@export var reverse_speed: float  ## m/s
@export var reverse_accel: float  ## m/s²
@export var wheelspin_speed: float  ## m/s: full-throttle launches spin the driven wheels up to here (look only)

@export_group("Brakes and corners")
@export var brake_corner: float  ## share of the lateral grip full braking takes
@export var handbrake: float  ## m/s² the drift button brakes with when not steering
@export var lateral_g_speed: float  ## m/s: stats.grip is the lateral g held here
@export var downforce: float  ## extra grip (share) at downforce_speed; linear from lateral_g_speed
@export var downforce_speed: float  ## m/s
@export var grip_reserve: float  ## tyres can give this much over the steering limit to catch the car
@export var min_radius: float  ## m: tightest turn at walking pace
@export var steer_expo: float  ## > 1 = finer control near the centre of the stick
@export var steer_in_slow: float  ## 1/s steering build-up at low speed
@export var steer_in_fast: float  ## 1/s at steer_fast_speed
@export var steer_out: float  ## 1/s back to centre / to the other side
@export var steer_fast_speed: float  ## m/s
@export var yaw_response: float  ## 1/s
@export var grip_rate_planted: float  ## 1/s: travel follows the nose, spec.drift = 0
@export var grip_rate_loose: float  ## 1/s: spec.drift = 1 (the tail hangs out a little)
@export var grip_rate_shoved: float  ## 1/s while another car leans on this one: the tyres give way
@export var shoved_time: float  ## s after the push
@export var shoved_from: float  ## m/s of sideways push in one tick that counts
@export var align_free: float  ## deg of slide before the nose is pulled back towards the travel
@export var align_rate: float  ## 1/s
@export var corner_scrub: float  ## m/s² lost at the cornering limit
@export var bank_help: float  ## how much of a bank's push adds to the grip
@export var grip_floor: float  ## off-camber never takes more than this share

@export_group("Wet road (all times RedlineCar.wet, 0..1; less grip comes on top as grip_mult)")
@export var wet_follow: float  ## share of the grip rates left: the travel follows the nose later
@export var wet_tail: float  ## deg the power pushes the tail out at full lock, spec.drift = 0
@export var wet_tail_loose: float  ## ... more, times spec.drift
@export var wet_tail_in: float  ## 1/s it steps out
@export var wet_tail_out: float  ## 1/s it comes back when you lift or straighten
@export var wet_tail_speed: float  ## m/s from which it does so fully
@export var wet_traction: float  ## share of the engine's pull the tyres take at a standstill...
@export var wet_traction_speed: float  ## m/s ...all of it from here
@export var wet_wheelspin: float  ## x wheelspin_speed
@export var wet_drift_angle: float  ## deg more in a drift
@export var wet_drift_spring: float  ## share of the drift springs left: heavier, slower swings
@export var wet_drift_scrub: float  ## share of the drift scrub left

@export_group("Drift")
@export var drift_min_speed: float  ## m/s to start one
@export var drift_end_speed: float
@export var drift_steer: float  ## |steer| that starts one with the button; the loosest car needs half
@export var drift_brake_speed: float  ## m/s: above this hard braking + steering breaks the rear loose too
@export var drift_brake_steer: float
@export var drift_brake_pedal: float
@export var drift_brake_time: float  ## s
@export var drift_brake_share: float  ## share of the brakes left while drifting
@export var drift_angle_min: float  ## deg with the stick held against the drift
@export var drift_angle_max: float  ## deg with full lock into it
@export var drift_angle_bonus: float  ## more, times spec.drift
@export var drift_angle_speed: float  ## m/s from which the angle is full
@export var drift_spring_planted: float  ## 1/s how fast the angle follows the stick
@export var drift_spring_loose: float
@export var drift_turn_min: float  ## path curvature against the drift, as a share of the grip limit
@export var drift_turn_max: float  ## full lock into the drift: tighter than gripping
@export var drift_scrub: float  ## m/s² lost at 90 deg of slide (times sin)
@export var drift_catch_steer: float  ## button up and the stick below this into the drift = caught
@export var drift_flick_steer: float  ## button held and this much opposite steer swings into the other drift
@export var drift_flick_time: float  ## s
@export var drift_air_end: float  ## s in the air that ends a drift

@export_group("Nitro")
@export var nitro_push: float  ## m/s² on top of the engine
@export var nitro_reach: float  ## 1/s: how firmly it closes in on top speed + nitro_speed
@export var nitro_in: float  ## 1/s
@export var nitro_out: float  ## 1/s: smooth fade when released
@export var nitro_min_start: float  ## tank needed to light it
@export var nitro_start_tank: float  ## tank on the grid
## By strength: 0 none, 1 burn (one tap), 2 hot (second tap at any time), 3 surge (second tap inside the
## mark), 4 blast (full tank, two quick taps).
@export var burn_push: Array[float] = []  ## times nitro_push
@export var burn_speed: Array[float] = []  ## share of nitro_speed added
@export var burn_drain: Array[float] = []  ## times the plain burn's
@export var mark_from: float  ## the mark, as shares of the tank the burn was lit with
@export var mark_to: float
@export var mark_least: float  ## tank: never narrower
@export var blast_tank: float  ## tank a blast needs
@export var blast_window: float  ## s between the taps
@export var fill_drift: float  ## tank/s at fill_drift_angle and fill_speed
@export var fill_drift_angle: float  ## deg
@export var fill_speed: float  ## m/s
@export var fill_drift_grow: float  ## share more per second of the same slide
@export var fill_drift_grow_max: float
@export var fill_drift_max: float  ## cap on angle x speed
@export var fill_draft: float  ## tank/s in a tow
@export var fill_air: float  ## tank/s in the air
@export var fill_trickle: float  ## tank/s, always moving
@export var fill_near_miss: float  ## tank per pass
@export var gain_report: float  ## tank: slow sources report nitro_gained in lumps this big
@export var pad_push_time: float  ## s of free nitro push per boost-pad tier

@export_group("Spins on the road and wrecks")
@export var whirl_window: float  ## s between two taps on drift
@export var whirl_s: float  ## s the car takes to come round
@export var whirl_again: float  ## s before the next
@export var whirl_speed: float  ## m/s it needs
@export var whirl_scrub: float  ## m/s² lost meanwhile
@export var wreck_lift: float  ## m/s a wrecked car is thrown up
@export var wreck_side: float  ## m/s to the side
@export var wreck_drag: float  ## m/s²
@export var wreck_turn: float  ## rad/s it tumbles

@export_group("Slipstream and near misses")
@export var draft_min: float  ## m between car centres
@export var draft_max: float  ## m
@export var draft_lateral: float  ## m off its line
@export var draft_speed: float  ## m/s, both cars
@export var draft_build: float  ## s in the tow before it counts
@export var near_speed: float  ## m/s of the passing car
@export var near_relative: float  ## m/s faster than the car passed
@export var near_lateral: float  ## m between centres (cars are about 2 m wide)
@export var near_again: float  ## s before the same car counts again
@export var near_touch: float  ## s without contact needed

@export_group("Body")
@export var hull_width: float  ## m
@export var hull_length: float  ## m
@export var hull_low: float  ## m above the road
@export var hull_high: float  ## m
@export var hull_corner: float  ## m corner radius seen from above
@export var hull_low_inset: float  ## length share of the lower edge: clears ramps
@export var body_height: float  ## m: physics body origin above the road
@export var wheelbase_half: float  ## m
@export var track_half: float  ## m
@export var probe_up: float  ## m above the road the wheel rays start
@export var probe_down: float  ## m below the road they reach (more when falling)
@export var ground_gap: float  ## m under the wheels that still counts as on the road
@export var gravity: float  ## x 9.81 in the air: cars this fast would float at 1
@export var slope_gravity: float  ## x 9.81 along slopes
@export var stick_g: float  ## extra g that holds the car over small crests
@export var up_follow: float  ## 1/s body lining up with the road
@export var air_level: float  ## 1/s body levelling out in the air
@export var air_pitch: float  ## share of the flight path the nose follows
@export var air_steer: float  ## share of the steering in the air
@export var land_air_time: float  ## s in the air before a touchdown counts as a landing
@export var land_keep: float  ## speed kept on a hard landing
@export var land_hard: float  ## m/s
@export var hold_speed: float  ## m/s: standing still with no pedal

@export_group("Contact")
@export var ramp_mind: float  ## s after touching a ramp that its sides are tamed
@export var ramp_side: float  ## m/s sideways a ramp may give
@export var wall_friction: float  ## speed lost along the wall per m/s into it
@export var wall_crash_from: float  ## m/s into the wall that is still a brush
@export var wall_crash_full: float  ## m/s into it that costs the most
@export var wall_crash_loss: float  ## share of the speed that hit costs
@export var wall_crash_curve: float  ## below 1 = the first m/s cost the most
@export var wall_crash_air: float  ## share of that when a jump ends against one
@export var wall_scrape: float  ## m/s² lost while leaning on it
@export var wall_scrape_speed: float  ## m/s from which it takes all of that
@export var wall_nitro_out: float  ## m/s into it that puts the nitro out
@export var wall_bounce: float  ## share of the speed into the wall given back
@export var wall_bounce_max: float  ## m/s
@export var wall_straighten: float  ## 1/s nose turning along the wall
@export var wall_contact_time: float  ## s it keeps straightening after a touch
@export var wall_report: float  ## m/s into the wall before wall_hit fires
@export var wall_report_every: float  ## s
@export var wall_drift_end: float  ## m/s into the wall that ends a drift
@export var car_shove_max: float  ## m/s sideways one contact can add
@export var car_report: float  ## m/s between cars before car_hit fires
@export var car_report_every: float  ## s
@export var remote_hit: float  ## m/s jump in a snapshot that reads as a crash

@export_group("Camera")
@export var cam_distance: float  ## m behind the pivot
@export var cam_look_height: float  ## m pivot above the road
@export var cam_rise: float  ## m lens above the pivot
@export var cam_far_distance: float
@export var cam_far_rise: float
@export var cam_look_down: float  ## deg the lens tips up from the arm so the horizon sits high
@export var cam_fov: float  ## deg at rest
@export var cam_fov_speed: float  ## deg more at top_speed_fov
@export var cam_fov_speed_at: float  ## m/s
@export var cam_fov_nitro: float  ## deg kick
@export var cam_fov_rate: float  ## 1/s
@export var cam_fov_hood: float  ## deg wider in the hood view
@export var cam_pull: float  ## m per m/s² the camera falls back (or comes in, braking)
@export var cam_pull_max: float  ## m
@export var cam_pull_rate: float  ## 1/s
@export var cam_stunt_pull: float  ## m further back during a trick
@export var cam_glance_deg: float  ## most the view turns towards a car you wrecked
@export var cam_glance_s: float
@export var cam_nitro_pull: float  ## m further back on nitro
@export var cam_yaw_rate: float  ## 1/s
@export var cam_travel: float  ## 0 = follow the nose, 1 = the direction of travel (shows the slide)
@export var cam_corner: float  ## s of yaw rate the view looks into the corner
@export var cam_corner_max: float  ## deg
@export var cam_roll: float  ## lens roll per rad of slide
@export var cam_bank: float  ## share of the road's bank the lens follows
@export var cam_roll_rate: float  ## 1/s
@export var cam_pitch_rate: float  ## 1/s following the road's slope
@export var cam_shake: float  ## m at cam_fov_speed_at
@export var cam_shake_from: float  ## share of cam_fov_speed_at where it starts
@export var cam_shake_hz: float
@export var cam_nitro_shake: float  ## x while nitro burns
@export var cam_land_dip: float  ## m per m/s of landing
@export var cam_land_dip_max: float  ## m
@export var cam_spring: float  ## 1/s²
@export var cam_damp: float  ## 1/s
@export var cam_reduced: float  ## motion effects left with Reduced motion on
@export var cam_tv_frame: float  ## m kept round the car by the trackside cameras

const G := 9.81

## Grip at speed `v` as a multiple of the car's own grip: 1 up to lateral_g_speed, then downforce.
func lateral_mult(v: float) -> float:
	return 1.0 + downforce * maxf(0.0, v - lateral_g_speed) / (downforce_speed - lateral_g_speed)

## The fastest a car with `grip` (g) can take a flat corner of this radius (m), in m/s. For rivals,
## brake boards and racing lines.
func corner_speed(grip: float, radius: float) -> float:
	var a := grip * G * radius
	if a <= lateral_g_speed * lateral_g_speed:
		return sqrt(a)
	var k := downforce / (downforce_speed - lateral_g_speed)
	var b := a * k
	var c := a * (1.0 - k * lateral_g_speed)
	return (b + sqrt(b * b + 4.0 * c)) * 0.5
