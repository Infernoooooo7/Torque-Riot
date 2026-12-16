class_name EngineVoice
extends Resource
## 1.0.12: how one car's engine sounds (data/engines/*.tres; CarRoster.engines picks one per car).
## EngineSound synthesises two seamless loops from this (one near idle, one high in the rev range),
## pitches them with the revs and cross-fades between them. All original synthesis, no samples.

@export var display_name: String = ""
@export var cylinders: int = 8  ## firing pulses per engine cycle (two turns of the crank)
@export var idle_rpm: float = 900.0
@export var redline_rpm: float = 8000.0
@export var gears: int = 5  ## 1 = no gearbox (the kart's centrifugal clutch)
@export var first_gear_top: float = 0.4  ## share of top speed where first gear hits the redline
@export_range(0.0, 0.45) var uneven: float = 0.0  ## firing-interval irregularity (cross-plane V8 burble)
@export_range(0.0, 1.0) var rough: float = 0.2  ## pulse-to-pulse level spread
@export var body_order: float = 2.0  ## exhaust resonance as a multiple of the firing frequency
@export var body_q: float = 3.0  ## resonance sharpness: high = tonal wail, low = blat
@export_range(0.0, 1.0) var rasp: float = 0.3  ## noise in each exhaust pulse
@export_range(0.0, 1.0) var turbo: float = 0.0  ## whistle level under boost; 0 = naturally aspirated
## 1.0.27: belt-driven blower whine level; 0 = none. It turns with the crank, so it is pitched with the
## revs (a turbo's whistle follows the boost instead).
@export_range(0.0, 1.0) var supercharger: float = 0.0
@export_range(0.0, 1.0) var crackle: float = 0.0  ## pops on lift-off at high revs
@export var volume_db: float = 0.0
