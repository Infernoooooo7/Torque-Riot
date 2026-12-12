extends Control
## Temporary boot screen (replaced by the title screen in M6). Shows build info so the owner can
## confirm an APK launched.

@onready var _label: Label = $Label

func _ready() -> void:
	_label.text = "TORQUE RIOT\nbuild %s · %s\n%s" % [
		ProjectSettings.get_setting("application/config/version"),
		RenderingServer.get_current_rendering_method(),
		OS.get_model_name()]
