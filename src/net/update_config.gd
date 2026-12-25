class_name UpdateConfig
extends Resource
## Where the in-app updater looks for new builds (0.12.3): the repo's latest GitHub Release, whose
## APK asset has a fixed name. scripts/publish_release.sh publishes every build there.

@export var releases_api: String = ""
@export var asset_name: String = "torque_riot.apk"
@export var timeout_s: float = 15.0  ## the release check (the download has no time limit, see stall_s)
@export var stall_s: float = 45.0  ## a download without a new byte for this long has died
@export var retries: int = 20  ## times a broken download goes on by itself, as long as each try brings something
@export var user_agent: String = "TorqueRiot-Updater"  ## GitHub's API wants one
