class_name TeamPalettes
extends Resource
## Crew colours (SPEC §9 accessibility): each palette is 4 colours that stay distinct for common
## colour-vision deficiencies. Crews also differ by minimap shape, so colour is never the only cue.

@export var names: PackedStringArray = []
@export var display_names: PackedStringArray = []
@export var palettes: Array[PackedColorArray] = []

func colors(palette_name: String) -> PackedColorArray:
	var i := names.find(palette_name)
	return palettes[maxi(i, 0)]
