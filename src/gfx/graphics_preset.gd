class_name GraphicsPreset
extends Resource
## One graphics quality level (SPEC §8.2, Mobile renderer). Values in data/graphics_presets.tres.

@export var name: String
@export var render_scale: float = 0.75  ## scaling_3d_scale
@export var msaa: int = 0  ## 0, 2, 4
@export var fxaa: bool = false
@export var shadow_atlas: int = 2048  ## directional shadow size
@export var shadow_distance: float = 45.0  ## m
@export var moon_shadows: bool = true
@export var headlight_shadows: bool = false  ## own kart only
@export var rival_headlights: bool = true  ## other karts cast real spot light (Mobile: 8 spots/mesh)
@export var blob_shadows: bool = false  ## decal under each kart (when the moon casts no shadows)
@export var floodlight_shadows: bool = false
@export var glow: bool = true
@export var light_cones: bool = true  ## fake volumetric shafts under floodlights
@export var fog_cards: bool = true
@export var rain_amount: int = 600
@export var particle_scale: float = 1.0  ## multiplies VFX particle counts
@export var reflection_probes: bool = true
@export var camera_rain: bool = false
@export var speed_lines: bool = false
@export_group("Desktop only (Forward+)")
@export var desktop_only: bool = false  ## hidden on phones
@export var sdfgi: bool = false  ## real-time global illumination
@export var volumetric_fog: bool = false  ## light shafts through real fog
@export var ssr: bool = false  ## screen-space reflections (wet floors, car paint)
@export var ssao: bool = false  ## ambient occlusion in creases and under cars
@export var ssil: bool = false  ## screen-space indirect light bounce
@export_group("")
@export var adaptive_resolution: bool = false  ## trade render scale for frame rate when the GPU nears budget
@export var adaptive_min_scale: float = 0.7  ## never below this render scale
@export var fps_cap: int = 60  ## 0 = no engine cap: vsync / Android frame pacing match the display
