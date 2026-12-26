class_name GraphicsPreset
extends Resource
## One graphics quality level (SPEC §8.2, Mobile renderer). Values in data/graphics_presets.tres.

@export var name: String
@export var render_scale: float = 0.75  ## scaling_3d_scale
@export var msaa: int = 0  ## 0, 2, 4
@export var fxaa: bool = false
@export var shadow_atlas: int = 2048  ## directional shadow size
@export var shadow_distance: float = 45.0  ## m
@export_range(1, 2) var shadow_cascades: int = 2  ## parts of the sun shadow map: 2 = finer near the eye (2.14)
@export var moon_shadows: bool = true  ## the sun's too: whichever stands in the sky casts them (SunShadow)
@export var headlight_shadows: bool = false  ## own kart only
@export var rival_headlights: bool = true  ## other karts cast real spot light (Mobile: 8 spots/mesh)
@export var blob_shadows: bool = true  ## soft shadow under each car, on every level (2.15)
@export var occlusion: bool = true  ## baked shade where light hardly gets (2.15, ShadeValues)
@export var floodlight_shadows: bool = false
@export var aces: bool = true  ## ACES film curve; off = AgX, as before 2.14 (dearer)
@export var glow: bool = true  ## only where the map leaves room for it (2.15, Bloom)
@export_range(1, 7) var bloom_passes: int = 3  ## blur levels: each reaches twice as far
@export var edge_light: bool = true  ## rim light on cars and pickups, the flash of a boost (2.15, EdgeLight)
@export var lamp_halos: bool = true  ## soft light round lamps and pickups, on every map (2.15, Halo)
@export var light_cones: bool = true  ## fake volumetric shafts under floodlights
@export var fog_cards: bool = true  ## banks of mist, mist in valleys and tunnels (Mist)
@export var leaf_glow: bool = true  ## leaves glow with the sun behind them (2.16, SoftLight)
@export var caustics: bool = true  ## the net of light under water (2.16, WaterLight)
@export var caustic_colours: bool = false  ## split into red, green and blue at its lines
@export var flat_mirror: bool = false  ## wet ground and lakes mirror cars and large scenery (2.16, FlatMirror)
@export var sky_haze: bool = true  ## distance takes the colour of the sky behind it (2.16, Mist)
@export var fine_sky: bool = true  ## the 8K picture of the sky (2.17, RedlineSky; applies from the next match)
@export var rain_amount: int = 600
@export var particle_scale: float = 1.0  ## multiplies VFX particle counts
@export var grading: bool = true  ## per-map colour grade (3D LUT, 0.14.1)
@export var lens_dirt: bool = false  ## dirt in the bloom (0.14.1)
@export var soft_shadows: int = 0  ## sun shadow filter: 0 hard, 1 soft low, 2 soft medium, 3 soft high
@export var prop_density: float = 1.0  ## share of grass, crowds and things beside the road that is drawn; of the scanned props from the next match (0.14.0)
@export_range(0.0, 2.0, 0.05) var prop_reach: float = 1.0  ## how far things beside the road are seen, against data/roadside; 0 = none (Roadside)
@export var reflection_probes: bool = true
@export_range(0, 2) var normal_detail: int = 2  ## 0 none, 1 normal maps, 2 + fine asphalt and lacquer near the eye (2.14)
@export var surface_maps: bool = true  ## packed AO / roughness / metal maps, smudged lacquer (2.14)
@export var weathering: bool = true  ## patches of roughness, dirt and cracks from the baked noise (2.15)
@export var camera_rain: bool = false
@export var speed_lines: bool = false
@export var adaptive_resolution: bool = false  ## trade render scale for frame rate when the GPU nears budget
@export var adaptive_min_scale: float = 0.7  ## never below this render scale
@export var anisotropy: int = -1  ## texture anisotropic filtering 2/4/8/16x (1.0.25); -1 = project default
@export var lod_threshold: float = 1.0  ## mesh LOD switch distance factor; 0 = always full detail (1.0.25)
@export var car_lod_distance: float = 35.0  ## m: rival cars further away draw as one merged mesh (CarLod, 1.0.27); 0 = never
@export_group("Forward+ only (0.14.4 Cinematic build)")
@export var forward_plus_only: bool = false  ## offered only where the renderer is Forward+ (cinematic build)
@export var ssr: bool = false  ## screen-space reflections
@export var ssao: bool = false  ## screen-space ambient occlusion
@export var ssil: bool = false  ## screen-space indirect light
@export var volumetric_fog: bool = false
@export var sdfgi: bool = false  ## real-time global illumination
@export_group("")
@export var fps_cap: int = 60  ## 0 = no engine cap: vsync / Android frame pacing match the display
