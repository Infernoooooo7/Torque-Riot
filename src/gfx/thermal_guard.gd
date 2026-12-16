class_name ThermalGuard
extends RefCounted
## Heat guard: a thermal-aware frame cap. Every few seconds (rules.poll_s, never per frame) it reads
## Android's PowerManager.getCurrentThermalStatus() (API 29+) through the provider and keeps an
## `applied` status with hysteresis: a hotter reading applies at once, a cooler one only after it has
## lasted rules.cooldown_s. effective_cap() turns that status into the cap GraphicsSettings uses.
## Off Android (desktop, headless, tests) or without the API the status is UNAVAILABLE: no-op.

signal changed(applied_status: int)

## android.os.PowerManager THERMAL_STATUS_* values.
const UNAVAILABLE := -1
const NONE := 0
const LIGHT := 1
const MODERATE := 2
const SEVERE := 3
const CRITICAL := 4
const EMERGENCY := 5
const SHUTDOWN := 6
const POWER_SERVICE := "power"  ## android.content.Context.POWER_SERVICE
const TIME_EPS := 0.001  ## s: float slack when comparing ticked time
const RULES: ThermalRules = preload("res://data/thermal_rules.tres")

var rules: ThermalRules = RULES
var provider: Callable  ## () -> int: the raw thermal status (tests inject a fake)
var status: int = UNAVAILABLE  ## last raw reading
var applied: int = UNAVAILABLE  ## the status the cap follows (after hysteresis)
var clock: float = 0.0  ## ticked time, s
var _poll_left: float = 0.0  ## the first tick reads at once
var _cooler_since: float = -1.0  ## clock of the first reading below `applied` (-1 = none)

func _init(p_provider: Callable = Callable()) -> void:
	provider = p_provider if p_provider.is_valid() else android_status

## Advance time; reads the status when a poll is due. True when `applied` changed.
func tick(delta: float) -> bool:
	clock += delta
	_poll_left -= delta
	if _poll_left > 0.0:
		return false
	_poll_left = rules.poll_s
	return observe(int(provider.call()))

## Feed one reading (at the current clock). True when `applied` changed.
func observe(raw: int) -> bool:
	status = raw
	var next := applied
	if raw == UNAVAILABLE or raw >= applied:
		next = raw  # hotter (or the API went away): at once
		_cooler_since = -1.0
	elif _cooler_since < 0.0:
		_cooler_since = clock
	elif clock - _cooler_since >= rules.cooldown_s - TIME_EPS:
		next = raw  # cooler for a whole cool-down: step back to the current reading
		_cooler_since = -1.0
	if next == applied:
		return false
	applied = next
	changed.emit(applied)
	return true

## Pure rule (tested): the frame cap to use for the player's `chosen` cap (0 = the display's top
## rate), the panel's refresh rates and a thermal status.
static func effective_cap(chosen: int, rates: PackedFloat32Array, thermal: int, r: ThermalRules) -> int:
	var limit := 0
	if thermal >= r.severe_status:
		limit = r.severe_cap
	elif thermal >= r.moderate_status:
		limit = r.moderate_cap
		if not rates.is_empty():
			limit = r.floor_cap  # no panel mode in [floor, moderate]: the floor
			for hz in rates:
				var whole := roundi(hz)
				if whole >= r.floor_cap and whole <= r.moderate_cap and whole > limit:
					limit = whole
	if limit <= 0:
		return chosen
	return limit if chosen <= 0 or chosen > limit else chosen

## SEVERE or hotter: adaptive resolution may drop to its floor whatever the preset says.
static func is_severe(thermal: int, r: ThermalRules) -> bool:
	return thermal >= r.severe_status

## The phone's thermal status via JNI, or UNAVAILABLE (not Android, API < 29, any lookup failing).
static func android_status() -> int:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return UNAVAILABLE
	var rt: Object = Engine.get_singleton("AndroidRuntime")
	var activity: Object = rt.call("getActivity")
	if activity == null:
		return UNAVAILABLE
	var pm: Variant = activity.call("getSystemService", POWER_SERVICE)
	if not (pm is Object) or not (pm as Object).call("has_java_method", "getCurrentThermalStatus"):
		return UNAVAILABLE  # API 28 and older
	var s: Variant = (pm as Object).call("getCurrentThermalStatus")
	return int(s) if (s is int or s is float) else UNAVAILABLE
