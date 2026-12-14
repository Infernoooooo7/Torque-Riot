class_name TrackDef
extends Resource
## A race circuit (race mode, 0.12.0): a closed loop through `points` (X/Z, metres), smoothed as a
## Catmull-Rom spline. Any map theme dresses it. One .tres per track in data/tracks/.

@export var id: StringName
@export var display_name: String
@export var points: PackedVector2Array
@export var reverse: bool = false  ## drive the same points the other way round (same start line)
@export var road_width: float = 14.0  ## m, kerb to kerb
@export var runoff: float = 1.0  ## m between the road edge and the barrier
@export var barrier_height: float = 1.2
@export var barrier_segment: float = 4.0  ## m per barrier collision box
@export var sample_step: float = 2.0  ## m between centreline samples (road mesh, progress)
@export var checkpoint_every: float = 20.0  ## m between respawn checkpoints
@export var key_checkpoints: int = 4  ## evenly spaced gates that must all be passed for a lap to count
@export var kerb_radius: float = 40.0  ## kerbs where the centreline radius is tighter than this
@export var kerb_width: float = 1.0
@export var grid_rows_gap: float = 5.0  ## m between start-grid rows
@export var grid_lane_offset: float = 3.5  ## m left/right of the centreline
@export var laps: int = 3
@export var floor_tiles: int = 13
@export var floor_tile_size: float = 16.0
@export var boost_at: PackedFloat32Array = []  ## track distances (m) of boost pads
@export var crate_rows: PackedFloat32Array = []  ## track distances (m) of crate rows across the road
@export var crate_row_count: int = 2  ## crates per row: a pair, so one driver can't take the row
