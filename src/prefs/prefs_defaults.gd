class_name PrefsDefaults
extends Resource
## Default player preferences (audio, touch layout, accessibility, garage profile). Values live in
## data/prefs_defaults.tres; Prefs saves only what the player changed on top of these.

@export var sections: Dictionary = {}
