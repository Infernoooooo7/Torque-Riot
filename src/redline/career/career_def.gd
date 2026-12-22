class_name RedlineCareerDef
extends Resource
## The career and how rivals are matched (data/redline/events.tres).

@export var chapter_names: Array[String] = []
@export var chapter_blurbs: Array[String] = []
@export var chapter_stars: Array[int] = []  ## stars needed to open each chapter
@export var events: Array[RedlineEvent] = []
@export var open_place: int = 3  ## finishing this high in an event opens the next one
@export_group("Rivals")
@export var match_weight: float = 0.5  ## career: 0 = the event's own rating, 1 = the player's
@export var match_range: float = 0.12  ## how far matching may move the field from the event's rating
@export var spread: float = 0.08  ## strongest and weakest rival, +- share of the field's rating
@export var jitter: float = 0.01
@export var difficulty_ids: Array[String] = []
@export var difficulty_shift: Array[float] = []  ## share added to the field's rating (Quick Race)
@export var paints: Array[Color] = []
@export_group("Equal cars (LAN)")
@export var equal_car: String = ""
@export var equal_level: int = 0
