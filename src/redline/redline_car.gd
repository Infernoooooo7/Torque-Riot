class_name RedlineCar
extends Kart
## A full-size REDLINE car: Kart's interface (input, state, snapshots) with car physics and nitro.
## Foundation stub: Kart physics at the car's top speed (docs/redline/CONTRACT.md, "Car physics").

signal nitro_started
signal nitro_ended

var spec: RedlineCarSpec
var stats: RedlineStats
var car_look: Dictionary = {}  ## RedlineCars.sanitize_look()
var nitro: float = 0.0  ## tank, 0..1
var nitro_active: bool = false
var gear: int = 1  ## 1..stats.gears (0 = neutral on the grid, -1 = reverse)
var rpm: float = 0.0  ## 0..1 of the rev range
var slip: float = 0.0  ## rad between heading and travel, signed (+ = sliding right)

## Before the node enters the tree.
func setup_car(p_look: Dictionary) -> void:
	car_look = RedlineCars.sanitize_look(p_look)
	spec = RedlineCars.car(car_look["car"])
	stats = RedlineUpgrades.stats(spec, car_look["levels"])
	tuning = tuning.duplicate()
	tuning.max_speed = stats.top_speed
	tuning.hard_speed_cap = maxf(tuning.hard_speed_cap, (stats.top_speed + stats.nitro_speed) * 1.1)
