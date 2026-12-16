class_name TiltTuning
extends Resource
## Tilt steering tuning (data/tilt_tuning.tres): how the phone's roll, read from the gravity sensor,
## becomes a steer value. Angles in degrees, roll positive = right edge of the screen down.

@export var dead_zone_deg: float = 3.0  ## roll this close to the calibrated neutral reads as straight
@export var full_lock_deg: float = 25.0  ## roll past neutral for full lock at sensitivity 1
@export var smoothing_s: float = 0.05  ## time constant of the exponential smoothing (0 = none)
@export var min_gravity: float = 2.0  ## m/s²: a weaker reading (no sensor, free fall) steers straight
## Fraction of g the screen-up axis must point down (or up) before the 180°-turned landscape is
## assumed (or dropped); between the two the last answer is kept.
@export var flip_threshold: float = 0.25
## Android reports the reaction to gravity (+y when the screen's top points up), so rolling the right
## edge down reads negative x; this turns it into a positive roll.
@export var sensor_x_sign: float = -1.0
@export var sensitivity_min: float = 0.5  ## Settings slider range (1 = full_lock_deg as set)
@export var sensitivity_max: float = 2.0
@export var sensitivity_step: float = 0.1
