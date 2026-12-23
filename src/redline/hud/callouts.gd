class_name RedlineCallouts
extends RefCounted
## The short callouts under the clock (near miss, drift, air, draft, clean pass) as data. One of a kind
## at a time: more of the same count up in place, different ones stack to a few rows, and everything
## landed before the stack empties is one combo. The view only draws this.

class Entry:
	var kind: StringName
	var count: int = 0
	var amount: float = 0.0  ## metres or seconds, summed over the merged ones
	var nitro: float = 0.0  ## tank share earned, 0..1
	var left: float = 0.0  ## s it stays
	var live: bool = false  ## still happening (a drift under way)
	var pops: int = 0  ## bumped whenever it counts up (the view pops it)

const LABELS := {&"near_miss": "NEAR MISS", &"drift": "DRIFT", &"air": "AIR", &"draft": "SLIPSTREAM", &"pass": "CLEAN PASS", &"surge": "PERFECT SURGE", &"blast": "REDLINE BLAST",
	&"wreck": "RIVAL WRECKED", &"whirl": "360 SPIN",
	&"roll": "BARREL ROLL", &"roll2": "DOUBLE BARREL ROLL", &"roll3": "TRIPLE BARREL ROLL", &"spin": "FLAT SPIN", &"spin2": "DOUBLE FLAT SPIN", &"spin3": "TRIPLE FLAT SPIN", &"spin4": "QUAD FLAT SPIN"}
const TRICKS := {RedlineCar.STUNT_ROLL: [&"roll", &"roll2", &"roll3"], RedlineCar.STUNT_SPIN: [&"spin", &"spin2", &"spin3", &"spin4"], RedlineCar.STUNT_WHIRL: [&"whirl"]}
const UNITS := {&"drift": "%d m", &"air": "%.1f s", &"draft": "%.1f s"}

var entries: Array[Entry] = []  ## newest first
var combo: int = 0  ## events landed in this chain
var nitro_total: float = 0.0  ## earned in this chain
var tuning: RedlineShowTuning

func _init(p_tuning: RedlineShowTuning) -> void:
	tuning = p_tuning

static func trick(kind: int, turns: int) -> StringName:
	var names: Array = TRICKS[kind]
	return names[clampi(turns, 1, names.size()) - 1]

func find(kind: StringName) -> Entry:
	for e in entries:
		if e.kind == kind:
			return e
	return null

## Something happened and is over.
func land(kind: StringName, amount: float = 0.0) -> Entry:
	var e := _take(kind)
	e.count += 1
	e.amount += amount
	e.pops += 1
	e.live = false
	e.left = maxf(tuning.callout_hold, tuning.callout_merge if e.count > 1 else 0.0)
	combo += 1
	return e

## Something is happening: `amount` more of it since the last call.
func run(kind: StringName, more: float) -> Entry:
	var e := _take(kind)
	if not e.live:
		e.live = true
		e.count += 1
		e.pops += 1
		combo += 1
	e.amount += more
	e.left = tuning.callout_hold
	return e

func stop(kind: StringName) -> void:
	var e := find(kind)
	if e != null and e.live:
		e.live = false
		e.pops += 1
		e.left = tuning.callout_hold

## Nitro earned: credited to its callout when one is up, always to the chain.
func earn(kind: StringName, amount: float) -> void:
	var e := find(kind)
	if e != null:
		e.nitro += amount
	if not entries.is_empty():
		nitro_total += amount

func tick(delta: float) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var e := entries[i]
		if e.live:
			continue
		e.left -= delta
		if e.left <= 0.0:
			entries.remove_at(i)
	if entries.is_empty():
		combo = 0
		nitro_total = 0.0

func clear() -> void:
	entries.clear()
	combo = 0
	nitro_total = 0.0

func _take(kind: StringName) -> Entry:
	var e := find(kind)
	if e == null:
		e = Entry.new()
		e.kind = kind
		entries.push_front(e)
		while entries.size() > tuning.callout_rows:
			var drop := entries.size() - 1
			while drop > 0 and entries[drop].live:
				drop -= 1
			entries.remove_at(drop if drop > 0 else entries.size() - 1)
	return e

## "DRIFT 84 m", "NEAR MISS x3", "AIR 1.2 s".
static func text(e: Entry) -> String:
	var t: String = LABELS.get(e.kind, str(e.kind).to_upper())
	if UNITS.has(e.kind):
		var u: String = UNITS[e.kind]
		t += "  " + (u % (int(e.amount) if u.contains("%d") else e.amount))
	elif e.count > 1:
		t += "  x%d" % e.count
	return t
