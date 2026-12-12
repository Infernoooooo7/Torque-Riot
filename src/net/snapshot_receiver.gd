class_name SnapshotReceiver
extends RefCounted
## Client-side snapshot gate: applies only snapshots newer than the last applied tick.

var last_tick: int = -1

func accept(s: Snapshot) -> bool:
	if s == null or s.tick <= last_tick:
		return false
	last_tick = s.tick
	return true
