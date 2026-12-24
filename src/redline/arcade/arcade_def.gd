class_name RedlineArcadeDef
extends Resource
## One REDLINE arcade game (data/redline/arcade/<id>.tres): its words, its options and its numbers.

@export var id: String = ""
@export var order: int = 0
@export var title: String = ""
@export var blurb: String = ""  ## one short line on the tile
@export var how: String = ""  ## what to do, in a sentence or two
@export var points_format: String = "%s"  ## how a score reads; %s = the number
@export var best_format: String = "%s"  ## the same for "your best here"
@export var timed: bool = false  ## points are hundredths of a second, and fewer are better
@export var rivals_min: int = 0
@export var rivals_max: int = 7  ## 0 = you drive alone
@export var rivals_default: int = 5
@export var offline: bool = false  ## not in the Wi-Fi lobby
@export var traffic: String = "none"  ## RedlineCivilians.RULES.amounts
@export var laps: int = 0  ## 0 = as many as the clock allows
@export var prize_laps: int = 2  ## pays like a race of this many laps
@export var end_s: float = 3.0  ## s from the last player's finish to the results
@export_group("Knockout")
@export var first_out_s: float = 0.0
@export var out_every_s: float = 0.0
@export var gone_after_s: float = 0.0  ## a car that is out rolls this long, then leaves the road
@export_group("Gates")
@export var gates_per_lap: int = 0
@export var gate_every: float = 0.0  ## m, where the number depends on the lap's length
@export var gate_run_up: float = 0.0  ## m before a gate that should be straight
@export var gate_title: String = ""
@export var gate_color: Color = Color.WHITE
@export_group("Time")
@export var time_s: float = 0.0  ## the whole game's length
@export var start_s: float = 0.0  ## on the clock at GO
@export var slack_from: float = 0.0  ## a gate pays the car's ideal time to the next one times this
@export var slack_step: float = 0.0  ## and this much less at every gate
@export var medals: Array[int] = []  ## gates for bronze, silver, gold
@export var medal_pace: Array[float] = []  ## the car's ideal lap times this: bronze, silver, gold
@export_group("Drift")
@export var points_per_m: float = 0.0
@export var slip_full: float = 0.5  ## rad sideways that doubles them
@export var mult_every_s: float = 1.5
@export var mult_max: int = 5
@export_range(0.0, 1.0) var rivals_show_off: float = 0.0  ## RedlineDriver.show_off
@export var chain_s: float = 0.0  ## s between slides that still belong together
@export var loses_at: float = 0.0  ## m/s into a wall that loses the run
@export_group("Stunts")
@export var roll_points: float = 0.0
@export var spin_points: float = 0.0
@export var ramp_seekers: bool = false  ## rivals drive for the ramps

@export_group("Wrecks")
@export var wreck_points: float = 0.0
@export var wreck_ease: float = 1.0  ## how fast a car must come in to wreck another, against a race
@export var tank_per_s: float = 0.0  ## nitro that comes back by itself
@export var hunters: bool = false  ## rivals drive at whoever is in front of them

@export_group("Patrol")
@export var police: bool = false  ## every bot is a patrol car after the players
@export var police_cars: Array[String] = []
@export var police_paint: Color = Color.WHITE
@export var units_at: Array[int] = []  ## patrol cars on the road at each heat
@export var heat_every_s: float = 0.0
@export var head_start_s: float = 0.0
@export var unit_top: Array[float] = []  ## their top speed against the quickest player's, per difficulty
@export var unit_edge: float = 0.0  ## and this much more when they are far behind...
@export var unit_edge_m: float = 1.0  ## ...m that make it all of it
@export var unit_tank_per_s: float = 0.0
@export var lost_m: float = 0.0  ## further away than this for lost_s: another one is sent instead
@export var lost_s: float = 0.0
@export var send_every_s: float = 0.0
@export var send_behind_m: float = 0.0
@export var send_ahead_m: float = 0.0
@export var ahead_from_heat: int = 0  ## from this heat every second one waits up the road
@export var bust_from_s: float = 0.0  ## nobody is caught before this
@export var bust_near: float = 0.0  ## m
@export var bust_speed: float = 0.0  ## m/s: slower than this with one so near and the meter fills
@export var bust_s: float = 1.0  ## s to fill it
@export var bust_drain_s: float = 1.0
@export var bust_wreck: float = 0.0  ## a wreck adds this much
@export var escape_points: float = 0.0

@export_group("Free Ride")
@export var near_points: float = 0.0
@export var air_points: float = 0.0  ## per s
@export var draft_points: float = 0.0  ## per s
@export var speed_points: float = 0.0  ## per s over speed_from, while a chain runs
@export var speed_from: float = 0.0  ## m/s
@export var drift_skill_m: float = 0.0  ## m sideways that count as one more skill
@export var trap_points: float = 0.0  ## per star
@export var trap_stars: Array[float] = []  ## share of what the car could do there
@export var world_points: float = 0.0  ## for driving into the next world
@export var credits_per_point: float = 0.0
@export var roll_in: float = 0.0  ## m/s at the start
@export var portal_color: Color = Color.WHITE

## 0 none, 1 bronze, 2 silver, 3 gold.
func medal(points: int) -> int:
	var n := 0
	for m in medals:
		n += 1 if points >= m else 0
	return n

func points_text(points: float) -> String:
	return points_format % _number(points)

func best_text(points: int) -> String:
	return best_format % _number(points)

func _number(points: float) -> String:
	if timed:
		return RedlineHudModel.clock(points / 100.0) if points > 0.0 else "No lap"
	return RedlineRewards.money(roundi(points))

## Whether `points` beat an older score; 0 = there is none.
func beats(points: int, old: int) -> bool:
	return points > 0 and (old == 0 or points < old) if timed else points > old
