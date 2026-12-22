class_name RedlineFxBudget
extends RefCounted
## Which speed effects run on a graphics preset. LOW keeps the ones that cost next to nothing; anything
## that reads the screen back (blur, heat shimmer) or casts real light waits for HIGH. Reduced motion
## switches off everything that moves the picture itself.

var particles: float = 1.0  ## share of the particle counts
var streaks: float = 1.0  ## opacity share of the edge streaks (0 = off)
var blur: bool = false
var shimmer: bool = false
var nitro_light: bool = false
var trails: bool = true
var wind: float = 1.0
var disc_glow: bool = true
var car_wash: bool = true  ## the street's light drawn over your own car (its meshes once more)
var kick: float = 1.0  ## lens jolt on hits (the shake setting)
var slowmo: bool = true

static func make(p: GraphicsPreset, reduced_motion: bool, shake: float, t: RedlineShowTuning) -> RedlineFxBudget:
	var b := RedlineFxBudget.new()
	var low := not p.glow  # the preset without bloom is LOW, or a player who switched the extras off
	b.particles = clampf(p.particle_scale, 0.1, 1.5)
	b.blur = p.speed_lines
	b.shimmer = p.speed_lines
	b.nitro_light = p.speed_lines
	b.streaks = 0.0 if low else (1.0 if p.speed_lines else t.streak_medium)
	b.trails = not low
	b.disc_glow = not low
	b.car_wash = not low
	b.wind = 0.5 if low else 1.0
	b.kick = shake
	if reduced_motion:
		b.streaks = 0.0
		b.blur = false
		b.shimmer = false
		b.wind = 0.0
		b.kick = 0.0
		b.slowmo = false
	return b
