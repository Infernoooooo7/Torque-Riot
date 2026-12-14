class_name Rarity
extends RefCounted
## Race gun rarities (0.12.2): colours for the HUD, minimap and the theme's PopupGun*/HudGun* label
## styles (tools/ui/build_theme.gd reads this; no game dependencies so the theme tool can load it).

const COLORS := {"common": Color(0.85, 0.86, 0.88), "rare": Color(0.3, 0.6, 1.0),
	"epic": Color(0.72, 0.35, 1.0), "legendary": Color(1.0, 0.72, 0.15), "mythic": Color(1.0, 0.25, 0.35)}
