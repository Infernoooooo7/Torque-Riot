class_name DisplayRate
extends RefCounted
## 1.0.25: ask Android for the display refresh rate the frame-rate cap needs. Many phones keep a game's
## window at 60 Hz unless the app asks for more, whatever the panel can do (the OnePlus 15R panel runs up
## to 165 Hz). With frame pacing honouring Engine.max_fps (project setting swappy_mode = 0) the game
## also votes for the matching refresh rate on its own surface (Surface.setFrameRate, Android 11+).
## Every Java call is guarded: on a phone without the API it does nothing.

const FRAME_RATE_COMPATIBILITY_DEFAULT := 0  ## android.view.Surface
const CHANGE_FRAME_RATE_ALWAYS := 1  ## switch even when the change isn't seamless (Android 12+)
const SEARCH_DEPTH := 8  ## view-tree levels searched for the game's SurfaceView

static var supported := PackedFloat32Array()  ## the panel's refresh rates (Hz), once read
static var requested_hz: float = 0.0  ## what the game last asked for (0 = nothing)
static var status: String = ""  ## for the FPS counter: what happened on this phone

## The panel mode to ask for: the slowest refresh rate at or above the cap, the fastest for no cap
## (0), and the fastest the panel has when it can't reach the cap. 0 = unknown panel: ask nothing.
static func wanted_hz(cap: int, rates: PackedFloat32Array) -> float:
	if rates.is_empty():
		return 0.0
	var top := 0.0
	for r in rates:
		top = maxf(top, r)
	if cap <= 0:
		return top
	var best := top
	for r in rates:
		if r >= float(cap) - 0.5 and r < best:
			best = r
	return best

static func _runtime() -> Object:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime")

## The display's current refresh rate as Android reports it now (0 when it can't be read).
static func current_hz() -> float:
	var rt := _runtime()
	if rt == null:
		return DisplayServer.screen_get_refresh_rate()
	var activity: Object = rt.call("getActivity")
	if activity == null:
		return 0.0
	var wm: Object = activity.call("getWindowManager")
	var display: Object = wm.call("getDefaultDisplay") if wm != null else null
	return float(display.call("getRefreshRate")) if display != null else 0.0

## Ask for the refresh rate `cap` needs (no-op off Android). Runs the view work on Android's UI thread.
static func request(cap: int) -> void:
	var rt := _runtime()
	if rt == null:
		return
	var activity: Object = rt.call("getActivity")
	if activity == null:
		status = "no activity"
		return
	var wm: Object = activity.call("getWindowManager")
	var display: Object = wm.call("getDefaultDisplay") if wm != null else null
	if display == null:
		status = "no display"
		return
	var rates := PackedFloat32Array()
	var modes: Variant = display.call("getSupportedModes")
	if modes is Array:
		for m: Variant in modes:
			if m is Object and (m as Object).call("getRefreshRate") != null:
				var hz := float((m as Object).call("getRefreshRate"))
				if not rates.has(hz):
					rates.append(hz)
	supported = rates
	var hz := wanted_hz(cap, rates)
	if hz <= 0.0:
		status = "panel modes unknown"
		return
	requested_hz = hz
	var work := func() -> void:
		var root: Object = null
		var window: Object = activity.call("getWindow")
		if window != null:
			root = window.call("getDecorView")
		var sv := _surface_view(root, 0)
		if sv == null:
			status = "asked %d Hz: no game surface found" % int(hz)
			return
		var holder: Object = sv.call("getHolder")
		var surface: Object = holder.call("getSurface") if holder != null else null
		if surface == null:
			status = "asked %d Hz: no surface" % int(hz)
			return
		surface.call("setFrameRate", hz, FRAME_RATE_COMPATIBILITY_DEFAULT, CHANGE_FRAME_RATE_ALWAYS)
		status = "asked %d Hz" % int(hz)
	var runnable: Variant = null
	if rt.has_method("createRunnableFromGodotCallable"):
		runnable = rt.call("createRunnableFromGodotCallable", work)
	if runnable != null:
		activity.call("runOnUiThread", runnable)
	else:
		work.call()

## Depth-first search of the view tree for the SurfaceView Godot renders into.
static func _surface_view(view: Object, depth: int) -> Object:
	if view == null or depth > SEARCH_DEPTH:
		return null
	if view.call("has_java_method", "getHolder"):
		return view
	if not view.call("has_java_method", "getChildCount"):
		return null
	var n := int(view.call("getChildCount"))
	for i in n:
		var found := _surface_view(view.call("getChildAt", i), depth + 1)
		if found != null:
			return found
	return null
