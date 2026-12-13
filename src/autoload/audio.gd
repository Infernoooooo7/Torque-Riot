extends Node
## Autoload "Audio": bus layout (SPEC §9) and ducking. Sounds arrive in M5; the mix rules live here now.

const BUSES: PackedStringArray = ["Music", "SFX", "UI", "Announcer", "Ambience"]
## Buses lowered when a smash ducks the mix (the announcer/UI stay clear).
const DUCKED: PackedStringArray = ["Music", "Ambience", "SFX"]

signal caption(text: String)  ## announcer lines are text callouts (SPEC §9); HUD shows them

var _duck_tween: Tween
var last_announcement: String = ""
var duck_db: float = 0.0  ## current extra attenuation on ducked buses

func _ready() -> void:
	ensure_buses()

static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")

## Announcer callout: text caption now; a sound per `id` can be added in M5/M6 if licensed.
func announce(id: String, text: String) -> void:
	last_announcement = id
	caption.emit(text)

## Lower music/ambience/SFX by `db` (negative) and recover over `ms`.
func duck(db: float, ms: float) -> void:
	if _duck_tween != null:
		_duck_tween.kill()
	_set_duck(db)
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_duck, db, 0.0, ms / 1000.0).set_ease(Tween.EASE_IN)

func _set_duck(db: float) -> void:
	duck_db = db
	for b in DUCKED:
		var idx := AudioServer.get_bus_index(b)
		if idx != -1:
			AudioServer.set_bus_volume_db(idx, db)
