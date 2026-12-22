class_name RedlineFx
extends Node3D
## Speed effects and race spectacle for REDLINE, in place of kart battle's Juice. Foundation stub.

var session: MatchSession
var camera: KartCamera

func setup(p_session: MatchSession, p_camera: KartCamera) -> void:
	session = p_session
	camera = p_camera
