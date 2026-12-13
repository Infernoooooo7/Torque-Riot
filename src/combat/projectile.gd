class_name Projectile
extends RefCounted
## Analytic projectile: position is a pure function of host tick, so every peer computes the same
## path from the `proj_add` event (SPEC §10 "predictable projectiles").

enum Kind { ROCKET, SHELL }

const SHELL_ARC_HEIGHT := 7.0  ## m apex above the straight line

var id: int
var kind: int = Kind.ROCKET
var owner: int = -1
var origin: Vector3
var velocity: Vector3  ## rockets
var target: Vector3  ## shells
var flight: float = 1.0  ## s, shells
var splash: float = 0.0
var max_range: float = 60.0
var start_tick: int = 0
var homing: bool = false
var decoy_id: int = -1  ## decoy this rocket is diverted to (it detonates harmlessly there)
var sticky: bool = false  ## Tick Charge: attaches to the first kart it touches
var end_at_tick: int = -1  ## clients: host tick it stopped (removed when the displayed time reaches it)
var end_pos: Vector3
var end_exploded: bool = false
var node: Node3D
var decal: Node3D

func pos_at(host_tick: float) -> Vector3:
	var t := maxf(0.0, (host_tick - start_tick) / NetConstants.TICK_RATE)
	if kind == Kind.ROCKET:
		return origin + velocity * t
	var u := clampf(t / flight, 0.0, 1.0)
	return origin.lerp(target, u) + Vector3.UP * (4.0 * SHELL_ARC_HEIGHT * u * (1.0 - u))

func end_tick() -> int:
	return start_tick + int(round(flight * NetConstants.TICK_RATE))
