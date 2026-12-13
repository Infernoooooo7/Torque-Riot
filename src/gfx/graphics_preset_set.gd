class_name GraphicsPresetSet
extends Resource
## All graphics presets (data/graphics_presets.tres).

@export var presets: Array[GraphicsPreset] = []
@export var default_preset: String = "MEDIUM"

func find(preset_name: String) -> GraphicsPreset:
	for p in presets:
		if p.name == preset_name:
			return p
	return null
