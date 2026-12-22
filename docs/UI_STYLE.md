# Torque Riot — UI Style (industrial-neon)

## Type
- Display: **Saira Stencil One** (OFL) — titles, big callouts ("SMASHED!"), Harbor Shift banners.
- UI: **Barlow Semi Condensed** (OFL) — all other text; Medium for labels, SemiBold for numbers.
- Sizes (dp at UI scale 1.0): title 56, banner 32, popup 54, body 20, small/caption 16. Never below 14.

## Colour tokens
| Token | Value | Use |
|---|---|---|
| bg | #0E1118 @ 88% | panels |
| panel | #1A1F2B | buttons, cards |
| line | #FFFFFF @ 18% | borders, dividers |
| text | #F2F4F8 | primary text |
| text_dim | #A7AEBD | secondary text |
| accent | #FF8A1F | focus ring, primary action, danger |
| boost | #2EE6FF | boost/beacon info |
| pickup | #3DDC6A | crate/weapon info |
| team_1..4 | #E69F00 #56B4E9 #009E73 #CC79A7 (Okabe–Ito) | crews |

REDLINE hub and rewards (2.0): `redline` #E11D2E (the one main action, selected tab/card), `redline_text`
#FF5A67 (small headings), `credits` #FFD166 (credits, stars, OWNER tag), glass panels #080A10 @ 85%.
Type variations start with `Rl`. Stat previews: gains in `pickup` green.

## Spacing (dp)
4 · 8 · 12 · 16 · 24 · 32 · 48. Touch targets ≥ 48 dp; HUD margins 20 dp inside the safe area.

## Shapes
Chamfered corners (cut 8 dp at top-left and bottom-right) on panels and buttons — welded-plate feel;
2 dp borders; no drop shadows, use a 1 dp lighter top edge instead.

## Motion
150–250 ms, ease-out (cubic). Menus: slide 16 dp + fade. Gameplay HUD: fades and scale pops only
(max 1.08), nothing bouncy, nothing that moves under the player's thumbs. Respect a reduced-motion
setting (fades only).

## Sound
Every interaction has a sound (focus tick, confirm clunk, back thunk, error buzz, slider ratchet);
announcer lines are text captions (SPEC §9).

## Theme
One Theme resource: `res://ui/theme.tres` built from these tokens (M6). No per-control overrides
outside an allowlist (HUD outline text, team colours).
