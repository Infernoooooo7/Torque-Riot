class_name FlatMirrorValues
extends Resource
## What FlatMirror draws and how (data/flat_mirror.tres).

@export_range(0.25, 0.5, 0.05) var share: float = 0.4  ## of the screen's width and height
@export_range(0.0, 1.0, 0.05) var strength: float = 1.0
@export_range(1.0, 6.0, 0.1) var ground_gain: float = 3.0  ## makes up for lamps that end at 1 in the small picture
@export_range(0.0, 1.0, 0.05) var wet_from: float = 0.25  ## how wet RIOT's ground must be
@export var scenery_from: float = 60.0  ## m: smaller things round a lake aren't mirrored
@export var lake_far: float = 700.0  ## m from the shore
