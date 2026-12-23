class_name GraphicsPresetSet
extends Resource
## All graphics presets (data/graphics_presets.tres).

@export var presets: Array[GraphicsPreset] = []
@export var default_preset: String = "MEDIUM"
## What a phone that can't keep up gives up, a step at a time (2.2.3): setting -> value.
@export var relief: Array[Dictionary] = []

func find(preset_name: String) -> GraphicsPreset:
	for p in presets:
		if p.name == preset_name:
			return p
	return null

## A copy of the preset with the first `steps` steps of relief applied.
func relieved(preset: GraphicsPreset, steps: int) -> GraphicsPreset:
	var p: GraphicsPreset = preset.duplicate()
	for step in relief.slice(0, steps):
		for key: String in step:
			p.set(key, step[key])
	return p
