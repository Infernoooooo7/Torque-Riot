class_name RedlineLiveryRules
extends Resource
## The patterns and finishes a REDLINE car's paint can have (data/redline/liveries.tres). The ids go over
## Wi-Fi and into saves: only ever add. The first of each is how a car is delivered.

@export var patterns: Array[String] = []
@export var pattern_names: Array[String] = []
@export var pattern_shader: Array[int] = []  ## paint.gdshader's `livery`
@export var finishes: Array[String] = []
@export var finish_names: Array[String] = []
@export var rough: Array[float] = []  ## of the lacquer
@export var lacquer: Array[float] = []  ## how strongly it mirrors
@export var flake: Array[float] = []  ## glitter up close
@export var metal: Array[float] = []  ## times what the colour itself asks for
@export var pearl: Array[float] = []  ## how much the second colour shows at grazing angles
@export var matte: Array[float] = []  ## how much of the street's mirror image is gone
@export var second: Color = Color.WHITE  ## the second colour as delivered
@export var second_on_light: Color = Color.BLACK  ## for rivals whose paint is light
@export var light_from: float = 0.5  ## luminance
@export var rival_plain: float = 0.4  ## share of rivals with no pattern
