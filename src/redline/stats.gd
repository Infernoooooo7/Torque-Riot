class_name RedlineStats
extends RefCounted
## The finished numbers one REDLINE car races with: its spec plus its upgrade levels (SI units).

var top_speed: float = 0.0  ## m/s without nitro
var accel_0_100: float = 0.0  ## s
var grip: float = 0.0  ## lateral g
var brake_g: float = 0.0
var nitro_capacity: float = 0.0  ## s
var nitro_speed: float = 0.0  ## m/s added at the top
var mass: float = 0.0  ## kg
var drift: float = 0.0
var gears: int = 6
var rating: int = 0  ## performance rating shown to the player and used to match rivals
