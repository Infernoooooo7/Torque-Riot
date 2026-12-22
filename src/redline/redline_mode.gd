class_name RedlineMode
extends RaceMode
## REDLINE race rules: RaceMode's laps, gates, order and finish on a RedlineTrack; no weapons.

func fire_locked(_kart_id: int) -> bool:
	return true  # Fire is nitro here; RedlineCar reads it from the InputFrame
