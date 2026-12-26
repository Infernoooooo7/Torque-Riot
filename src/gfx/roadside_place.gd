class_name RoadsidePlace
extends RefCounted
## What Roadside asks of a circuit. One for each game: RedlineRoadside, RaceRoadside.

func look() -> RoadsideSet:
	return null

## m of one lap.
func length() -> float:
	return 0.0

## m of road in one piece.
func chunk() -> float:
	return Roadside.CHUNK

## Where a thing `out` m beyond the barrier has its foot. INF: nowhere (a bridge, a tunnel, water, off the map).
func ground(_s: float, _side: float, _out: float) -> Vector3:
	return Vector3.INF

func heading(_s: float) -> float:
	return 0.0

## Street or pavement, not soil.
func paved(_p: Vector3) -> bool:
	return false

## Nothing else within `r` m: no stretch of road, building or stand.
func is_clear(_p: Vector3, _r: float) -> bool:
	return false

## Between two pieces: a world built ahead of time hands them over one per frame.
func breathe() -> void:
	pass
